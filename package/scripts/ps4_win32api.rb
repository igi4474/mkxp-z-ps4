# mkxp-z PS4: Win32API without native code.
# The PS4 build has no MiniFFI (there are no Windows DLLs to call), but many
# RGSS games create Win32API objects at startup. This defines a MiniFFI /
# Win32API class whose native part always fails; win32_wrap.rb (loaded next)
# then emulates the calls it knows (keyboard state, cursor, window lookups)
# and makes every other call log once to klog and return 0.
unless defined?(MiniFFI)
  class MiniFFI
    def initialize(dll, func, *args)
      raise RuntimeError, "no native code on PS4: #{dll}:#{func}"
    end

    def call(*args)
      raise RuntimeError, "no native code on PS4"
    end
  end
end
Win32API = MiniFFI unless defined?(Win32API)
