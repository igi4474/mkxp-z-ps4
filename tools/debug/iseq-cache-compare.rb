require 'json'
S = ARGV[0]; maxsize = (ARGV[1] || 3_000_000).to_i; only = ARGV[2]&.split(',')&.map(&:to_i)
man = JSON.parse(File.read("#{S}/cmp/manifest.json"))
plat = "x86_64-freebsd12\0".b; host = (RUBY_PLATFORM + "\0").b.ljust(plat.bytesize, "\0")
ok = bad = skipped = 0; bad_list = []
man.each do |m|
  i = m['i']; next if only && !only.include?(i)
  f = "#{S}/ps4cache/%03d-%s-%d.iseq" % [i, m['crc'], m['size']]
  next unless File.exist?(f)
  if m['size'] > maxsize then skipped += 1; next; end
  bin = File.binread(f).b
  pos = bin.index(plat) or (puts "#{i}: no platform tag"; next)
  raise "tag not in header (#{pos})" if pos > 200
  bin[pos, plat.bytesize] = host
  fname = "%03d:%s" % [i, m['name']]
  src = File.binread(m['src']).force_encoding('UTF-8')
  begin
    ps4 = RubyVM::InstructionSequence.load_from_binary(bin).disasm
  rescue Exception => e
    bad += 1; bad_list << [i, m['name'], "load: #{e.class}: #{e.message[0,80]}"]; next
  end
  ref = RubyVM::InstructionSequence.compile(src, fname, fname, 1).disasm
  if ps4 == ref then ok += 1
  else
    bad += 1
    a = ref.lines; b = ps4.lines; k = a.each_index.find { |x| a[x] != b[x] } || a.size
    bad_list << [i, m['name'], "line #{k}: ref=#{a[k].to_s.strip[0,110]} | ps4=#{b[k].to_s.strip[0,110]}"]
  end
end
puts "identical #{ok}, different #{bad}, skipped(big) #{skipped}"
bad_list.each { |x| puts "  %03d %s: %s" % x }
