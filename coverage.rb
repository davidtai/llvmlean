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

  %w[gate.zig lex.zig module.zig root.zig translate.zig extract.zig].each do |source|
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
      # Admitted inputs (admission/manifest.tsv): the MLX module translates; the QS module holds
      # kernels outside the meaning table.
      mlx_ll = 'admission/air/mlx_rms_norm.mlxflags.ll'
      qs_ll = 'admission/air/qs_ops.qsflags.ll'
      out, = check.call(['--lean', mlx_ll, 'rmsbfloat16', 'rms'], true)
      abort 'missing rsqrt call' unless out.include?('.call (.rsqrt .f32)')
      _, err = check.call(['--audit', qs_ll], false)
      abort 'missing translate diagnostic' unless err.include?('Unsupported: ') && err.include?(" at #{qs_ll}:")
      check.call(['--lean', mlx_ll, 'rmsbfloat', 'rms'], false)
      check.call(['--lean', mlx_ll, 'rmsbfloat16'], false)
      check.call(['--audit', '--fn', 'rms_loopedbfloat16', mlx_ll], true)
      check.call(['--audit', '--fn', 'nope', mlx_ll], false)

      # Not admitted: a changed copy, and a file LLVM 16.0.4 rejects.
      changed_ll = "#{d}/changed.ll"
      File.write(changed_ll, File.read(mlx_ll) + "\n")
      _, err = check.call(['--lean', changed_ll, 'rmsbfloat16', 'rms'], false)
      abort 'missing admission diagnostic' unless err.include?('NotAdmitted')
      _, err = check.call(['--audit', 'admission/reject/I18-dominance.ll'], false)
      abort 'missing rejection diagnostic' unless err.include?('RejectedByLlvm')

      # --inventory parses any file.
      out, = check.call(['--inventory', 'testdata/kernel.ll'], true)
      abort 'missing inventory' unless out.include?("\tload\tload\t")
      truncated_ll = "#{d}/truncated.ll"
      File.write(truncated_ll, File.read('testdata/kernel.ll').lines.first(6).join)
      _, err = check.call(['--inventory', truncated_ll], false)
      abort 'missing truncation diagnostic' unless err.include?('Syntax: function body is not closed at ')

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
