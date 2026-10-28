# Native architecture engine experiments

This directory contains the first validated native Julia engine for AMAPSim
architecture and analytic geometry. Its growth loop uses typed axes, contiguous
organ records, integer links and a binary event heap. It creates no MTG nodes,
PSE objects, registry statuses or geometry-view copies during growth.

Run the shipped deterministic example from a checkout, using Julia through
Kaimon:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "native", "core.jl"))
input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_arena", "branch46.fpa")
plant = NativeAMAPCore.run(input, 1.0)
summary = NativeAMAPCore.observations(plant)
summary["counts"]                 # 3 axes, 46 organs
plant.organs[1].frame              # all three raw Float32 basis vectors
```

These FPA fixtures are authored computational cases, not calibrated species.
The larger shipped `depth3.fpa` generates 4,993 axes and 17,056 organs. It also
exercises nested attachment and zero-organ axes born exactly at the horizon.

`core.jl` supports a guarded constant-parameter, deterministic lane. The shipped
stage-1 branching cases define this checkpoint's qualified scope; later first-GU
conversion, pruning and varying/stochastic laws require the separate full
engine. It rejects
unsupported active mechanisms rather than simplifying real Rauh or Merisier
silently. The full varying-parameter/stochastic engine is being qualified
separately; this first checkpoint does not replace the package's default engine
or promise complete FPA coverage.

The independent C++ reference checks cover the complete rooted architecture,
physiological ages, birth times, growth-unit/test/product counts and final
analytic geometry. All bases, tips, dimensions and three raw frame vectors
pass the declared `1e-6 + 1e-6 * abs(reference)` bound. No alignment, fitting or
widened tolerance is used. Tests retain complete architecture hashes and
selected independent geometry checkpoints; the benchmark qualification checked
every organ in the larger workloads. Numerical C++ guards, including its
near-vertical attachment offset, are reproduced explicitly.

Seven fresh warm Julia runs and seven fresh C++ processes per case qualified
these CPU measurements on the same host. Fresh configuration conversion,
arena/queue initialization, growth and retained analytic geometry are charged;
parsing, loading/JIT, process startup, validation and export are separate.

| Matched workload | Julia CPU | C++ CPU | Julia / C++ |
| --- | ---: | ---: | ---: |
| 3 axes / 46 organs | 0.365 ms | 0.285 ms | 1.281 |
| 4,993 axes / 17,056 organs | 2.344 ms | 113.964 ms | 0.0206 |
| 34,113 axes / 86,944 organs | 11.857 ms | 2,718.076 ms | 0.00436 |

These are implementation/algorithm results on deterministic workloads. The
historical C++ scheduler uses sorted-vector insertion; the native Julia engine
uses a binary heap. Julia also avoids repeated full-axis dimensional scans and
framework bookkeeping. The table does not establish general stochastic
Rauh/Merisier performance, cold application latency, mesh tessellation, rendering,
light or carbon-coupling performance. Native cones and full placement frames are
computed on both sides; transformed triangle meshes are not requested.

The existing FPA reader is reused in the cold input path. MTG/PSE materialization
and functional coupling remain explicit integration boundaries, not work hidden
inside a claimed core speedup. The deterministic proof does not claim matching
internal PRNG states; source-compatible stochastic sampling is a separate gate.

The geometry ports in `core.jl` retain their original AMAPsim attribution and
LGPL-3.0-or-later notice. The applicable license texts are included here; this
does not change the surrounding package's MIT license.
