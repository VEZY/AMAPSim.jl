# Run only in a disposable Kaimon process: this reloads a private PSE method.
# The baseline is the same PR head before the small Status assembly change.
using PlantSimEngine
const OUT = get(ENV, "AMAPSIM_STATUS_EVIDENCE_OUT", mktempdir())
mkpath(OUT)
include(joinpath(@__DIR__, "measure.jl"))
try
    Base.include(PlantSimEngine, joinpath(@__DIR__, "baseline-organ-function.jl"))
    first_pass("paired_baseline") # compilation/recompilation; not a warm sample
    for iteration in 1:3
        repeated("paired_baseline", iteration)
    end
    empty!(ROWS["samples"])
    Base.include(PlantSimEngine, joinpath(@__DIR__, "retained-organ-function.jl"))
    first_pass("paired_retained")
    for iteration in 1:3
        repeated("paired_retained", iteration)
    end
finally
    Base.include(PlantSimEngine, joinpath(@__DIR__, "retained-organ-function.jl"))
end
