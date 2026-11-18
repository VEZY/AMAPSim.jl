module DownstreamAMAPSimChecks
using Test
import PlantSimEngine as PSE
include(joinpath(@__DIR__, "app", "src", "fixture.jl"))
const F = DownstreamAMAPSimFixture

function check_case(; nplants=1, steps=2, outputs=:all, increment=.5, seed=1, input=nothing)
    forcing = isnothing(input) ? NamedTuple() : (; input)
    config = F.config(; nplants, steps, outputs, increment, seed, forcing...)
    control, candidate = F.construct(config), F.construct(config)
    F.admission(control); F.admission(candidate)
    ordinary = F.prepare_baseline(control, config)
    simulation = F.prepare_baseline(candidate, config)
    @test F.fingerprint(ordinary, control) == F.fingerprint(simulation, candidate)
    work = NamedTuple[]
    for _ in 1:steps
        PSE.step!(ordinary)
        PSE.step!(simulation)
        @test F.fingerprint(ordinary, control) == F.fingerprint(simulation, candidate)
        push!(work, F.work(simulation, candidate))
    end
    # A fresh scenario shares neither runtime state nor its scientific RNG.
    independent = F.construct(config)
    other = F.prepare_baseline(independent, config)
    original_state = F.Adapter.native_state(candidate.model, first(candidate.plant_ids))
    other_state = F.Adapter.native_state(independent.model, first(independent.plant_ids))
    @test PSE.current_step(other) == 0
    @test original_state !== other_state
    @test original_state.native.plant.rng !== other_state.native.plant.rng
    before = F.fingerprint(simulation, candidate)
    PSE.step!(other)
    @test F.fingerprint(simulation, candidate) == before
    F.verify_sources(config)
    return (; plants=nplants, steps, outputs, work=last(work))
end

function run_checks(; steps=16)
    cases = NamedTuple[]
    result = @testset "AMAP full architecture/geometry scenario on shared PSE" begin
        for nplants in (1, 4), outputs in (:all, :none)
            push!(cases, check_case(; nplants, steps, outputs))
        end
        stochastic = check_case(; nplants=1, steps=8, outputs=:all,
            input=joinpath(F.ROOT, "test", "fixtures", "native_originals", "merisier.fpa"))
        @test sum(state.rng_draws for state in stochastic.work.native) > 0
        push!(cases, stochastic)
    end
    return (; passes=result.n_passed, failures=length(result.results), cases)
end
end
