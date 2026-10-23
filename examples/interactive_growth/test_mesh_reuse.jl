# Focused prototype checks. Include through Kaimon, then call
# AMAPSimInteractiveMeshReuseTests.run_tests() within the caller's budget.
if !isdefined(@__MODULE__, :AMAPSimInteractiveGrowth)
    include(joinpath(@__DIR__, "engine.jl"))
end

module AMAPSimInteractiveMeshReuseTests
using Test, Random, Serialization
using AMAPSim
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom

const Growth = getfield(parentmodule(@__MODULE__), :AMAPSimInteractiveGrowth)
const GB = PlantGeom.GeometryBasics

function source_state(session)
    status = PSE.model_status(session.model, session.topology.plant)
    buffer = IOBuffer()
    Serialization.serialize(buffer, copy(status.rng))
    return (
        attributes=repr([
            (MTG.node_id(node), sort!([
                (string(name), repr(value))
                for (name, value) in pairs(MTG.node_attributes(node))
            ]; by=first)) for node in MTG.traverse(session.topology.scene, identity)
        ]),
        architecture_rng=take!(buffer),
        step=PSE.current_step(session.simulation),
    )
end

mesh_payload(mesh, owners) = (
    collect(GB.coordinates(mesh)), collect(GB.faces(mesh)), Int.(owners),
)

function run_tests()
    return @testset "Interactive mesh reuse lifecycle" begin
        if !isdefined(PlantGeom, :GeometryMaterializationCache)
            # The opt-in fails clearly, while ordinary sessions need no new API.
            @test_throws ArgumentError Growth.GrowthSession(; reuse_meshes=true)
        else
            for profile in (:rauh, :merisier)
                @testset "$profile" begin
                    session = Growth.GrowthSession(profile; max_horizon=1.0, step=1.0,
                        frame_capacity=1, metric_capacity=2, reuse_meshes=true)
                    cache = session.materialization_cache
                    try
                        empty_frame = Growth.capture!(session)
                        @test isempty(empty_frame.face_to_node)
                        @test PlantGeom.materialization_cache_stats(cache).entries == 0
                        first_frame = Growth.step!(session)
                        @test !isempty(first_frame.face_to_node)
                        @test PlantGeom.materialization_cache_stats(cache).entries > 0
                        before = source_state(session)
                        repeated = Growth.capture!(session)
                        stats = PlantGeom.materialization_cache_stats(cache)
                        @test stats.last.hits > 0
                        @test stats.last.misses == 0
                        @test source_state(session) == before
                        @test mesh_payload(repeated.mesh, repeated.face_to_node) ==
                            mesh_payload(first_frame.mesh, first_frame.face_to_node)
                        @test repeated.mesh !== first_frame.mesh
                        @test repeated.face_to_node !== first_frame.face_to_node
                        @test length(session.frames) == 1
                        @test length(session.metrics) == 2

                        detached = deepcopy(session.topology.scene)
                        AMAPSim.build_geometry!(detached;
                            parameters=session.parameters, rng=Xoshiro(0), internode_sides=8)
                        mesh, owners = PlantGeom.build_merged_mesh_with_map(detached)
                        @test mesh_payload(repeated.mesh, repeated.face_to_node) ==
                            (GB.Point3f.(collect(GB.coordinates(mesh))),
                             GB.GLTriangleFace.(collect(GB.faces(mesh))), Int.(owners))
                        @test source_state(session) == before

                        # Rejected reset preserves both accepted biology and its cache.
                        accepted_stats = PlantGeom.materialization_cache_stats(cache)
                        @test_throws ArgumentError Growth.reset!(session; profile=:unknown)
                        @test PlantGeom.materialization_cache_stats(cache) == accepted_stats
                        @test source_state(session) == before

                        next_profile = profile === :rauh ? :merisier : :rauh
                        Growth.reset!(session; profile=next_profile)
                        cleared = PlantGeom.materialization_cache_stats(cache)
                        @test cleared.entries == 0
                        @test all(iszero, values(cleared.total))
                        @test session.materialization_cache === cache
                        @test isempty(session.frames)
                        @test session.profile === next_profile
                        Growth.step!(session)
                        @test PlantGeom.materialization_cache_stats(cache).entries > 0
                        Growth.close!(session)
                        @test PlantGeom.materialization_cache_stats(cache).entries == 0
                        @test all(iszero, values(PlantGeom.materialization_cache_stats(cache).total))
                        @test isempty(session.frames)
                        @test session.closed
                    finally
                        session.closed || Growth.close!(session)
                    end
                end
            end
        end
    end
end
end
