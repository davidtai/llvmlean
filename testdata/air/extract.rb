# Cuts the named kernels out of a compiled AIR module: their definitions, and everything they
# reach (named types, globals, declarations, attribute groups, numbered metadata), plus the
# !air.kernel entries for them and the AIR version metadata. Other functions are dropped.
# Strings that hold a path keep only the file name.
# Usage: ruby extract.rb <in.ll> <out.ll> <function>...
src, out, *fns = ARGV
abort 'usage: extract.rb <in.ll> <out.ll> <function>...' if fns.empty?
lines = File.readlines(src, chomp: true)

defs = {}
cur = nil
lines.each do |l|
  if (m = l.match(/^define .*?@"?([^"(\s]+)"?\(/))
    cur = fns.include?(m[1]) ? (defs[m[1]] = [l]) : nil
  elsif cur
    cur << l
    cur = nil if l == '}'
  end
end
missing = fns - defs.keys
abort "functions not found: #{missing.join(', ')}" unless missing.empty?
body = fns.flat_map { |f| defs[f] }

# Closure over named types and globals referenced from kept text.
types = lines.grep(/^%[\w.]+ = type /).to_h { |l| [l[/^%[\w.]+/], l] }
globals = lines.grep(/^@[\w.$]+ = /).to_h { |l| [l[/^@[\w.$]+/], l] }
kept = []
work = body.dup
seen = {}
until work.empty?
  text = work.shift
  (text.scan(/%[\w.]+/) + text.scan(/@[\w.$]+/)).each do |tok|
    line = types[tok] || globals[tok]
    next if line.nil? || seen[tok]
    seen[tok] = true
    kept << line
    work << line
  end
end
callees = body.join("\n").scan(/@([\w.$]+)\(/).flatten.uniq
decls = lines.grep(/^declare /).select { |l| callees.include?(l[/@([\w.$]+)\(/, 1]) }
groups = (body + decls).join("\n").scan(/#\d+/).uniq
attrs = lines.select { |l| (k = l[/^attributes (#\d+) =/, 1]) && groups.include?(k) }

# !air.kernel entries for the kept functions.
md = lines.grep(/^!\d+ = /).to_h { |l| [l[/^!\d+/], l] }
kernel_refs = (lines.find { |l| l.start_with?('!air.kernel = ') } || '').scan(/!\d+/)
entries = kernel_refs.select { |r| fns.any? { |f| md[r].to_s.include?("@#{f},") || md[r].to_s.include?("@\"#{f}\",") } }
named = ["!air.kernel = !{#{entries.join(', ')}}"]
named += lines.grep(/^!air\.(version|language_version|compile_options) = /)

# Closure over numbered metadata.
need = {}
work = (body + kept + named).dup
until work.empty?
  work.shift.scan(/!\d+/).each do |r|
    next if need[r] || md[r].nil?
    need[r] = true
    work << md[r]
  end
end
meta = lines.grep(/^!\d+ = /).select { |l| need[l[/^!\d+/]] }

clean = ->(l) { l.gsub(%r{"/[^"]*/([^"/]+)"}) { "\"#{Regexp.last_match(1)}\"" } }
header = [
  "; Extracted from compiled AIR by testdata/air/extract.rb (#{File.basename(src)}): #{fns.join(', ')}.",
  "; ModuleID = '#{File.basename(src)}'",
  "source_filename = \"#{File.basename(src)}\"",
] + lines.grep(/^target (datalayout|triple) = /)
File.write(out, (header + [''] + kept + [''] + body + [''] + decls + [''] + attrs + [''] + named + meta).map(&clean).join("\n") + "\n")
