module CoffeeLightModelTests

using Test
using LinearAlgebra: norm
import ArchimedLight as AL
import MultiScaleTreeGraph as MTG
import PlantGeom as PG
import PlantSimEngine as PSE

include(joinpath(@__DIR__, "..", "coffee_light_model.jl"))
const M = CoffeeLightModel
const C = M.CoffeePhototropism

@testset "Coupled light rejects unused or conflicting inputs" begin
    @test_throws ArgumentError M.run_example(; par=(0., 0., 0., 0.))
    @test_throws ArgumentError M.run_example(; pixel_size=0.005)
    @test_throws ArgumentError M.run_example(; light_model=nothing)
end

@testset "Leaf absorption and bud exposure in one optical scene" begin
    plants = (C.coffee(1, 0.), C.coffee(2, 0.20))
    tips = [t for (i, tree) in enumerate(plants) for t in C.apices(tree, i)]
    scene = C.light_scene(plants, tips)
    options = M.default_options()
    row = merge(M.DEFAULT_FORCING, (sun_azimuth_deg=90., direct_fraction=1.))
    sim = M.light_simulation(scene, options)
    runtime = M.solve(sim, row)
    @test AL.cache_summary(sim).resolved_backend isa AL.RasterCPUBackend
    result = M.readings(runtime, scene, tips)

    # Independent reference without the distributed writer or vector output.
    # A single eastern beam gives an analytical direction for every lit bud.
    sky = AL.SkyState(90., 45., 400., 0., 1., 0.)
    reference = AL.run_light(M.light_simulation(scene, options), sky;
        step_duration_seconds=3600.)
    beam = [sqrt(0.5), 0., sqrt(0.5)]
    leaves = Dict((l.plant, l.organ_id) => l.aPPFD for l in result.leaves)
    expected = Set((i, MTG.node_id(n)) for (i, tree) in enumerate(plants)
        for n in MTG.traverse(tree.topology.plant, identity)
        if MTG.symbol(n) === :Leaf && PG.has_geometry(n))
    @test Set(keys(leaves)) == expected
    @test length(leaves) == length(result.leaves)
    @test any(>(0), values(leaves))
    @test length(result.measurements) == length(tips)
    @test all(MTG.children(scene.mtg)) do root
        node = only(MTG.children(root))
        id = MTG.node_id(node)
        status = PSE.model_status(runtime, node)
        if MTG.symbol(node) === :Leaf
            k = (root[:coffee_plant], root[:coffee_organ])
            absorbed = get(reference.budget.absorbed_flux.total.par, id, 0.)
            !hasproperty(status, :light_vector) && !hasproperty(status, :Ri_PAR_0_f) &&
                isapprox(leaves[k], 4.57 * absorbed)
        elseif MTG.symbol(node) === :Bud
            i = root[:id]
            m = result.measurements[i]
            incident = get(reference.budget.incident_flux.initial.par, id, 0.)
            !hasproperty(status, :aPPFD) &&
                (m.plant, m.bud_id) == (tips[i].plant, tips[i].bud_id) &&
                isapprox(m.par_total, incident) &&
                (iszero(incident) ? iszero(m.light_vector) : isapprox(m.light_vector, beam))
        else
            isnothing(status) || !any(k -> hasproperty(status, k),
                (:aPPFD, :Ri_PAR_0_f, :light_vector))
        end
    end
    # The leader IDs coincide across the two trees, their exposure does not.
    id = MTG.node_id(first(plants).topology.bud)
    @test id == MTG.node_id(last(plants).topology.bud)
    leaders = Dict(m.plant => m for m in result.measurements if m.bud_id == id)
    @test 0 <= leaders[1].par_total < leaders[2].par_total
    @test leaders[2].light_vector ≈ beam
end

@testset "Light sampled before growth tracks newly extended shoots" begin
    dark = merge(M.DEFAULT_FORCING, (Ri_PAR_f=0.,))
    sampled = Int[]
    function forcing(step)
        push!(sampled, step)
        return step <= 2 ? M.DEFAULT_FORCING : dark
    end
    observed = NamedTuple[]
    run = M.run_example(; steps=4, forcing, on_frame=(_, f) -> push!(observed, f))
    @test sampled == 1:4
    @test observed == run.frames
    lit, night = C.leader(run)
    @test lit.heading[1] < 0
    @test lit.length_cm > night.length_cm
    @test night.angle == night.vigor == 0
    @test run.frames[3].sampled_at == run.frames[2].ages
    @test run.frames[3].forcing == dark
    tip(frame) = only(m for m in frame.measurements
        if m.plant == lit.plant && m.bud_id == lit.bud_id)
    @test tip(run.frames[3]).bearer_id == lit.organ_id
    @test tip(run.frames[3]).tip_cm == lit.tip_cm
    @test 0 < norm(tip(run.frames[2]).light_vector) < 1
    @test any(l -> l.aPPFD > 0, first(run.frames).leaves)
    @test all(l -> iszero(l.aPPFD), last(run.frames).leaves)
    @test all(m -> iszero(m.light_vector) && iszero(m.par_total), last(run.frames).measurements)
end

end # module
