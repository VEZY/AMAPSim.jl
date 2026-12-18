"""Compare the native merisier kernel and its PlantSimEngine adapter on fresh plants."""
module MerisierEquivalent
using AMAPSim, Statistics, TOML
import PlantSimEngine as PSE
include("juliac/app/src/fixture.jl")
const F = DownstreamAMAPSimFixture
const B = F.Adapter
const N = F.Native
const FILE = joinpath(F.ROOT, "test/fixtures/native_originals/merisier.fpa")
const CASES = (:direct_one, :direct_final, :plant_final, :direct_every,
               :plant_every, :direct_slots, :plant_slots, :length_every, :qualification)
const STEPS = 12

function prepare(parameters, config, variant)
    if variant in (:direct_one, :direct_final, :direct_every, :direct_slots)
        return N.NativeModel(parameters; seed=1), nothing
    end
    if variant === :qualification
        fixture = F.construct(config)
        sim = F.prepare_baseline(fixture, config)
    else
        apps = variant === :length_every ?
            (PSE.ModelSpec(F.Bench.LengthProbe(); name=:length_probe, on=PSE.Many(scale=:IN)),) : ()
        plant = B.NativePlant(:plant, parameters; seed=1, development_increment=0.5)
        model = B.scenario((plant,); applications=apps, scales=(Internode=:IN,),
                           geometry=variant !== :plant_final)
        sim = PSE.run!(model; steps=0, outputs=:none)
    end
    return B.native_state(sim.model, :plant).native, sim
end

function advance!(native, ::Nothing, variant)
    steps = variant === :direct_one ? 1 : STEPS
    for i in 1:steps
        N.advance_to!(native, i * (6.0 / steps); geometry=variant === :direct_every)
    end
    variant === :direct_every || N.geometry!(native)
    return nothing
end

function advance!(native, sim, variant)
    for i in 1:STEPS
        PSE.step!(sim)
    end
    # This is the same one-off finalization as in the JuliaC clock.
    variant === :plant_final && N.geometry!(native)
    return nothing
end

function measure(native, sim, variant)
    slots = variant in (:direct_slots, :plant_slots) ? slot_table() : nothing
    GC.gc()
    timing = @timed begin
        if isnothing(slots)
            advance!(native, sim, variant)
        else
            for i in 1:STEPS
                visit!(native, sim, slots, i)
            end
        end
    end
    p = native.plant
    ids = isnothing(sim) ? () : PSE.model_objects(sim.model; scale=:IN)
    @assert length(ids) == (variant in (:length_every, :qualification) ? 2334 : 0)
    @assert p.time == 6 && count(a -> a.active, p.axes) == 637 && count(o -> o.active, p.organs) == 2334
    isnothing(sim) || @assert PSE.current_step(sim) == STEPS
    for obj in ids
        @assert obj.status.observed_length == obj.status.length
    end
    return (; ms=1000timing.time, gc_ms=1000timing.gctime, bytes=timing.bytes,
        compile_ms=1000timing.compile_time, recompile_ms=1000timing.recompile_time,
        exposed=length(ids), draws=Int(p.rng.draws), events=Int(p.processed),
        fingerprint=F.Bench.fingerprint(native))
end

"""Run a discarded warm-up and rotate order. Callbacks run outside the timed interval."""
function compare(; rounds=18, inspect=(args...) -> nothing)
    parameters = AMAPSim.read_parameters(FILE)
    config = F.config(; input=FILE, steps=STEPS, seed=1, increment=0.5, outputs=:none)
    rounds > 0 || throw(ArgumentError("positive number of rounds required"))
    controls = map((:direct_slots, :plant_slots, :qualification)) do v
        native, sim = prepare(parameters, config, v)
        check_visits(native, sim, v === :qualification ? nothing : slot_table())
    end
    @assert allequal(controls)
    rows = NamedTuple[]
    for round in 0:rounds
        for offset in eachindex(CASES)
            variant = CASES[mod1(round+offset, length(CASES))]
            native, sim = prepare(parameters, config, variant)
            result = measure(native, sim, variant)
            round == 0 && inspect(variant, native, sim)
            round > 0 && push!(rows, (; round, variant=String(variant), result...))
        end
    end
    F.verify_sources(config)
    @assert all(r -> r.compile_ms == r.recompile_ms == 0, rows)
    for group in ((:direct_one,:direct_final,:plant_final),
                  (:direct_every,:plant_every,:direct_slots,:plant_slots,:length_every,:qualification))
        @assert length(unique(r.fingerprint for r in rows if Symbol(r.variant) in group)) == 1
    end
    return (; rows, steps=first(controls))
end

function summary_rows(rows)
    map(CASES) do variant
        samples = filter(r -> Symbol(r.variant) === variant, rows)
        (; variant, median_ms=median(getproperty.(samples,:ms)),
           quartiles=quantile(getproperty.(samples,:ms), [0.25,0.75]),
           mb=median(getproperty.(samples,:bytes))/1e6,
           gc_ms=median(getproperty.(samples,:gc_ms)),
           fingerprint=first(samples).fingerprint[1:12])
    end
end

# A fixed-purpose comparison. Materialize the same data products as the
# qualification probe and counter in slots, without the general PSE registry.
mutable struct SlotTable{G}
    ids::Vector{Int}
    geometry::Vector{G}
    lengths::Vector{Float32}
    visits::Vector{Int}
end

snapshot(o) = (base=o.base, tip=o.tip, frame=o.frame, length=o.length,
               diameter_top=o.diameter_top, diameter_bottom=o.diameter_bottom)

function slot_table()
    T = N.NativeAMAPPlantEngine.PlantOrgan
    fields = (:base,:tip,:frame,:length,:diameter_top,:diameter_bottom)
    G = NamedTuple{fields, Tuple{(fieldtype(T, k) for k in fields)...}}
    SlotTable(Int[], G[], Float32[], Int[])
end

function observe!(table, plant)
    empty!(table.ids)
    new = length(plant.organs)
    old = length(table.visits)
    resize!(table.geometry, new)
    resize!(table.lengths, new)
    resize!(table.visits, new)
    fill!(view(table.visits, old+1:new), 0)
    for (id, organ) in enumerate(plant.organs)
        organ.active && plant.axes[organ.axis].active || continue
        push!(table.ids, id)
        table.geometry[id] = snapshot(organ)
        table.lengths[id] = organ.length
        table.visits[id] += 1
    end
    return nothing
end

function visit!(native, sim, table, i)
    if isnothing(sim)
        N.advance_to!(native, 0.5i; geometry=true)
    else
        PSE.step!(sim)
    end
    isnothing(table) || observe!(table, native.plant)
    return nothing
end

function check_visits(native, sim, table)
    rows = NamedTuple[]
    last = Set{Int}()
    for i in 1:STEPS
        visit!(native, sim, table, i)
        if isnothing(table)
            values = [(o.id.value[3], PSE.geometry(o), o.status.observed_length,
                       o.status.qualification_runs) for o in PSE.model_objects(sim.model; scale=:IN)]
            sort!(values; by=first)
        else
            values = [(id, table.geometry[id], table.lengths[id], table.visits[id]) for id in table.ids]
        end
        ids = Set(first.(values))
        push!(rows, (; step=i, active=length(ids), added=length(setdiff(ids,last)),
            removed=length(setdiff(last,ids)), digest=F._digest(values)))
        last = ids
    end
    return rows
end

"""Persist measurements and per-step controls without changing the clocked work."""
function save(path, result)
    ispath(path) && error("Choose a new results path")
    table(rows) = [Dict(string(k) => v for (k,v) in pairs(r)) for r in rows]
    open(path,"w") do io
        TOML.print(io, Dict("rows"=>table(result.rows), "steps"=>table(result.steps),
            "julia"=>string(VERSION), "pse"=>string(pkgversion(PSE)),
            "threads"=>Threads.nthreads(), "input_sha256"=>F._digest_file(FILE)); sorted=true)
    end
end
end
