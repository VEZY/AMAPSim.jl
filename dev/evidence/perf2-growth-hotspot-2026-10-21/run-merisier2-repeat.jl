# Supplemental warm-only comparison after a mixed first measurement pair.
# Kaimon parent enforces 240 s. Keep both original and repeat measurements.
# Production functions remain compiled normally at O2; barriers are driver-only.
using AMAPSim, TOML, LinearAlgebra
import PlantSimEngine as PSE
BLAS.set_num_threads(1)
include(joinpath(pkgdir(AMAPSim),"benchmark","perf2_compilation.jl"))
const Perf = AMAPSimPerf2
const OUTPUT = ENV["AMAPSIM_PERF2_OUTPUT_DIR"]
const INPUT = joinpath(pkgdir(AMAPSim),first(Perf.INPUTS["merisier"]))
const STARTED = time_ns()
metric(t) = Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,
    "recompile_seconds"=>t.recompile_time,"allocated_bytes"=>t.bytes,
    "allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)

function growth_sample()
    parameters = Base.invokelatest(AMAPSim.read_parameters,INPUT)
    topology = Base.invokelatest(AMAPSim.build_initial_topology,parameters;stage=0)
    model = Base.invokelatest(AMAPSim.build_model,topology;development_increment=0.0,parameters,seed=1)
    measured = @timed Base.invokelatest(AMAPSim.advance_to!,model,2;outputs=:none)
    topology.plant[:Stage] = 2
    result = AMAPSim.GeneratedPlant(parameters,topology,model,measured.value,2,UInt64(1))
    return measured,result
end

function run_repeat()
    rows = Dict{String,Any}[]
    baseline = nothing
    for scope in ("public_generate_plant","simulation"), iteration in 0:11
        (time_ns()-STARTED)/1e9 < 210 || error("repeat soft budget exhausted")
        println("REPEAT_BEGIN scope=",scope," iteration=",iteration," elapsed_seconds=",(time_ns()-STARTED)/1e9);flush(stdout)
        GC.gc()
        if scope == "simulation"
            measured,result = Base.invokelatest(growth_sample)
        else
            measured = @timed Base.invokelatest(AMAPSim.generate_plant,INPUT;stage=2,seed=1,outputs=:none)
            result = measured.value
        end
        state = Base.invokelatest(Perf.state_record,result)
        outputs = Base.invokelatest(Perf.output_hash,result)
        state == Base.invokelatest(Perf.state_record,result) || error("observation mutated state/RNG")
        equality = (state,outputs)
        baseline === nothing ? (baseline=equality) : equality == baseline || error("fresh results differ")
        push!(rows,merge(metric(measured),Dict("scope"=>scope,"iteration"=>iteration,
            "sample_kind"=>iteration==0 ? "discarded_warmup" : "warm_fresh_state",
            "state"=>state,"output_sha256"=>outputs)))
        open(joinpath(OUTPUT,"repeat.partial.toml"),"w") do io
            TOML.print(io,Dict("status"=>"running","measurements"=>rows);sorted=true)
        end
        println("REPEAT_SAMPLE_COMPLETE scope=",scope," iteration=",iteration);flush(stdout)
    end
    report = Dict("status"=>"complete","profile"=>"merisier","stage"=>2,"seed"=>1,
        "warm_samples_per_scope"=>11,"provenance"=>Perf.Perf1.source_metadata(),
        "hard_seconds"=>240,"soft_seconds_after_include"=>210,"measurements"=>rows,
        "limit"=>"One additional serial process pair, pre-existing caches; first rows are discarded warmups. No geometry/mesh or retained-size traversal. Base.invokelatest barriers avoid driver constant propagation; identical dispatch overhead is included in both revisions. State/output/RNG controls are outside timers.")
    open(joinpath(OUTPUT,"repeat.toml"),"w") do io
        TOML.print(io,report;sorted=true)
    end
    println("REPEAT_COMPLETE elapsed_seconds=",(time_ns()-STARTED)/1e9);flush(stdout)
end
Base.invokelatest(run_repeat)
