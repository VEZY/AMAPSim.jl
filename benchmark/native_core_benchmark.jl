module NativeCoreBenchmark
import AMAPSim
using TOML,SHA,Serialization,Statistics
const SOURCE_DIR=normpath(joinpath(@__DIR__,"..","dev","native"))
include(joinpath(SOURCE_DIR,"native.jl"))
const N=NativeAMAP.NativeAMAPPlantEngine
const R=NativeAMAP.NativeAMAPLegacyRNG
function prepare(parameters)
 q=NativeAMAP.NativeAMAPScientificCore.compile_parameters(parameters)
 g=NativeAMAP.NativeAMAPLegacyParameters.compile_parameters(parameters)
 plant=N.initialize(q,R.ObservedRNG(1);compiled=true)
 (;plant,geometry_parameters=g)
end
const PHASES=("parse","setup","growth","geometry")
function digest(value)
    io=IOBuffer();serialize(io,value);bytes2hex(sha256(take!(io)))
end
function metric(f)
    before=ccall(:clock,Culong,())
    t=@timed Base.invokelatest(f)
    after=ccall(:clock,Culong,())
    t.value,Dict{String,Any}("seconds"=>t.time,"cpu_seconds"=>Float64(after-before)/1_000_000,
        "compile_seconds"=>t.compile_time,"recompile_seconds"=>t.recompile_time,
        "allocated_bytes"=>t.bytes,"allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)
end
function save(path,data)
    open(path*".partial","w") do io;TOML.print(io,data;sorted=true);end
    mv(path*".partial",path;force=true)
end
observation(tree)=N.observations(tree)
function sample(fpa,stage,index,snapshot_path)
    # Nothing from the previous fresh simulation escapes except hashes/counts.
    GC.gc()
    parameters,parse=metric(()->AMAPSim.read_parameters(fpa))
    bundle,setup=metric(()->prepare(parameters))
    tree=bundle.plant
    _,growth=metric(()->N.advance_to!(tree,stage))
    _,geometry=metric(()->N.geometry!(tree;geometry_draws=R.geometry_draws(tree),geometry_parameters=bundle.geometry_parameters))
    phases=Dict("parse"=>parse,"setup"=>setup,"growth"=>growth,"geometry"=>geometry)
    target=Dict(key=>sum(phases[phase][key] for phase in ("setup","growth","geometry"))
        for key in keys(setup))
    kernel=Dict(key=>sum(phases[phase][key] for phase in ("growth","geometry"))
        for key in keys(growth))
    observed=observation(tree)
    index==0 && save(snapshot_path,observed)
    obs_sha=digest(observed)
    Dict{String,Any}("sample"=>index,"warm"=>index>0&&all(p["compile_seconds"]==p["recompile_seconds"]==0 for p in values(phases)),
        "phases"=>phases,"target_excluding_parse"=>target,"growth_geometry"=>kernel,
        "observation_sha256"=>obs_sha,"counts"=>observed["counts"],
        "development_time"=>observed["development_time"],"last_event_time"=>observed["last_event_time"])
end
"""Measure fresh setup/growth/geometry and export a snapshot for an independent gate.

The output directory must exist; existing result files are preserved. Parsing,
export, explicit GC and validation are outside the warm target. Use Julia via
Kaimon, one compute thread/O2, and serialize Julia/C++ measurement windows.
Reported times remain unqualified until a separate complete C++ comparison passes.
"""
function execute_case(fpa,stage,label;output_directory, warm_samples=7,expected_axes=nothing,expected_organs=nothing,expected_last=nothing)
    isdir(output_directory) || throw(ArgumentError("output_directory must exist"))
    warm_samples >= 1 || throw(ArgumentError("warm_samples must be positive"))
    path=joinpath(output_directory,"discovery-"*label*".toml")
    snapshot=joinpath(output_directory,"discovery-"*label*"-snapshot.toml")
    ispath(path)&&error("Preserve existing result: $path")
    report=Dict{String,Any}("complete"=>false,"label"=>label,"input"=>fpa,
        "input_sha256"=>bytes2hex(sha256(read(fpa))),"stage"=>Float64(stage),"samples"=>Any[],
        "source_sha256"=>Dict(name=>bytes2hex(sha256(read(joinpath(SOURCE_DIR,name)))) for name in readdir(SOURCE_DIR) if endswith(name,".jl")),
        "snapshot"=>snapshot,"julia"=>string(VERSION),"threads"=>Threads.nthreads(),
        "opt_level"=>Int(Base.JLOptions().opt_level),
        "target_clock"=>"Each fresh setup compiles normalized parameter records to concrete native config and initializes arena/queue; then full growth and retained analytic geometry including3basisvectors. Parsing measured separately; snapshots/export/validation/explicitGC outside clocks.",
        "independent_cpp_comparison_required"=>true,"seed"=>1,
        "support"=>"Original biological input, natural source-compatible LP64 RNG, standard scientific growth tables and explicit source-Float32 geometry import; no MTG/PSE in hot path. Timing is unqualified until a separate complete C++ output comparison passes.")
    save(path,report);expected=nothing
    try
        for index in 0:warm_samples
            row=Base.invokelatest(sample,fpa,Float64(stage),index,snapshot)
            push!(report["samples"],row);save(path,report)
            expected_axes===nothing || @assert row["counts"]["axes"]==expected_axes "Axis count differs from independent C++ reference"
            expected_organs===nothing || @assert row["counts"]["realized"]==expected_organs "Organ count differs from independent C++ reference"
            expected_last===nothing || @assert row["last_event_time"]==expected_last "Last event clock differs from C++"
            if expected===nothing;expected=row["observation_sha256"];end
            @assert row["observation_sha256"]==expected "Fresh native repetitions differ"
            @assert row["development_time"]==Float64(stage) "Requested horizon not reached"
            index==0 || @assert row["warm"] "Warm sample includes compilation/recompilation"
        end
        warm=report["samples"][2:end]
        report["warm_summary"]=Dict("sample_count"=>length(warm),
            "target"=>Dict(k=>median(r["target_excluding_parse"][k] for r in warm) for k in keys(first(warm)["target_excluding_parse"])),
            "growth_geometry"=>Dict(k=>median(r["growth_geometry"][k] for r in warm) for k in keys(first(warm)["growth_geometry"])))
        report["complete"]=true;save(path,report)
        (;complete=true,label,warm_samples=length(warm),counts=last(warm)["counts"],output=path)
    catch exception
        report["failure"]=sprint(showerror,exception,catch_backtrace());save(path,report);rethrow()
    end
end
end
