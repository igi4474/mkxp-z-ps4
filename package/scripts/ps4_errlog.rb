# mkxp-z PS4: postload script (runs in rgss_main, after the game's scripts are defined).
# Games with their own error handler (WF-RGSS MessageBox.fatalerror, ...) show the error through
# Win32 message boxes, which don't exist here: log the real exception to klog first.
module PS4ErrLog
  def self.log(e)
    System.puts("[fatal] #{e.class}: #{e.message}")
    (e.backtrace || []).first(20).each { |l| System.puts("[fatal]   #{l}") }
  rescue Exception
  end
end
if defined?(MessageBox) && MessageBox.respond_to?(:fatalerror)
  class << MessageBox
    alias_method :ps4_errlog_fatalerror, :fatalerror
    def fatalerror(errobj, *rest)
      PS4ErrLog.log(errobj)
      ps4_errlog_fatalerror(errobj, *rest)
    end
  end
end
