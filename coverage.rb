# Measure compiler-emitted Zig lines in Debug builds. Requires Zig 0.17.1.
require 'tmpdir'
require 'open3'
require 'set'

Dir.chdir(__dir__)

def run(*cmd)
  system(*cmd) || abort("failed: #{cmd.join(' ')}")
end

def instrument(ir, source)
  data = File.read(ir)
  files = {}
  data.scan(/^!(\d+) = !DIFile\(filename: "([^"]+)", directory: "([^"]*)"/) do |id, path, dir|
    files[id] = true if File.expand_path(path, dir) == File.expand_path(source)
  end
  abort "no debug file for #{source}" if files.empty?
  scopes = {}
  data.scan(/^!(\d+) = (?:distinct )?!DI(?:Subprogram|LexicalBlock(?:File)?)\(.*?file: !(\d+)/) do |id, file|
    scopes[id] = true if files[file]
  end
  lines = {}
  data.scan(/^!(\d+) = !DILocation\(line: (\d+), .*?scope: !(\d+)/) do |id, line, scope|
    lines[id] = line.to_i if scopes[scope] && line.to_i > 0
  end
  emitted = Set.new
  File.open(ir, 'w') do |out|
    data.gsub!(/^  switch [^\n]*\[\n[^\]]*\], !dbg !\d+/) { |inst| inst.tr("\n", ' ') }
    data.each_line do |ins|
      id = ins[/!dbg !(\d+)/, 1]
      if lines[id] && ins.start_with?('  ') && !ins.include?(' = phi ')
        emitted << lines[id]
        out.puts "  call void @ql_line(i32 #{lines[id]})"
      end
      out.write(ins)
    end
    out.puts 'declare void @ql_line(i32)'
  end
  abort "empty inventory for #{source}" if emitted.empty?
  emitted
end

Dir.mktmpdir do |d|
  File.write("#{d}/trace.c", <<~'C')
    #include <stdio.h>
    void ql_line(unsigned n) {
      static unsigned char seen[65536];
      if(n < sizeof seen && !seen[n]) {
        seen[n]=1;
        fprintf(stderr,"QL_LINE %u\n",n);
      }
    }
  C

  %w[lex.zig module.zig root.zig translate.zig extract.zig].each do |source|
    ir = "#{d}/program.ll"
    exe = "#{d}/program"
    cmd = source == 'extract.zig' ? ['build-exe', source] : ['test', 'tests.zig']
    run('zig', *cmd, '-fllvm', '-fno-emit-bin', "-femit-llvm-ir=#{ir}")
    emitted = instrument(ir, source)
    run('zig', 'build-exe', ir, "#{d}/trace.c", '-lc', '-fcompiler-rt', "-femit-bin=#{exe}")
    hit = Set.new
    check = lambda do |args, success|
      out, err, status = Open3.capture3(exe, *args)
      abort "unexpected status for #{args.inspect}: #{err}" unless status.success? == success
      hit.merge(err.scan(/QL_LINE (\d+)$/).flatten.map(&:to_i))
      [out, err]
    end

    if source == 'extract.zig'
      clean_ll = "#{d}/clean.ll"
      File.write(clean_ll, <<~'LL')
        target datalayout = "e-p:64:64:64-i32:32:32-f32:32:32"
        define void @demo(float %a, float %b, ptr addrspace(1) %out) #0 !dbg !4 {
        entry:
          %q = fdiv float %a, %b, !dbg !10
          %r = call float @"\01air.rsqrt.f32"(float %q), !dbg !11
          store float %r, ptr addrspace(1) %out, align 4, !dbg !12
          ret void
        }
        declare float @"\01air.rsqrt.f32"(float)
        attributes #0 = { nounwind }
        !1 = !DIFile(filename: "demo.cpp", directory: "/src")
        !4 = distinct !DISubprogram(name: "demo", file: !1, line: 1)
        !10 = !DILocation(line: 2, column: 3, scope: !4)
        !11 = !DILocation(line: 3, column: 3, scope: !4)
        !12 = !DILocation(line: 4, column: 3, scope: !4)
      LL

      bad_ll = "#{d}/bad.ll"
      File.write(bad_ll, <<~'LL')
        define void @demo(float %a, float %b) #0 !dbg !4 {
          %m = fmul fast float %a, %b, !dbg !10
          ret void
        }
        attributes #0 = { nounwind }
        !1 = !DIFile(filename: "bad.cpp", directory: "/src")
        !4 = distinct !DISubprogram(name: "demo", file: !1, line: 1)
        !10 = !DILocation(line: 7, column: 5, scope: !4)
      LL

      out, = check.call(['--lean', clean_ll, 'demo', 'demoFn'], true)
      abort 'missing rsqrt call' unless out.include?('(some 4, .call (.rsqrt .f32) [(.reg 3)])')
      _, err = check.call(['--lean', bad_ll, 'demo', 'demoFn'], false)
      abort 'missing translate diagnostic' unless err.include?('FastMathFlag: fast in @demo at ') && err.include?('bad.ll:2:13 (source bad.cpp:7:5)')
      check.call(['--lean', clean_ll, 'dem', 'demoFn'], false)
      check.call(['--lean', clean_ll, 'demo'], false)

      check.call(['--audit', '--fn', 'demo', clean_ll], true)
      check.call(['--audit', clean_ll], true)
      _, err = check.call(['--audit', bad_ll], false)
      abort 'missing diagnostic' unless err.include?('FastMathFlag') && err.include?('bad.cpp:7:5')
      check.call(['--audit', '--fn', 'nope', clean_ll], false)
      truncated_ll = "#{d}/truncated.ll"
      File.write(truncated_ll, File.read(clean_ll).lines.first(4).join)
      _, err = check.call(['--audit', truncated_ll], false)
      abort 'missing truncation diagnostic' unless err.include?('Syntax: function body is not closed at ')
      decls_ll = "#{d}/decls.ll"
      File.write(decls_ll, "declare float @air.rsqrt.f32(float)\n")
      _, err = check.call(['--audit', decls_ll], false)
      abort 'missing no-function diagnostic' unless err.include?('NoFunction')

      out, = check.call(['--inventory', clean_ll], true)
      abort 'missing inventory' unless out.include?("\tfdiv\tfdiv\t")

      check.call([], false)
      check.call(['--bogus'], false)
      check.call(['--audit'], false)
      check.call(['--inventory'], false)
    else
      check.call([], true)
    end

    missed = (emitted - hit).to_a.sort
    rate = hit.size * 100.0 / emitted.size
    puts format('%s: %d/%d (%.2f%%), missed %p', source, hit.size, emitted.size, rate, missed)
    abort "#{source} coverage #{rate.round(2)}% < 95%" if rate < 95.0
  end
end
