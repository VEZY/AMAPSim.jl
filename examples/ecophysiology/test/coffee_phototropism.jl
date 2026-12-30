module CoffeeLightTests
using AMAPSim
using LinearAlgebra: norm, dot
using Test
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE

include(joinpath(@__DIR__, "..", "coffee_phototropism.jl"))
const C = CoffeePhototropism

# The midrib endpoints in geometry_table do not capture roll about that axis.
function blade_poses(tree)
    return Dict(MTG.node_id(leaf) => C.PG.get_transformation_matrix(
        leaf[:geometry].transformation; coordinate_scale=1.0)
        for leaf in C.Rubi._coffee_leaves(tree; active_only=true))
end

@testset "Directional light feeds back on growing Rubi axes" begin
    east = C.run_example()
    west = C.run_example(neighbour_x_m=-0.20)
    isolated = C.run_example(neighbour_x_m=nothing)
    control = C.run_example(sensitivity=0., elongation=false)
    turn_only = C.run_example(elongation=false)
    @test first(east.frames).sampled_at == (1., 2.)
    @test last(east.frames).ages == (1.5, 2.5)
    @test getproperty.(C.leader(east), :birth) == [1.125, 1.25, 1.375, 1.5]

    @testset "Neighbour and self-shading" begin
        # Both trees start with the same local bud ID and different exposures.
        young, old = east.plants
        @test MTG.node_id(young.topology.bud) == MTG.node_id(old.topology.bud)
        @test first(C.leader(east)).par[1] < 30
        @test first(C.leader(east, 2)).par[1] > 90
        @test first(C.leader(west)).par[2] < 30
        @test all(x -> x > 90, first(C.leader(isolated)).par)
        @test last(C.leader(east)).tip_cm[1] < -1
        @test last(C.leader(west)).tip_cm[1] > 1
        @test abs(last(C.leader(isolated)).tip_cm[1]) < 0.1
        @test abs(last(C.leader(control)).tip_cm[1]) < 0.1

        # A new scene is really measured after reorientation. The controls
        # have the same topology, growth events, light inputs and seeds.
        @test first(east.frames).measurements == first(control.frames).measurements
        @test maximum(abs.(last(C.leader(east)).par .- last(C.leader(control)).par)) > 1
        for (tree, ref) in zip(east.plants, control.plants)
            @test isequal(event_table(tree), event_table(ref))
        end
        reverse_scene = C.measure((C.coffee(2, 0.20), C.coffee(1, 0.)), (100.,100.,100.,100.))
        reversed = Dict((3-m.plant, m.bud_id) => collect(m.par) for m in reverse_scene)
        @test all(first(east.frames).measurements) do m
            isapprox(collect(m.par), reversed[(m.plant, m.bud_id)]; atol=0.1)
        end
    end

    @testset "A saturated turn stays within the prescribed angle" begin
        node = MTG.Node(MTG.NodeMTG(:/, :Internode, 1, 8), Dict{Symbol,Any}())
        angle = C._turn!(node, [0.6, 0., 0.8], [0., 1., 0.], 0.3, 0.2)
        @test angle ≈ 0.2
        @test angle == node[:WorldAxisAngle] <= 0.2
    end

    @testset "Every rotation belongs to one measured bud and one new internode" begin
        seen = Set{Tuple{Int,Int}}()
        for frame in east.frames
            sensors = Dict((m.plant, m.bud_id) => m for m in frame.measurements)
            @test length(sensors) == length(frame.measurements)
            @test all(frame.growth) do g
                m = sensors[(g.plant, g.bud_id)]
                m.par == g.par && m.axis_id == g.axis_id &&
                    frame.sampled_at[g.plant] < g.birth <= frame.ages[g.plant] &&
                    0 <= g.angle <= 0.2 && norm(g.heading) ≈ 1 &&
                    isapprox(dot(g.tangent, g.heading), cos(g.angle); atol=1e-8)
            end
            for g in frame.growth
                @test !in((g.plant, g.organ_id), seen)
                push!(seen, (g.plant, g.organ_id))
            end
        end
        for (i, tree) in enumerate(east.plants)
            before = geometry_table(tree)
            rotated = filter(r -> !isnothing(MTG.get_node(tree.topology.scene, r.organ_id)[:WorldAxisAngle]), before)
            @test !isempty(rotated)
            @test all(r -> r.organ_symbol === :Internode && (i, r.organ_id) in seen, rotated)
        end
    end

    @testset "Simultaneous turns match two independent placements" begin
        # A translated tree exercises world coordinates and radial offsets.
        # Derive the reference tangents from full geometry tables before
        # turning any shoot, then rebuild from the botanical nodes.
        reference = C.coffee(2, 0.50)
        tree = C.coffee(2, 0.50)
        tips = [merge(t, (par_total=300., light_vector=[0.6, 0., 0.7]))
                for t in C.apices(reference, 1)]
        grow!(plant, sensitivity) = C._grow!(plant, 1, 2. + C.DT, tips,
            sensitivity, 0.2, true, C.EnvironmentResponses.shoot_response)
        straight = grow!(reference, 0.)
        turned = grow!(tree, 0.3)
        @test length(turned) == length(straight) > 1
        @test getproperty.(turned, :organ_id) == getproperty.(straight, :organ_id)
        rows = Dict(r.organ_id => r for r in geometry_table(reference))
        for g in turned
            row = rows[g.organ_id]
            tangent = [row.direction_x, row.direction_y, row.direction_z]
            @test g.tangent == tangent
            node = MTG.get_node(reference.topology.scene, g.organ_id)
            @test g.angle == C._turn!(node, tangent, g.light_vector, 0.3, 0.2) > 0
        end
        C.place!(reference)
        @test isequal(event_table(tree), event_table(reference))
        @test isequal(geometry_table(tree), geometry_table(reference))
        @test isequal(blade_poses(tree), blade_poses(reference))

        # A bad second reading must not leave the first shoot rotated.
        bad = C.coffee(2, 0.50)
        i = only(findall(t -> t.bud_id == turned[2].bud_id, tips))
        tips[i] = merge(tips[i], (bearer_id=-1,))
        @test_throws ErrorException grow!(bad, 0.3)
        first_shoot = MTG.get_node(bad.topology.scene, first(turned).organ_id)
        @test isnothing(first_shoot[:WorldAxisAngle])
    end

    @testset "Final leaf frames match a complete reconstruction" begin
        # Exercise a turn, zero sensitivity and an interval without a measured shoot.
        unmeasured = C.coffee(1, 0.)
        @test isempty(C._grow!(unmeasured, 1, 1. + C.DT, NamedTuple[], 0.3, 0.2,
            true, C.EnvironmentResponses.shoot_response))
        for tree in (east.plants..., control.plants..., unmeasured)
            rows, poses = geometry_table(tree), blade_poses(tree)
            @test !isempty(poses)
            C.place!(tree)
            @test isequal(rows, geometry_table(tree))
            @test isequal(poses, blade_poses(tree))
        end
    end

    @testset "Vigor and extension at emission" begin
        @test first(east.frames).measurements == first(turn_only.frames).measurements
        # Unit tangents are reconstructed from rounded geometry endpoints.
        @test first(C.leader(east)).angle ≈ first(C.leader(turn_only)).angle atol=1e-7
        @test first(C.leader(east)).vigor ≈ 0.9 atol=1e-5
        @test first(C.leader(east)).length_cm ≈ 3.7 atol=1e-4
        @test all(g -> g.length_cm == g.potential_cm == 4., C.leader(turn_only))
        @test last(C.leader(turn_only)).tip_cm[1] ≈ -2.80 atol=0.1
        @test last(C.leader(east)).tip_cm[3] < last(C.leader(turn_only)).tip_cm[3]
        @test maximum(abs.(last(C.leader(east)).par .- last(C.leader(turn_only)).par)) > 1
        @test sum(g.length_cm for g in C.leader(isolated)) ≈ 16 atol=1e-4

        # A later emission refreshes dimensions of older internodes on the
        # same axis. Rubi's length potential is constant over this interval.
        for (i, tree) in enumerate(east.plants)
            rows = Dict(r.organ_id => r for r in geometry_table(tree))
            increments = [g for f in east.frames for g in f.growth if g.plant == i]
            @test all(increments) do g
                n = MTG.get_node(tree.topology.scene, g.organ_id)
                r = rows[g.organ_id]
                expected = g.potential_cm * g.factor
                g.vigor == n[:LightVigor] && g.factor == n[:ElongationFactor] &&
                    0 < g.factor <= 1 && g.length_cm ≈ expected && n[:Length] ≈ expected &&
                    PSE.model_status(tree.model, n).Length ≈ expected &&
                    r.model_length ≈ expected && r.geometric_length ≈ expected
            end
            @test isequal(event_table(tree), event_table(turn_only.plants[i]))
        end

        # Dimming every sector equally limits extension without introducing
        # a lateral light gradient on an isolated upright shoot.
        dim = C.run_example(steps=2, neighbour_x_m=nothing, par=(25.,25.,25.,25.))
        shoot = only(C.leader(dim))
        @test shoot.vigor ≈ 0.5 atol=1e-5
        @test shoot.length_cm ≈ 2.5 atol=1e-4
        @test abs(shoot.tip_cm[1]) < 0.01
    end

    @testset "Darkness, bounds and input validation" begin
        dark = C.run_example(steps=2, par=(0.,0.,0.,0.))
        @test all(iszero(g.angle) for frame in dark.frames for g in frame.growth)
        @test only(C.leader(dark)).vigor == 0
        @test only(C.leader(dark)).length_cm == 1
        @test_throws ArgumentError C.run_example(steps=0)
        @test_throws ArgumentError C.run_example(neighbour_x_m=0.)
        @test_throws ArgumentError C.measure(east.plants, (0.,0.,-1.,0.))
        @test_throws ArgumentError C.measure(east.plants, (1.,2.,3.))
    end
end
end
