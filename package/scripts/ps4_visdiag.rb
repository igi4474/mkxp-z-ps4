# mkxp-z PS4: TEMPORARY visibility diagnostics (session 5, crafting TypeError: obj.select(0) reached
# private Kernel#select instead of method_missing). Loaded as first preload AND as postload.
module PS4VisDiag
  def self.log(s) System.puts("[visdiag] #{s}") end
  def self.run(tag)
    log("#{tag}: #{RUBY_DESCRIPTION}")
    log("#{tag}: Kernel private select? #{Kernel.private_method_defined?(:select)} public? #{Kernel.public_method_defined?(:select)}; " \
        "Object public select? #{Object.public_method_defined?(:select)} private? #{Object.private_method_defined?(:select)}")
    o = Object.new
    def o.method_missing(n, *a) [:method_missing, n] end
    [[:select, [0]], [:puts, ["x"]], [:format, ["%d", 1]], [:open, ["/nonexistent"]], [:sleep, [0]]].each do |m, args|
      direct = begin
                 case m
                 when :select then o.select(0)
                 when :puts then o.puts("x")
                 when :format then o.format("%d", 1)
                 when :open then o.open("/nonexistent")
                 when :sleep then o.sleep(0)
                 end
               rescue Exception => e; "#{e.class}: #{e.message[0, 60]}"; end
      log("#{tag}: o.#{m}(...) -> #{direct.inspect}")
    end
    if defined?(Window_PopupConfirm)
      k = Window_PopupConfirm
      own = (k.instance_method(:select).owner rescue "none")
      log("#{tag}: Window_PopupConfirm public select? #{k.public_method_defined?(:select)} private? #{k.private_method_defined?(:select)} owner #{own}")
      log("#{tag}: ancestors #{k.ancestors.first(10).inspect}")
    end
  rescue Exception => e
    log("#{tag}: diag error #{e.class}: #{e.message}")
  end
end
PS4VisDiag.run(defined?(Window_PopupConfirm) ? "postload" : "preload")
