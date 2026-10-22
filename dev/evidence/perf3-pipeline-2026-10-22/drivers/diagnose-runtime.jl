const STARTED=time_ns()
module Probe
using AMAPSim, TOML
include("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/benchmark/perf3_geometry.jl")
const G=AMAPSimPerf3Geometry
function record()
    s=G.Growth.GrowthSession(:rauh;seed=1,max_horizon=3.,step=.25)
    r=G.live_record(s)
    expected=TOML.parsefile("/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin.toml")["snapshots"][1]["source_sha256"]
    return (session=s,record=r,expected=expected,digest=G.digest(r))
end
end
before=Probe.record()
Core.eval(Main, :(using AMAPSim, LinearAlgebra))
after=Probe.G.live_record(before.session)
demanded=Probe.G.digest(after)
@assert before.digest != before.expected && demanded == before.expected
result=Dict("status"=>"confirmed_main_import_repr_qualification",
    "before_sha256"=>before.digest,"expected_sha256"=>before.expected,"after_sha256"=>demanded,
    "same_source_attributes"=>before.record.attributes==after.attributes,
    "same_parameters"=>before.record.parameters==after.parameters,
    "same_full_architecture_rng"=>before.record.architecture_rng==after.architecture_rng,
    "same_pse_step"=>before.record.simulation_step==after.simulation_step,
    "before_status_repr"=>before.record.status,"after_status_repr"=>after.status,
    "seconds"=>(time_ns()-STARTED)/1e9)
open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"runtime-diagnosis.toml"),"w") do io
    Probe.TOML.print(io,result;sorted=true)
end
println("RUNTIME_DIAGNOSIS_CONFIRMED seconds=",result["seconds"])
