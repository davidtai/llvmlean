/-
  The vendored inputs of the claim generator, as Lean values: every binding export module and
  the device profile module of `pairs/` (each listed in `pairs/SHA256SUMS`, which `l5-pairs` and
  `l5-claims` check against these modules' files at run time, `Binding.loadPlans`). Nothing
  here is read from a file at run time.

  A vendored module with another schema than the one llvmlean reads is a compile error below,
  as is a missing, duplicate or unknown field or constructor in the modules themselves.
-/
import RmsNorm
import Device

namespace Vendored

open Llvmlean.Binding

/-- The binding exports, one per family. -/
def exports : List Export := [Bindings.RmsNorm.exported]

/-- The device profile. -/
def device : Device := QuickdeviceProbe.profile

-- Each vendored module states the schema llvmlean reads.
example : Bindings.RmsNorm.exported.schema = exportSchema := rfl
example : device.schema = deviceSchema := rfl

end Vendored
