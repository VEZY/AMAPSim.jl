# Focused experimental reconstruction checks. Include through Kaimon, then call
# AMAPSimInteractiveFrameReuseTests.run_tests() within the caller's budget.
if !isdefined(@__MODULE__, :AMAPSimInteractiveGrowth)
    include(joinpath(@__DIR__, "engine.jl"))
end

module AMAPSimInteractiveFrameReuseTests
using Test, Random, Serialization
using AMAPSim
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom

const Growth = getfield(parentmodule(@__MODULE__), :AMAPSimInteractiveGrowth)
const GB = PlantGeom.GeometryBasics

function rng_bytes(rng)
    buffer = IOBuffer()
    Serialization.serialize(buffer, copy(rng))
    return take!(buffer)
end

function attributes_record(scene; geometry=false)
    return repr([
        (MTG.node_id(node), MTG.parent(node) === nothing ? nothing :
            MTG.node_id(MTG.parent(node)), MTG.link(node), MTG.symbol(node),
            sort!([
                (string(name), repr(value))
                for (name, value) in pairs(MTG.node_attributes(node))
                if geometry || (Symbol(name) !== :geometry &&
                    !startswith(string(name), "_scene_"))
            ]; by=first))
        for node in sort!(MTG.traverse(scene, identity); by=MTG.node_id)
    ])
end

function source_state(session)
    status = PSE.model_status(session.model, session.topology.plant)
    return (
        attributes=attributes_record(session.topology.scene; geometry=true),
        status=repr(sort!([
            (string(name), repr(getproperty(status, name)))
            for name in propertynames(status) if name !== :rng
        ]; by=first)),
        architecture_rng=rng_bytes(status.rng),
        step=PSE.current_step(session.simulation),
    )
end

function capture(source, parameters; cache=nothing, organ_prototypes=nothing)
    detached = deepcopy(source)
    rng = Xoshiro(0)
    initial_rng = rng_bytes(rng)
    AMAPSim.build_geometry!(detached; parameters, rng, organ_prototypes,
        reconstruction_cache=cache)
    mesh, owners = PlantGeom.build_merged_mesh_with_map(detached)
    return (
        attributes=attributes_record(detached),
        table=AMAPSim.geometry_table(detached;
            include_inactive=true, require_geometry=false),
        mesh=(collect(GB.coordinates(mesh)), collect(GB.faces(mesh)), Int.(owners)),
        initial_geometry_rng=initial_rng,
        final_geometry_rng=rng_bytes(rng),
    )
end

function require_equal(actual, expected)
    equal = isequal(actual, expected)
    @test equal
    equal || error("first frame-reconstruction divergence")
end

function run_tests()
    return @testset "AMAPSim partial frame reconstruction integration" begin
        for profile in (:rauh, :merisier)
            @testset "$profile" begin
                session = Growth.GrowthSession(profile;
                    max_horizon=1.0, step=1.0, frame_capacity=1, metric_capacity=1)
                try
                    before = source_state(session)
                    @test_throws ArgumentError AMAPSim.build_geometry!(
                        session.topology.scene; reconstruction_cache=:unsupported)
                    require_equal(source_state(session), before)

                    # The ordinary path remains usable with registered PlantGeom.
                    AMAPSim.build_geometry!(deepcopy(session.topology.scene);
                        parameters=session.parameters, rng=Xoshiro(0))
                    require_equal(source_state(session), before)
                    isdefined(PlantGeom, :ReconstructionFrameCache) || continue

                    # Advance biology once, then operate only on detached copies.
                    Base.invokelatest(advance_to!, session.simulation, 1.0)
                    session.live_horizon = 1.0
                    before = source_state(session)
                    cache = PlantGeom.ReconstructionFrameCache()
                    stats = PlantGeom.reconstruction_frame_cache_stats(cache)
                    @test stats.entries == 0
                    @test all(iszero, values(stats.total))
                    reference = capture(session.topology.scene, session.parameters)
                    first = capture(session.topology.scene, session.parameters; cache)
                    require_equal(first, reference)
                    require_equal(source_state(session), before)
                    repeated = capture(session.topology.scene, session.parameters; cache)
                    require_equal(repeated, reference)
                    stats = PlantGeom.reconstruction_frame_cache_stats(cache)
                    @test stats.last.prefix_hits > 0
                    @test stats.last.postfix_hits > 0
                    require_equal(source_state(session), before)

                    # Arbitrary prototype callbacks must still run on frame hits.
                    original = AMAPSim._internode_extrusion_prototype(8, false)
                    calls = Ref(0)
                    prototype = PlantGeom.ExtrusionPrototype(
                        (parameters, node) -> begin
                            calls[] += 1
                            original.build_local(parameters, node)
                        end;
                        defaults=original.defaults, attr_aliases=original.attr_aliases,
                    )
                    prototypes = Dict(:Internode => prototype)
                    callback_reference = capture(session.topology.scene,
                        session.parameters; organ_prototypes=prototypes)
                    count = calls[]
                    @test count > 0
                    callback_first = capture(session.topology.scene,
                        session.parameters; cache, organ_prototypes=prototypes)
                    require_equal(callback_first, callback_reference)
                    @test calls[] == 2count
                    callback_repeated = capture(session.topology.scene,
                        session.parameters; cache, organ_prototypes=prototypes)
                    require_equal(callback_repeated, callback_reference)
                    @test calls[] == 3count
                    @test PlantGeom.reconstruction_frame_cache_stats(cache).last.prefix_hits > 0
                    require_equal(source_state(session), before)

                    empty!(cache)
                    @test PlantGeom.reconstruction_frame_cache_stats(cache).entries == 0
                    @test all(iszero, values(PlantGeom.reconstruction_frame_cache_stats(cache).total))
                    require_equal(capture(session.topology.scene, session.parameters; cache),
                        reference)
                    require_equal(source_state(session), before)
                finally
                    Growth.close!(session)
                end
            end
        end
    end
end
end
