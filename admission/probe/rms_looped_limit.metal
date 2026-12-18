// Writes MLX's RMS_LOOPED_LIMIT (mlx/backend/metal/kernels/defines.h) to out[0], so the value
// reaches llvmlean as compiled AIR, admitted by LLVM and evaluated by the interpreter.
#include "mlx/backend/metal/kernels/defines.h"

[[kernel]] void rms_looped_limit_probe(device uint* out [[buffer(0)]]) {
  out[0] = RMS_LOOPED_LIMIT;
}
