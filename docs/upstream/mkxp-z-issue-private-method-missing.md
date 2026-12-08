# Draft issue for mkxp-z (NOT posted - for the user to review)

**Title:** Disabled private checks break `method_missing` forwarding: `obj.select(0)` calls `Kernel#select` (TypeError)

## Summary

`ruby-3.1-mkxp-z-patches.patch` turns off private/protected checks in `vm_call_method`
("public/private methods are disabled in mkxp-z"). Side effect: a call with an explicit receiver
whose name matches one of Ruby's private Kernel methods (`select`, `format`, `puts`, `print`,
`open`, `sleep`, `rand`, ...) now runs that Kernel method instead of the receiver's
`method_missing`. In RGSS3 (Ruby 1.9.2) and in stock Ruby 3.1 it goes to `method_missing`, and
VX Ace scripts that wrap a window and forward calls through `method_missing` depend on that.

Found in BigGame (VX Ace): confirming a craft does
`@popup_confirm_window.select(0)`. That window class has no `select` and forwards to an inner
window through `method_missing`. Under mkxp-z it reaches `Kernel#select` (= `IO.select`):

```
TypeError: wrong argument type Integer (expected Array)
```

## Minimal repro (any mkxp-z game: preload script or a script section)

```ruby
class Inner; def select(i) "Inner#select(#{i})" end; end
class Forwarder
  def initialize; @w = Inner.new; end
  def method_missing(n, *a) @w.send(n, *a) end
end
p Forwarder.new.select(0)
# stock Ruby 3.1 / RGSS3:  "Inner#select(0)"
# mkxp-z:                  TypeError: wrong argument type Integer (expected Array)
```

Seen on a PS4 port of mkxp-z (master @ ae7e0c1d, Ruby 3.1.3 with mkxp-z's Ruby patches). Reproduced
on Linux x86_64 with a Ruby 3.1.3 built from the same patched source, so it is not
platform-specific. Not tested with a desktop mkxp-z build itself.

## Proposed fix (keeps mkxp-z's loose behaviour otherwise)

Only when all of these hold, go to `method_missing` as stock Ruby does:
1. the call has an explicit receiver (not `VM_CALL_FCALL`, so `select(...)` / `self.select(...)`
   still reach Kernel),
2. the private method is one of Ruby's own: owned by `Kernel`, `Object` or `BasicObject` and
   implemented in C or `<internal:...>` (aliases resolved), so private methods that game scripts
   define, including top-level `def`s, are still callable with a receiver,
3. the receiver's class defines its own `method_missing`.

No fast path is cached for the redirect, because the result depends on the receiver's
`method_missing`. A global switch (`rb_mkxpz_private_calls_to_method_missing`) lets a config option
turn it off. The PS4 port exposes it as `"ps4PrivateCallsToMethodMissing"` (default `true`);
upstream might call it e.g. `"privateCallsToMethodMissing"`.

Test (15 cases: redirect, cached call sites, implicit/`self.` calls, game-defined privates,
top-level defs, receivers without `method_missing`, after GC): all pass with the switch on. With
the switch off the results are exactly today's mkxp-z behaviour, including the TypeError above.
Test script: attached (`private-mm-test.rb`).

Patch (applies after `ruby-3.1-mkxp-z-patches.patch`, `vm_insnhelper.c` of Ruby 3.1.3):

```diff
--- a/vm_insnhelper.c	2026-12-08 22:35:22.401322429 +0100
+++ b/vm_insnhelper.c	2026-12-08 22:35:22.402664556 +0100
@@ -3711,6 +3711,34 @@
     }
 }
 
+/* mkxp-z PS4: mkxp-z disables private/protected checks (see call_anyway below). That breaks
+ * Ruby-1.9-era RGSS3 code that relies on obj.select(0) / obj.format(...) reaching the receiver's
+ * method_missing because Kernel#select etc. are private. When this is on (mkxp.json
+ * "ps4PrivateCallsToMethodMissing", default true), a call with an explicit receiver that would hit
+ * one of Ruby's OWN private methods (C-implemented or <internal:...>, owned by Kernel, Object or
+ * BasicObject) goes to method_missing if the receiver's class defines its own method_missing.
+ * Private methods defined by game scripts keep mkxp-z's loose behaviour. */
+int rb_mkxpz_private_calls_to_method_missing = 1;
+
+static int
+mkxpz_builtin_private_method_p(const rb_callable_method_entry_t *cme)
+{
+    const rb_method_definition_t *def = cme->def;
+    if (cme->owner != rb_mKernel && cme->owner != rb_cObject && cme->owner != rb_cBasicObject) return 0;
+    if (def->type == VM_METHOD_TYPE_ALIAS) def = def->body.alias.original_me->def;
+    switch (def->type) {
+      case VM_METHOD_TYPE_CFUNC:
+        return 1;
+      case VM_METHOD_TYPE_ISEQ: {
+        VALUE path = rb_iseq_path(def->body.iseq.iseqptr);
+        return RB_TYPE_P(path, T_STRING) && RSTRING_LEN(path) >= 10 &&
+               memcmp(RSTRING_PTR(path), "<internal:", 10) == 0;
+      }
+      default:
+        return 0;
+    }
+}
+
 static inline VALUE
 vm_call_method(rb_execution_context_t *ec, rb_control_frame_t *cfp, struct rb_calling_info *calling)
 {
@@ -3728,6 +3756,14 @@
             return vm_call_method_each_type(ec, cfp, calling);
 
 	  case METHOD_VISI_PRIVATE:
+            if (rb_mkxpz_private_calls_to_method_missing &&
+                !(vm_ci_flag(ci) & VM_CALL_FCALL) &&
+                mkxpz_builtin_private_method_p(vm_cc_cme(cc)) &&
+                !rb_method_basic_definition_p(CLASS_OF(calling->recv), idMethodMissing)) {
+                /* no CC_SET_FASTPATH: the decision depends on the receiver's method_missing */
+                vm_cc_method_missing_reason_set(cc, MISSING_PRIVATE);
+                return vm_call_method_missing(ec, cfp, calling);
+            }
         goto call_anyway;
 	    if (!(vm_ci_flag(ci) & VM_CALL_FCALL)) {
 		enum method_missing_reason stat = MISSING_PRIVATE;
```

Plus the mkxp-z side: a config option, and before the scripts run:
`rb_mkxpz_private_calls_to_method_missing = conf.privateCallsToMethodMissing ? 1 : 0;`
(declared `extern "C" int rb_mkxpz_private_calls_to_method_missing;`).

Not covered: `rb_method_call_status` in `vm_eval.c` (also patched by mkxp-z; used by
`public_send`, `rb_funcall_public` and similar) keeps the loose behaviour.
