# Test for patches/ruby-3.1-ps4-0002-private-calls-to-method-missing.patch
# ("ps4PrivateCallsToMethodMissing" in mkxp.json).
#
# mkxp-z's Ruby disables private/protected checks. With the PS4 patch, a call with an explicit
# receiver that would hit one of Ruby's OWN private methods (Kernel#select, #puts, #format, ...)
# goes to the receiver's method_missing if its class defines one. Everything else keeps mkxp-z's
# loose behaviour (private methods defined by game scripts stay callable with a receiver).
#
# PC:  ~/ps4/src/ruby/pc-build/miniruby tools/private-mm-test.rb   (Ruby built from ps4-src)
# PS4: add it to mkxp.json "preloadScript"; results go to klog as "[pmm] ..." lines.
# Expected on stock Ruby: the "loose" cases FAIL (NoMethodError). On upstream mkxp-z: case 1 FAILs.

module PrivateMMTest
  def self.log(s)
    if defined?(System) && System.respond_to?(:puts) then System.puts("[pmm] #{s}") else STDOUT.puts("[pmm] #{s}") end
  end

  def self.check(name, expected)
    got = begin
            yield
          rescue Exception => e
            "#{e.class}: #{e.message[0, 60]}"
          end
    ok = (got == expected)
    @fails += 1 unless ok
    log("#{ok ? 'PASS' : 'FAIL'} #{name}: got #{got.inspect}#{ok ? '' : ", expected #{expected.inspect}"}")
  end

  # BigGame pattern (Window_TitleSelectable / Window_PopupConfirm): no own #select,
  # forwards unknown calls to an inner window via method_missing.
  class Inner
    def select(i) "Inner#select(#{i})" end
  end
  class Forwarder
    def initialize; @w = Inner.new; end
    def method_missing(n, *a) @w.send(n, *a) end
    def respond_to_missing?(n, all = false) @w.respond_to?(n, all) || super end
    def internal_select;  select([], nil, nil, 0); end   # implicit receiver: must reach Kernel#select
    def self_format;      self.format("%d", 7); end      # literal self: must reach Kernel#format
  end
  class SubForwarder < Forwarder; end

  # a game script's own private method
  class GameThing
    def method_missing(n, *a) [:method_missing, n] end
    private
    def secret; :secret; end
  end
  class GamePlain
    private
    def secret; :secret; end
  end

  def self.run
    @fails = 0
    o = Object.new
    def o.method_missing(n, *a) [:method_missing, n] end

    log("#{RUBY_DESCRIPTION}")
    # 1. Ruby's own private methods + receiver with method_missing -> method_missing
    check("o.select(0)",          [:method_missing, :select]) { o.select(0) }
    check("o.puts('x')",          [:method_missing, :puts])   { o.puts("x") }
    check("o.format('%d', 1)",    [:method_missing, :format]) { o.format("%d", 1) }
    check("o.sleep(0)",           [:method_missing, :sleep])  { o.sleep(0) }
    f = SubForwarder.new
    3.times { |i| check("forwarder.select(0) ##{i + 1}", "Inner#select(0)") { f.select(0) } }
    check("forwarder implicit select (Kernel)", nil) { f.internal_select }
    check("forwarder.select(0) after implicit", "Inner#select(0)") { f.select(0) }
    check("forwarder self.format (Kernel)", "7") { f.self_format }
    # 2. game-defined private methods keep mkxp-z's loose behaviour
    check("game private + method_missing", :secret) { GameThing.new.secret }
    check("game private, no method_missing", :secret) { GamePlain.new.secret }
    eval("def pmm_toplevel_private; :toplevel; end", TOPLEVEL_BINDING)   # private Object method
    check("top-level def on o (has method_missing)", :toplevel) { o.pmm_toplevel_private }
    # 3. no method_missing in the class: loose behaviour, as upstream mkxp-z
    p = Object.new
    check("plain.format('%d', 2) (no method_missing)", "2") { p.format("%d", 2) }
    GC.start
    check("o.select(0) after GC", [:method_missing, :select]) { o.select(0) }
    log(@fails == 0 ? "ALL PASS" : "#{@fails} FAILED")
    @fails
  end
end

exit(PrivateMMTest.run == 0 ? 0 : 1) unless defined?(System)
PrivateMMTest.run if defined?(System)
