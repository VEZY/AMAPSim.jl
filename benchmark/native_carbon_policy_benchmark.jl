"""Matched native/PSE carbon-policy measurements; load and execute through Kaimon.

`execute_case(input, horizon; output_path, steps=4, warm_samples=3,
include_reference=true)` records cold and warm observations separately. The
history-based PSE reference is deliberately optional for large trees. All arms
use fresh arenas and the same geometry boundaries; model/scenario preparation
is outside the measured stepping interval.
"""
module NativeCarbonPolicyBenchmark
using AMAPSim, PlantSimEngine, Statistics, TOML, SHA
const ROOT = pkgdir(AMAPSim)
include(joinpath(ROOT, "dev", "native", "native.jl"))
include(joinpath(ROOT, "dev", "native", "pse.jl"))
include(joinpath(ROOT, "examples", "growth_demand", "models.jl"))
const Native = NativeAMAP
const Adapter = NativeAMAPPSE
const G = GrowthDemandModels
const ORGANS = (
    Internode=(potential_dry_mass_g=0.5, construction_cost_gC_per_gDM=0.5),
    Leaf=(potential_dry_mass_g=0.25, construction_cost_gC_per_gDM=0.5),
)
const RESERVE = 1.0e6
const CPU_CLOCK_TICKS_PER_SECOND = Sys.iswindows() ? 1_000.0 : 1_000_000.0

function metric(f)
    before = ccall(:clock, Culong, ())
    observation = @timed Base.invokelatest(f)
    return observation.value, Dict("cpu_seconds"=>Float64(ccall(:clock, Culong, ())-before)/CPU_CLOCK_TICKS_PER_SECOND,
        "seconds"=>observation.time, "allocated_bytes"=>observation.bytes,
        "gc_seconds"=>observation.gctime, "compile_seconds"=>observation.compile_time,
        "recompile_seconds"=>observation.recompile_time)
end

snapshot(x::Union{Number,Symbol,AbstractString,Nothing,Missing}) = x
snapshot(x::AbstractArray) = (size(x), map(snapshot, collect(x)))
snapshot(x::Tuple) = map(snapshot, x)
snapshot(x) = NamedTuple{fieldnames(typeof(x))}(
    map(name -> snapshot(getfield(x, name)), fieldnames(typeof(x))))
function native_snapshot(model)
    plant = model.plant
    names = filter(!=(:parameters), fieldnames(typeof(plant)))
    return NamedTuple{names}(map(name -> snapshot(getfield(plant, name)), names))
end

function reference_scenario(plant)
    demand = ModelSpec(G.MassConstructionDemand(; organs=ORGANS);
        name=:demand, on=Many(scale=:Plant),
        inputs=(growth_intents=One(within=Self(),
            application=:native_architecture, var=:growth_intents),))
    allocation = ModelSpec(G.CarbonReserveAllocation(; initial_reserve_gC=RESERVE);
        name=:allocation, on=Many(scale=:Plant), inputs=(
            growth_intents=One(within=Self(), application=:native_architecture,
                var=:growth_intents),
            realized_growth_intents=One(within=Self(), application=:native_architecture,
                var=:realized_growth_intents),
            demand_history=One(within=Self(), application=:demand, var=:demand_history),))
    return Adapter.scenario((plant,); applications=(demand, allocation),
        before_growth_calls=(demand=One(within=Self(), application=:demand),),
        growth_allocation_call=One(within=Self(), application=:allocation),
        environment=(cumulative_carbon_supply_gC=0.0,))
end

function ledger(bank)
    return Dict{String,Any}("spent_gC"=>bank.spent_gC,
        "remaining_gC"=>bank.budget_gC-bank.spent_gC,
        "credited_supply_gC"=>bank.credited_supply_gC,
        "allocated_count"=>bank.allocated_count,
        "deferred_count"=>bank.deferred_count)
end

function sample(parameters, horizon, steps, variant)
    if variant in (:direct, :native_policy)
        setup_value, setup = metric(()->begin
            model = Native.NativeModel(parameters; seed=1)
            policy = variant === :direct ? nothing :
                Adapter.FixedCarbonPolicy(; organs=ORGANS, initial_reserve_gC=RESERVE)
            control = policy === nothing ? nothing :
                Adapter._new_carbon_control(policy, Dict{Int,Symbol}())
            (model, control, policy)
        end)
        native, control, policy = setup_value
        _, runtime = metric(()->begin
            for _ in 1:steps
                if control !== nothing
                    Adapter._prepare_carbon_budget!(control.before_growth.bank,
                        Adapter._carbon_policy_frame(policy, 0.0))
                end
                Native.advance_to!(native, native.plant.time+horizon/steps;
                    geometry=true, growth_control=control)
                control === nothing || Adapter._discard_stale_carbon_quotes!(
                    control.before_growth.bank, control)
            end
        end)
        balance = control === nothing ? nothing : ledger(control.before_growth.bank)
        return native, Dict{String,Any}("setup"=>setup, "runtime"=>runtime), balance
    end
    model, setup = metric(()->begin
        plant = Adapter.NativePlant(:tree, parameters; seed=1,
            development_increment=horizon/steps)
        variant === :reference_pse ? reference_scenario(plant) :
            Adapter.scenario((plant,); carbon_policy=Adapter.FixedCarbonPolicy(
                    organs=ORGANS, initial_reserve_gC=RESERVE),
                environment=(cumulative_carbon_supply_gC=0.0,))
    end)
    simulation, preparation = metric(()->PlantSimEngine.run!(model; steps=0, outputs=:none))
    _, runtime = metric(()->PlantSimEngine.continue!(simulation; steps))
    state = Adapter.native_state(model, :tree)
    status = PlantSimEngine.model_status(model, :tree)
    balance = variant === :reference_pse ? Dict{String,Any}(
        "spent_gC"=>status.spent_carbon_gC,
        "remaining_gC"=>status.remaining_carbon_gC,
        "credited_supply_gC"=>status.credited_carbon_supply_gC,
        "allocated_count"=>length(status.allocation_history),
        "deferred_count"=>status.deferred_growth_count) :
        ledger(state.growth_control.before_growth.bank)
    @assert isempty(PlantSimEngine.model_objects(model; scale=:Leaf))
    @assert isempty(PlantSimEngine.model_objects(model; scale=:Internode))
    return state.native, Dict{String,Any}("setup"=>setup,
        "scenario_preparation"=>preparation, "runtime"=>runtime), balance
end

function execute_case(input, horizon; output_path, steps=4, warm_samples=3,
    include_reference=true)
    steps>0 && warm_samples>0 || throw(ArgumentError("positive steps/samples required"))
    ispath(output_path) && error("Preserve existing measurements: $output_path")
    parameters = AMAPSim.read_parameters(input)
    variants = include_reference ? (:direct, :native_policy, :cached_pse, :reference_pse) :
        (:direct, :native_policy, :cached_pse)
    source = joinpath(ROOT, "dev", "native")
    report = Dict{String,Any}("complete"=>false, "input"=>input,
        "input_sha256"=>bytes2hex(sha256(read(input))), "horizon"=>Float64(horizon),
        "steps"=>steps, "julia"=>string(VERSION), "rows"=>Any[],
        "source_sha256"=>Dict(name=>bytes2hex(sha256(read(joinpath(source,name))))
            for name in readdir(source) if endswith(name,".jl")),
        "benchmark_sha256"=>bytes2hex(sha256(read(@__FILE__))),
        "clock_contract"=>"Fresh state. Constructor/scenario setup and scenario preparation separate from growth. Stepping includes analytic geometry at each equal boundary, output history disabled. Native policy and cached PSE have identical fixed per-organ prices and settlement arithmetic; history-based PSE reference small only. Raw direct arm has no resource accounting and is context, not an equivalent resource workload. First observation excluded; order rotates.")
    save() = open(output_path,"w") do io; TOML.print(io,report;sorted=true); end
    expected_native = nothing
    expected_ledger = nothing
    try
        for index in 0:warm_samples, offset in eachindex(variants)
            variant = variants[mod1(index+offset,length(variants))]
            GC.gc()
            native, row, carbon = Base.invokelatest(sample,parameters,horizon,steps,variant)
            state = native_snapshot(native)
            expected_native===nothing && (expected_native=state)
            equal_native = isequal(state,expected_native)
            if carbon !== nothing
                expected_ledger===nothing && (expected_ledger=carbon)
                row["carbon_ledger"] = carbon
                row["equal_carbon_ledger"] = isequal(carbon,expected_ledger)
                @assert row["equal_carbon_ledger"] "Carbon balance or realization counts differ"
                @assert carbon["spent_gC"]+carbon["remaining_gC"]≈RESERVE+carbon["credited_supply_gC"]
                @assert carbon["allocated_count"]==length(native.plant.organs)
            end
            row["variant"] = string(variant)
            row["sample"] = index
            row["equal_full_native_state"] = equal_native
            row["warm"] = index>0 && row["runtime"]["compile_seconds"]==row["runtime"]["recompile_seconds"]==0
            push!(report["rows"],row);save()
            @assert equal_native "Native architecture, RNG, events or trace differ"
            index==0 || @assert row["warm"] "Warm observation still compiled"
        end
        report["warm_summary"] = Dict(string(v)=>Dict(k=>median(row["runtime"][k]
            for row in report["rows"] if row["variant"]==string(v)&&row["sample"]>0)
            for k in keys(first(report["rows"])["runtime"])) for v in variants)
        report["organs"] = first(row["carbon_ledger"]["allocated_count"] for row in report["rows"] if haskey(row,"carbon_ledger"))
        report["complete"] = true;save()
    catch error
        report["failure"]=sprint(showerror,error,catch_backtrace());save();rethrow()
    end
    return (complete=true, rows=length(report["rows"]), organs=report["organs"])
end
end
