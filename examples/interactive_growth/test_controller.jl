# Standalone focused checks. Run this script in the example's Kaimon session;
# it intentionally does not participate in full-package TestItem discovery.
using Test

if !isdefined(@__MODULE__, :AMAPSimInteractiveGrowth)
    include(joinpath(@__DIR__, "engine.jl"))
end

module AMAPSimInteractiveGrowthControllerTests
using Test
using AMAPSim
using Random
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom

const Growth = getfield(parentmodule(@__MODULE__), :AMAPSimInteractiveGrowth)

# Reuse the retained, independent measurement diagnostics instead of adding
# test-only scientific projections to the interactive controller.
include(joinpath(@__DIR__, "..", "..", "benchmark", "perf2_compilation.jl"))
const Perf = AMAPSimPerf2
const Canonical = Perf.AMAPSimPerf1
const GB = PlantGeom.GeometryBasics

plant_status(topology, model) = PSE.model_status(model, topology.plant)

"""Freeze every source attribute, including cache/version attributes."""
function source_attributes(session)
    return repr([
        (
            node_id=MTG.node_id(node),
            attributes=sort!(
                [(string(name), repr(value))
                 for (name, value) in pairs(MTG.node_attributes(node))];
                by=first,
            ),
        )
        for node in MTG.traverse(session.topology.scene, identity)
    ])
end

"""Scientific state at one horizon, independent of outer PSE step count.

Direct generation writes the requested integer Stage metadata, whereas public
incremental advancement does not. Scene caches/version counters are runtime
bookkeeping. All other source attributes, every bud field and every scheduler
counter below remain part of this comparison. RNG equality uses the complete
same-version serialized copied Xoshiro, rather than a preview of future draws.
"""
function architecture_record(topology, model)
    nodes = MTG.traverse(topology.scene, identity)
    ids = Dict(UInt64(MTG.node_id(node)) => index
               for (index, node) in enumerate(nodes))
    status = plant_status(topology, model)
    attributes = map(nodes) do node
        selected = sort!(
            [(Symbol(name), value) for (name, value) in
             pairs(MTG.node_attributes(node))
             if Symbol(name) !== :Stage && !startswith(string(name), "_scene_")];
            by=entry -> string(first(entry)),
        )
        return (
            node_id=MTG.node_id(node),
            values=[
                (name=string(name), value=Canonical.canonical(
                    value, ids,
                    endswith(string(name), "ID") ? "node_id" : string(name),
                ))
                for (name, value) in selected
            ],
        )
    end
    queue = status.event_queue
    pending = sort!(collect(values(queue.events)); by=AMAPSim.event_priority)
    bud_states = [
        (bud_id=bud_id, state=status.bud_states[bud_id])
        for bud_id in sort!(collect(keys(status.bud_states)))
    ]
    branch_states = [
        (node_id=id, states=status.branching_site_states[id])
        for id in sort!(collect(keys(status.branching_site_states)))
    ]
    processes = [
        (bud_id=id, process_id=queue.process_ids[id])
        for id in sort!(collect(keys(queue.process_ids)))
    ]
    payload = (
        topology=AMAPSim.topology_signature(topology.scene),
        attributes=attributes,
        events=AMAPSim.event_table(model),
        development_sites=status.development_sites,
        branching_sites=branch_states,
        bud_states=bud_states,
        pending_events=pending,
        scheduler=(
            next_event_counter=queue.next_event_id,
            next_sequence=queue.next_sequence,
            next_process_counter=queue.next_process_id,
            legacy_order=queue.legacy_order,
            processes=processes,
        ),
        development_time=status.development_time,
        processed_events=status.processed_events,
        last_event_counter=status.last_event_id,
    )
    return (
        scientific=repr(Canonical.canonical(payload, ids)),
        rng=Perf.rng_record(status.rng),
    )
end

architecture_record(session) = architecture_record(session.topology, session.model)
architecture_record(result::AMAPSim.GeneratedPlant) =
    architecture_record(result.topology, result.model)

@testset "Interactive growth controller" begin
    @testset "Invalid configuration is rejected" begin
        @test_throws ArgumentError Growth.GrowthSession(:unknown)
        for invalid in (-1.0, Inf, NaN)
            @test_throws Exception Growth.GrowthSession(:rauh; max_horizon=invalid)
        end
        for invalid in (0.0, -0.25, Inf, NaN)
            @test_throws Exception Growth.GrowthSession(:rauh; step=invalid)
        end
        for keyword in (:frame_capacity, :metric_capacity)
            for invalid in (0, -1)
                options = NamedTuple{(keyword,)}((invalid,))
                @test_throws Exception Growth.GrowthSession(:rauh; options...)
            end
        end
    end

    for profile in (:rauh, :merisier)
        @testset "$profile: bounded incremental state and detached observations" begin
            session = Growth.GrowthSession(
                profile; seed=1, max_horizon=2.0, step=0.5,
                frame_capacity=2, metric_capacity=3,
            )
            try
                @test session.live_horizon == 0.0
                @test session.targets == [0.5, 1.0, 1.5, 2.0]
                @test session.next_index == 1
                initial_state = architecture_record(session)
                initial_attributes = source_attributes(session)
                initial_step = PSE.current_step(session.simulation)

                empty_frame = Growth.capture!(session)
                @test empty_frame.profile == profile
                @test empty_frame.horizon == 0.0
                @test empty_frame.generation == session.generation
                @test isempty(empty_frame.face_to_node)
                @test architecture_record(session) == initial_state
                @test source_attributes(session) == initial_attributes
                @test PSE.current_step(session.simulation) == initial_step

                for target in session.targets
                    Growth.step!(session)
                    @test session.live_horizon == target
                    @test length(session.frames) <= 2
                    @test length(session.metrics) <= 3
                    @test last(session.frames).horizon == target
                    @test last(session.frames).generation == session.generation
                end
                @test session.next_index == length(session.targets) + 1
                @test [frame.horizon for frame in session.frames] == [1.5, 2.0]
                @test all(frame -> frame.profile == profile, session.frames)

                # Public direct generation provides the independent route to
                # the same final horizon; no controller state is copied into it.
                direct = AMAPSim.generate_plant(session.parameters; stage=2, seed=1)
                @test AMAPSim.topology_signature(session.topology.scene) ==
                      AMAPSim.topology_signature(direct.topology.scene)
                @test isequal(AMAPSim.event_table(session.model), AMAPSim.event_table(direct))
                @test architecture_record(session) == architecture_record(direct)

                # Observing and selecting a cached frame must not run a model,
                # advance RNG, add source attributes or change scene versions.
                before = architecture_record(session)
                before_attributes = source_attributes(session)
                before_step = PSE.current_step(session.simulation)
                previous_frame = last(session.frames)
                previous_owners = copy(previous_frame.face_to_node)
                repeated = Growth.capture!(session)
                @test repeated.horizon == session.live_horizon
                @test repeated.node_count == length(MTG.traverse(session.topology.scene, identity))
                @test repeated.face_to_node == previous_owners
                @test repeated.face_to_node !== previous_frame.face_to_node
                @test repeated.mesh !== previous_frame.mesh
                @test isequal(
                    (collect(GB.coordinates(repeated.mesh)), collect(GB.faces(repeated.mesh))),
                    (collect(GB.coordinates(previous_frame.mesh)), collect(GB.faces(previous_frame.mesh))),
                )
                @test length(session.frames) <= 2
                @test length(session.metrics) <= 3
                @test Growth.select_frame(session, 1) === first(session.frames)
                @test Growth.select_frame(session, length(session.frames)) === last(session.frames)
                @test architecture_record(session) == before
                @test source_attributes(session) == before_attributes
                @test PSE.current_step(session.simulation) == before_step

                @test !isempty(repeated.face_to_node)
                @test length(repeated.face_to_node) ==
                      length(PlantGeom.GeometryBasics.faces(repeated.mesh))
                @test all(point -> all(isfinite, point),
                          PlantGeom.GeometryBasics.coordinates(repeated.mesh))

                # Reconstruct the independently generated final architecture
                # directly. Normalize only its display buffer element types;
                # do not invoke the controller's buffer construction helper.
                direct_scene = deepcopy(direct.topology.scene)
                AMAPSim.build_geometry!(
                    direct_scene; parameters=direct.parameters,
                    rng=Xoshiro(0), internode_sides=8,
                )
                direct_mesh, direct_owners = PlantGeom.build_merged_mesh_with_map(direct_scene)
                @test isequal(
                    (GB.Point3f.(collect(GB.coordinates(direct_mesh))),
                     GB.GLTriangleFace.(collect(GB.faces(direct_mesh))), Int.(direct_owners)),
                    (collect(GB.coordinates(repeated.mesh)),
                     collect(GB.faces(repeated.mesh)), repeated.face_to_node),
                )
                repeated.face_to_node[1] = zero(eltype(repeated.face_to_node))
                @test previous_frame.face_to_node == previous_owners
                @test architecture_record(session) == before
                @test source_attributes(session) == before_attributes
            finally
                Growth.close!(session)
            end
        end
    end

    @testset "Inexact decimal endpoint is included" begin
        session = Growth.GrowthSession(:rauh; max_horizon=0.9, step=0.3)
        try
            @test last(session.targets) == 0.9
            @test length(session.targets) == 3
            @test issorted(session.targets)
        finally
            Growth.close!(session)
        end
    end

    @testset "Cancellation, reset and closure preserve accepted boundaries" begin
        session = Growth.GrowthSession(
            :merisier; seed=7, max_horizon=1.0, step=0.5,
            frame_capacity=2, metric_capacity=3,
        )
        try
            initial = architecture_record(session)
            original_generation = session.generation
            Growth.step!(session)
            accepted = architecture_record(session)
            accepted_horizon = session.live_horizon
            accepted_index = session.next_index
            accepted_steps = PSE.current_step(session.simulation)
            session.playing = true
            Growth.cancel!(session)
            @test !session.playing
            @test session.live_horizon == accepted_horizon
            @test session.next_index == accepted_index
            @test PSE.current_step(session.simulation) == accepted_steps
            @test architecture_record(session) == accepted

            # Cancel stops playback; an explicitly requested manual step still
            # advances once. Reset invalidates the prior frame generation.
            Growth.step!(session)
            @test session.live_horizon == 1.0
            previous_topology = session.topology
            previous_simulation = session.simulation
            Growth.reset!(session)
            @test session.profile == :merisier
            @test session.seed == UInt64(7)
            @test session.generation > original_generation
            @test session.topology !== previous_topology
            @test session.simulation !== previous_simulation
            @test session.live_horizon == 0.0
            @test session.next_index == 1
            @test !session.playing
            @test isempty(session.frames)
            @test architecture_record(session) == initial
            @test all(frame -> frame.generation == session.generation, session.frames)

            Growth.close!(session)
            @test session.closed
            @test !session.playing
            closed_state = architecture_record(session)
            @test_throws Exception Growth.step!(session)
            @test_throws Exception Growth.capture!(session)
            @test architecture_record(session) == closed_state
        finally
            session.closed || Growth.close!(session)
        end
    end
end
end
