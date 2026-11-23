module System; def self.puts(s) $stdout.puts("  log: #{s}") end; end
load File.join(__dir__, 'helper.rb')
require 'fileutils' rescue nil
base = File.join(__dir__, 'sandbox'); FileUtils.rm_rf(base) if defined?(FileUtils)
system('rm', '-rf', base)
data = File.join(base, 'data_mkxp-z')                   # stands in for /data/mkxp-z
root = File.join(data, 'cache')
PS4ISeqCache.send(:remove_const, :ROOT); PS4ISeqCache.const_set(:ROOT, root)
def mk(p, body = nil) system('mkdir', '-p', File.dirname(p)); body ? File.write(p, body) : system('mkdir', '-p', p) end
# decoys that must survive
mk(File.join(data, 'game', 'Game.ini'), 'game'); mk(File.join(data, 'game', 'Save', 'Save01.rvdata2'), 'save')
mk(File.join(data, 'outside', 'keep.txt'), 'keep')
# a cache with stale junk, Japanese names, and symlinks pointing out
g = File.join(root, 'モン娘RPG')
mk(File.join(g, 'old-build', 'x.iseq'), 'x'); mk(File.join(g, '旧キャッシュ', 'y.iseq'), 'y'); mk(File.join(g, '000-flat.iseq'), 'f')
File.symlink(File.join(data, 'outside'), File.join(g, 'link-to-dir'))
File.symlink(File.join(data, 'outside', 'keep.txt'), File.join(g, 'link-to-file'))
mk(File.join(g, 'nested'))
File.symlink(File.join(data, 'game'), File.join(g, 'nested', 'link-to-game'))
def survivors(data) = %w[game/Game.ini game/Save/Save01.rvdata2 outside/keep.txt].map { |f| File.exist?(File.join(data, f)) }
puts "1) normal setup with odd entries:"
PS4ISeqCache.instance_variable_set(:@enabled, true)
d = PS4ISeqCache.setup(g, 'b1')
p [File.basename(d), Dir.children(g).sort, survivors(data)]
[[File.join(root, '..'), 'cache/..'], [File.join(root, '.'), 'cache/.'], [root, 'cache root'],
 [File.join(root, 'a', 'b'), 'nested'], [File.join(data, 'game'), 'game folder'], ['', 'empty'],
 [File.join(root, '...'), 'dots']].each do |dir, label|
  PS4ISeqCache.instance_variable_set(:@enabled, true)
  r = PS4ISeqCache.setup(dir, 'b1')
  puts "2) #{label}: setup -> #{r.inspect}, enabled=#{PS4ISeqCache.enabled}, decoys #{survivors(data)}"
end
puts "3) direct rm_rf escapes:"
[File.join(g, '..', '..', 'game'), g, File.join(g, '.'), data].each do |pth|
  begin; PS4ISeqCache.rm_rf(g, pth); puts "  DELETED #{pth}  <-- BAD"
  rescue => e; puts "  refused: #{e.message[0, 90]}"; end
end
p survivors(data)
puts "4) version folder is a symlink to the game folder:"
system('rm', '-rf', g); mk(g); File.symlink(File.join(data, 'game'), File.join(g, "#{RUBY_VERSION}p#{RUBY_PATCHLEVEL}-b2"))
PS4ISeqCache.instance_variable_set(:@enabled, true)
d = PS4ISeqCache.setup(g, 'b2'); p [File.symlink?(d), File.directory?(d), survivors(data)]
