"""Matched standalone/coupled native execution. Run through Kaimon.

Set AMAPSIM_COUPLED_BASELINE to the dev/native directory extracted from Git
562569a before include. First observations and every setup/preparation phase are
kept separately; only zero-compilation stepping samples enter warm medians.
"""
module NativeCoupledModesBenchmark

using AMAPSim, PlantSimEngine, Statistics, SHA, TOML
const ROOT = pkgdir(AMAPSim)
include(joinpath(ROOT, "dev", "native", "native.jl"))
include(joinpath(ROOT, "dev", "native", "pse.jl"))
const Native = NativeAMAP
const Adapter = NativeAMAPPSE
const CPU_TICKS = Sys.iswindows() ? 1_000.0 : 1_000_000.0

module FrozenBaseline
const DIRECTORY = get(ENV, "AMAPSIM_COUPLED_BASELINE", "")
isfile(joinpath(DIRECTORY, "native.jl")) || error(
    "Set AMAPSIM_COUPLED_BASELINE to the native directory extracted from Git 562569a")
include(joinpath(DIRECTORY, "native.jl"))
end
const Baseline = FrozenBaseline.NativeAMAP

function metric(f)
    start = ccall(:clock, Culong, ())
    result = @timed Base.invokelatest(f)
    return result.value, Dict(
        "cpu_seconds"=>Float64(ccall(:clock, Culong, ())-start)/CPU_TICKS,
        "seconds"=>result.time, "allocated_bytes"=>result.bytes,
        "gc_seconds"=>result.gctime, "compile_seconds"=>result.compile_time,
        "recompile_seconds"=>result.recompile_time)
end

# Compare values rather than serialized object padding or module identity.
function encode!(io, x)
    if x === nothing
        write(io, UInt8(0))
    elseif x isa Bool
        write(io, UInt8(1), UInt8(x))
    elseif x isa Unsigned
        write(io, UInt8(2), UInt8(sizeof(x)), UInt64(x))
    elseif x isa Signed
        write(io, UInt8(3), UInt8(sizeof(x)), Int64(x))
    elseif x isa AbstractFloat
        write(io, UInt8(4), UInt8(sizeof(x)), Float64(x))
    elseif x isa Enum
        write(io, UInt8(5), Int64(Int(x))); encode!(io, nameof(typeof(x)))
    elseif x isa Union{AbstractString,Symbol}
        s = string(x)
        write(io, UInt8(x isa Symbol ? 6 : 7), UInt64(ncodeunits(s))); write(io, codeunits(s))
    elseif x isa AbstractDict
        write(io, UInt8(11), UInt64(length(x)))
        for key in sort!(collect(keys(x)); by=repr)
            encode!(io, key); encode!(io, x[key])
        end
    elseif x isa AbstractArray
        write(io, UInt8(8), UInt64(ndims(x)))
        for n in size(x); write(io, UInt64(n)); end
        for value in x; encode!(io, value); end
    elseif x isa Tuple
        write(io, UInt8(9), UInt64(length(x)))
        for value in x; encode!(io, value); end
    else
        fields = fieldnames(typeof(x))
        write(io, UInt8(10), UInt64(length(fields))); encode!(io, nameof(typeof(x)))
        for name in fields; encode!(io, name); encode!(io, getfield(x, name)); end
    end
    return nothing
end

PlantSimEngine.@process "benchmark_local_development" verbose=false
struct LocalControl <: AbstractBenchmark_Local_DevelopmentModel end
PlantSimEngine.inputs_(::LocalControl) =
    (_native_pse_state=Required(Adapter.NativePSEState),)
PlantSimEngine.outputs_(::LocalControl) = (
    development_rate=1.0, axis_development_rates=Dict{Int,Float64}(),
    local_control_frame=0, selected_axis=0)
PlantSimEngine.variable_contracts_(::LocalControl) = (
    development_rate=Adapter.DEVELOPMENT_RATE_CONTRACT,
    axis_development_rates=Adapter.AXIS_DEVELOPMENT_RATES_CONTRACT)

function selected_axis(native)
    for (id, axis) in pairs(native.plant.axes)
        id > 1 && axis.active && !axis.state.ended && return id
    end
    index = findfirst(axis -> axis.active && !axis.state.ended, native.plant.axes)
    index === nothing && error("Local-clock benchmark requires a growing axis at frame two")
    return index
end

local_rates(step, id) = step == 2 ? Dict(id=>0.0) :
    step == 3 ? Dict(id=>0.5) : Dict{Int,Float64}()

function PlantSimEngine.run!(::LocalControl, status, environment, constants, context)
    status.local_control_frame += 1
    step = status.local_control_frame
    step == 2 && (status.selected_axis = selected_axis(status._native_pse_state.native))
    status.development_rate = 1.0
    status.axis_development_rates = local_rates(step, status.selected_axis)
    return nothing
end

function clock_fingerprint(control)
    io = IOBuffer()
    state = (physical_time=control.physical_time,
        default_development=control.default_development,
        last_dispatch_physical=control.last_dispatch_physical,
        axis_progress=[Native.axis_development(control,id) for id in 1:control.axis_count],
        overrides=control.overrides, pruning_deadlines=control.pruning_deadlines,
        default_segments=control.default_segments, clocks=control.clocks)
    encode!(io, state)
    return bytes2hex(sha256(take!(io)))
end

function sample_local(parameters, horizon, steps, variant)
    increment = Float64(horizon)/steps
    if variant === :native_local
        value, setup = metric(()->begin
            native = Native.NativeModel(parameters; seed=1)
            (native, Native.LocalDevelopment(native))
        end)
        native, control = value
        id = 0
        _, runtime = metric(()->begin
            for step in 1:steps
                step == 2 && (id=selected_axis(native))
                Native.advance_development!(native, control, increment;
                    default_rate=1.0, axis_rates=local_rates(step,id), geometry=true)
            end
        end)
        return native, control, Dict{String,Any}("setup"=>setup,
            "runtime"=>runtime, "selected_axis"=>id)
    end
    model, setup = metric(()->Adapter.scenario((Adapter.NativePlant(:tree,
        parameters; seed=1),); mode=:coupled,
        applications=(ModelSpec(LocalControl(); name=:local_control,
            on=Many(scale=:Plant)),),
        environment=(duration=increment, duration_seconds=increment,)))
    simulation, preparation = metric(()->PlantSimEngine.run!(model; steps=0, outputs=:none))
    _, runtime = metric(()->PlantSimEngine.continue!(simulation; steps))
    state = Adapter.native_state(model, :tree)
    @assert length(model_objects(model))==2
    return state.native, state.development, Dict{String,Any}("setup"=>setup,
        "scenario_preparation"=>preparation, "runtime"=>runtime,
        "selected_axis"=>model_status(model,:tree).selected_axis)
end

"""Compare direct and PSE-controlled sparse clocks on an identical stressed trajectory.

Frame two arrests one existing growing axis, frame three gives it half rate,
and frame four removes the override. No organ models or resource policy are
included. The direct local engine is the equivalent-work control; the
unstressed legacy trajectory and C++ are not controls for this workload.
"""
function execute_local_case(input, horizon; output_path, steps=4, warm_samples=3)
    steps==4 && warm_samples>0 || throw(ArgumentError("four frames and positive samples required"))
    ispath(output_path) && error("Preserve existing measurements: $output_path")
    parameters = AMAPSim.read_parameters(input)
    source = joinpath(ROOT,"dev","native")
    report = Dict{String,Any}("complete"=>false, "input"=>input,
        "input_sha256"=>bytes2hex(sha256(read(input))), "horizon"=>Float64(horizon),
        "steps"=>steps, "julia"=>string(VERSION), "rows"=>Any[],
        "source_sha256"=>Dict(name=>bytes2hex(sha256(read(joinpath(source,name))))
            for name in readdir(source) if endswith(name,".jl")),
        "benchmark_sha256"=>bytes2hex(sha256(read(@__FILE__))),
        "scope"=>"Same sparse replacement clock frames and geometry boundaries in direct native and PSE arms. Frame1default, frame2one existing growing axis zero, frame3half, frame4fallback. Setup/preparation separate, first observation excluded, zero compilation in warm stepping. Full botanical/geometry/RNG/event queue and local clock progress/history fingerprints must match; no comparison to unstressed C++ trajectory.")
    save() = open(output_path,"w") do io; TOML.print(io,report;sorted=true); end
    expected = expected_clock = nothing
    variants = (:native_local,:pse_local)
    try
        for index in 0:warm_samples, offset in eachindex(variants)
            variant = variants[mod1(index+offset,length(variants))]
            GC.gc()
            native, control, row = Base.invokelatest(sample_local,
                parameters,horizon,steps,variant)
            full, clock = fingerprint(native), clock_fingerprint(control)
            expected===nothing && (expected=full)
            expected_clock===nothing && (expected_clock=clock)
            row["variant"]=string(variant); row["sample"]=index
            row["full_native_fingerprint"]=full; row["local_clock_fingerprint"]=clock
            row["equal_full_native_state"]=full==expected
            row["equal_local_clock_state"]=clock==expected_clock
            row["used_local_clock"]=control.used_local
            row["created_organ_slots"]=length(native.plant.organs)
            row["active_organs"]=count(organ->organ.active,native.plant.organs)
            row["warm"]=index>0&&row["runtime"]["compile_seconds"]==
                row["runtime"]["recompile_seconds"]==0
            push!(report["rows"],row);save()
            @assert row["equal_full_native_state"]&&row["equal_local_clock_state"]
            @assert row["used_local_clock"]&&row["selected_axis"]>0
            index==0 || @assert row["warm"]
        end
        report["warm_summary"]=Dict(string(v)=>Dict(k=>median(row["runtime"][k]
            for row in report["rows"] if row["variant"]==string(v)&&row["sample"]>0)
            for k in keys(first(report["rows"])["runtime"])) for v in variants)
        report["complete"]=true;save()
    catch error
        report["failure"]=sprint(showerror,error,catch_backtrace());save();rethrow()
    end
    return (complete=true,rows=length(report["rows"]))
end

function fingerprint(native; architecture_only=false)
    io = IOBuffer()
    for name in fieldnames(typeof(native.plant))
        name === :parameters && continue
        encode!(io, name)
        if architecture_only && name === :organs
            encode!(io, [(site=o.site, axis=o.axis, rank=o.rank, active=o.active)
                for o in native.plant.organs])
        else
            encode!(io, getfield(native.plant, name))
        end
    end
    return bytes2hex(sha256(take!(io)))
end

function sample(parameters, horizon, steps, variant)
    increment = Float64(horizon)/steps
    if variant in (:baseline, :reference)
        engine = variant === :baseline ? Baseline : Native
        native, setup = metric(()->engine.NativeModel(parameters; seed=1))
        _, runtime = metric(()->begin
            for _ in 1:steps
                engine.advance_to!(native, native.plant.time+increment; geometry=true)
            end
        end)
        return native, Dict{String,Any}("setup"=>setup, "runtime"=>runtime)
    end
    sf = variant === :structure_function
    model, setup = metric(()->begin
        plant = Adapter.NativePlant(:tree, parameters; seed=1,
            development_increment=increment)
        clock = ModelSpec(Adapter.ConstantDevelopmentRate(; rate_per_second=1.0);
            name=:development, on=Many(scale=:Plant))
        if sf
            models = (
                demand=Adapter.FrustumGrowthDemand(; density_gDM_per_cm3=0.5,
                    construction_cost_gC_per_gDM=0.5, cm_per_native_unit=0.01),
                allocation=Adapter.SequentialGrowthAllocation(; initial_reserve_gC=1.0e6),
                expansion=Adapter.IsometricExpansion(),
            )
            Adapter.scenario((plant,); mode=:coupled, applications=(clock,), growth_models=models,
                environment=(duration=increment, duration_seconds=increment,
                    cumulative_carbon_supply_gC=0.0,))
        else
            Adapter.scenario((plant,); mode=:coupled, applications=(clock,),
                environment=(duration=increment, duration_seconds=increment,))
        end
    end)
    simulation, preparation = metric(()->PlantSimEngine.run!(model; steps=0, outputs=:none))
    _, runtime = metric(()->PlantSimEngine.continue!(simulation; steps))
    native = Adapter.native_state(model, :tree).native
    status = model_status(model, :tree)
    row = Dict{String,Any}("setup"=>setup, "scenario_preparation"=>preparation,
        "runtime"=>runtime, "pse_objects"=>length(model_objects(model)))
    @assert isempty(model_objects(model; scale=:Leaf))
    @assert isempty(model_objects(model; scale=:Axis))
    @assert isempty(model_objects(model; scale=:Internode))
    if sf
        row["carbon_balance"] = Dict("spent_gC"=>status.spent_carbon_gC,
            "remaining_gC"=>status.remaining_carbon_gC,
            "credited_supply_gC"=>status.credited_carbon_supply_gC)
        @assert 1.0e6+status.credited_carbon_supply_gC ≈
            status.spent_carbon_gC+status.remaining_carbon_gC
    end
    return native, row
end

function execute_case(input, horizon; output_path, steps=4, warm_samples=3,
    include_structure_function=true)
    steps>0 && warm_samples>0 || throw(ArgumentError("positive steps/samples required"))
    ispath(output_path) && error("Preserve existing measurements: $output_path")
    parameters = AMAPSim.read_parameters(input)
    variants = include_structure_function ?
        (:baseline, :reference, :coupled_identity, :structure_function) :
        (:baseline, :reference, :coupled_identity)
    source = joinpath(ROOT, "dev", "native")
    hashes(dir) = Dict(name=>bytes2hex(sha256(read(joinpath(dir,name))))
        for name in readdir(dir) if endswith(name,".jl"))
    report = Dict{String,Any}("complete"=>false, "input"=>input,
        "input_sha256"=>bytes2hex(sha256(read(input))), "horizon"=>Float64(horizon),
        "steps"=>steps, "rows"=>Any[], "julia"=>string(VERSION),
        "candidate_sha256"=>hashes(source), "baseline_sha256"=>hashes(FrozenBaseline.DIRECTORY),
        "benchmark_sha256"=>bytes2hex(sha256(read(@__FILE__))),
        "scope"=>"Fresh constructor/scenario setup and preparation reported separately. Stepping includes native analytic geometry at equal boundaries, no output history or declared organ Objects. Loading/parsing/export/fingerprints outside clocks. Baseline/reference/coupled_identity have equivalent full native state. structure_function adds demand, allocation and actual expansion; architecture/RNG match, realized geometry may differ by explicit growth law. First observation excluded; order rotates; accepted warm stepping compiles zero seconds.")
    save() = open(output_path,"w") do io; TOML.print(io,report;sorted=true); end
    expected = expected_architecture = nothing
    try
        for index in 0:warm_samples, offset in eachindex(variants)
            variant = variants[mod1(index+offset, length(variants))]
            GC.gc()
            native, row = Base.invokelatest(sample, parameters, horizon, steps, variant)
            full = fingerprint(native)
            architecture = fingerprint(native; architecture_only=true)
            expected === nothing && (expected=full)
            expected_architecture === nothing && (expected_architecture=architecture)
            row["variant"] = string(variant); row["sample"] = index
            row["created_organ_slots"] = length(native.plant.organs)
            row["active_organs"] = count(organ->organ.active, native.plant.organs)
            row["created_axis_slots"] = length(native.plant.axes)
            row["active_axes"] = count(axis->axis.active, native.plant.axes)
            row["full_native_fingerprint"] = full
            row["architecture_fingerprint"] = architecture
            row["equal_architecture_rng"] = architecture == expected_architecture
            row["equal_full_native_state"] = full == expected
            row["warm"] = index>0 &&
                row["runtime"]["compile_seconds"]==row["runtime"]["recompile_seconds"]==0
            push!(report["rows"], row); save()
            @assert row["equal_architecture_rng"] "Architecture or RNG differs"
            variant === :structure_function || @assert row["equal_full_native_state"]
            index==0 || @assert row["warm"] "Warm sample still compiles"
        end
        report["warm_summary"] = Dict(string(v)=>Dict(k=>median(row["runtime"][k]
            for row in report["rows"] if row["variant"]==string(v) && row["sample"]>0)
            for k in keys(first(report["rows"])["runtime"])) for v in variants)
        report["complete"] = true; save()
    catch error
        report["failure"] = sprint(showerror,error,catch_backtrace());save();rethrow()
    end
    return (complete=true, rows=length(report["rows"]))
end

end # module NativeCoupledModesBenchmark
