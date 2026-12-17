# Measure compiler-emitted Zig lines in Debug builds. Requires Zig 0.17.1.
require 'json'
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

  ['root.zig', 'extract.zig'].each do |source|
    ir = "#{d}/program.ll"
    exe = "#{d}/program"
    cmd = source == 'root.zig' ? ['test', 'tests.zig'] : ['build-exe', source]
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

    if source == 'root.zig'
      check.call([], true)
    else
      clean_ll = "#{d}/clean.ll"
      File.write(clean_ll, <<~'LL')
        define float @demo(float %a, float %b, float %c) #0 !dbg !4 {
        entry:
          %q = fdiv float %a, %b, !dbg !10
          %s = fadd float %q, %c, !dbg !11
          %r = call float @air.rsqrt.f32(float %s), !dbg !12
          ret float %r
        }
        attributes #0 = { nounwind }
        !1 = !DIFile(filename: "demo.cpp", directory: "/src")
        !4 = distinct !DISubprogram(name: "demo", file: !1, line: 1)
        !10 = !DILocation(line: 2, column: 3, scope: !4)
        !11 = !DILocation(line: 3, column: 3, scope: !4)
        !12 = !DILocation(line: 4, column: 3, scope: !4)
      LL

      bad_ll = "#{d}/bad.ll"
      File.write(bad_ll, <<~'LL')
        define float @demo(float %a, float %b) #0 !dbg !4 {
          %m = fmul fast float %a, %b, !dbg !10
          ret float %m
        }
        attributes #0 = { nounwind }
        !1 = !DIFile(filename: "bad.cpp", directory: "/src")
        !4 = distinct !DISubprogram(name: "demo", file: !1, line: 1)
        !10 = !DILocation(line: 7, column: 5, scope: !4)
      LL

      spec_alg = "#{d}/spec_alg.json"
      File.write(spec_alg, JSON.generate({
        mode: 'precise',
        emit: 'algebra',
        lean_output: 'Alg.lean',
        sites_output: 'Alg.tsv',
        spans_output: 'Alg.spans',
        header: "namespace Demo\n",
        footer: "end Demo\n",
        calls: [{ callee: '@air.rsqrt.f32', op: 'op.rsqrt', arity: 1 }],
        declarations: [{
          name: 'demo',
          rules: [{
            name: 'demoInv',
            params: %w[a b c],
            select_kind: 'call',
            select_match: '@air.rsqrt.f32('
          }]
        }]
      }))

      spec_et = "#{d}/spec_et.json"
      File.write(spec_et, JSON.generate({
        mode: 'fast',
        emit: 'expr_tree',
        lean_output: 'Tree.lean',
        calls: [{ callee: '@air.rsqrt.f32', op: 'ExprTree.preciseRsqrt', arity: 1 }],
        declarations: [{
          name: 'demo',
          rules: [{
            name: 'demoTree',
            params: %w[a b c],
            select_kind: 'ret'
          }]
        }]
      }))

      spec_missing = "#{d}/spec_missing.json"
      File.write(spec_missing, JSON.generate({
        declarations: [{ name: 'nope', rules: [] }]
      }))

      spec_bad_rule = "#{d}/spec_bad_rule.json"
      File.write(spec_bad_rule, JSON.generate({
        declarations: [{
          name: 'demo',
          rules: [{ name: 'x', params: %w[a], select_kind: 'ssa', select_match: '%missing' }]
        }]
      }))

      spec_bad_mode = "#{d}/spec_bad_mode.json"
      File.write(spec_bad_mode, JSON.generate({ mode: 'bogus', declarations: [] }))

      spec_bad_emit = "#{d}/spec_bad_emit.json"
      File.write(spec_bad_emit, JSON.generate({ emit: 'bogus', declarations: [] }))

      check.call([spec_alg, d, clean_ll], true)
      abort 'missing demoInv' unless File.read("#{d}/Alg.lean").include?('def demoInv {α : Type} (op : Arithmetic α) (a b c : α) := (op.rsqrt (op.add (op.div a b) c))')
      abort 'missing site loc' unless File.read("#{d}/Alg.tsv").include?('demo.cpp:4:3')

      check.call([spec_et, d, clean_ll], true)
      abort 'missing demoTree' unless File.read("#{d}/Tree.lean").include?('def demoTree (a b c : ExprTree) := (ExprTree.preciseRsqrt (ExprTree.f32Add (ExprTree.f32Div a b) c))')

      check.call(['--audit', '--mode', 'precise', '--fn', 'demo', clean_ll], true)
      check.call(['--audit', '--mode', 'fast', bad_ll], true)
      _, err = check.call(['--audit', bad_ll], false)
      abort 'missing diagnostic' unless err.include?('FastMathFlagForbidden') && err.include?('bad.cpp:7:5')

      out, = check.call(['--inventory', clean_ll], true)
      abort 'missing inventory' unless out.include?("\tfdiv\tfdiv\t")

      check.call([spec_alg, d, bad_ll], false)
      check.call([spec_alg, d, clean_ll, clean_ll], false)
      check.call([spec_missing, d, clean_ll], false)
      check.call([spec_bad_rule, d, clean_ll], false)
      check.call([spec_bad_mode, d, clean_ll], false)
      check.call([spec_bad_emit, d, clean_ll], false)
      check.call([], false)
      check.call(['--audit'], false)
      check.call(['--inventory'], false)
      check.call([spec_alg, d], false)
    end

    missed = (emitted - hit).to_a.sort
    rate = hit.size * 100.0 / emitted.size
    puts format('%s: %d/%d (%.2f%%), missed %p', source, hit.size, emitted.size, rate, missed)
    abort "#{source} coverage #{rate.round(2)}% < 95%" if rate < 95.0
  end
end
