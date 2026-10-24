@testitem "Removed Leaf products preserve their developmental Phytomers" setup=[
    BotanicalArchitectureFixtures,
] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using Random

    parameters = BotanicalArchitectureFixtures.parameters(
        lateral_nature=0.0,
        axillary_count=1.0,
        axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=1.0,
        maximum_test_count=3.0,
        preformed_count=3.0,
        maximum_growth_units=1.0,
    )
    parameters = BotanicalArchitectureFixtures.with_organ_symbol(parameters, :Leaf)
    topology = build_initial_topology(parameters)
    control_topology = build_initial_topology(parameters)
    model = build_model(topology; development_increment=0.5, parameters, seed=61)
    control = build_model(control_topology; development_increment=0.5, parameters, seed=61)
    for _ in 1:6
        run!(model; outputs=:none)
        run!(control; outputs=:none)
        leaves = model_objects(model; scale=:Leaf)
        any(leaves) do candidate
            candidate_axis = AMAPSim._ancestor_with_symbol(source_node(model, candidate), :Axis)
            count(leaves) do other
                AMAPSim._ancestor_with_symbol(source_node(model, other), :Axis) === candidate_axis
            end >= 2
        end && break
    end
    leaves = model_objects(model; scale=:Leaf)
    leaf_object = first(filter(leaves) do candidate
        candidate_axis = AMAPSim._ancestor_with_symbol(source_node(model, candidate), :Axis)
        count(leaves) do other
            AMAPSim._ancestor_with_symbol(source_node(model, other), :Axis) === candidate_axis
        end >= 2
    end)
    leaf = source_node(model, leaf_object)
    @test isempty(children(leaf))
    phytomer = parent(leaf)
    axis = AMAPSim._ancestor_with_symbol(leaf, :Axis)
    s = model_status(model, topology.plant)
    rng_before = rand(copy(s.rng), UInt64, 4)
    sites_before = copy(s.development_sites)
    trace_before = copy(s.event_trace)
    ids_before = Set(object_ids(model))
    bud_ids_before = Set(object_ids(model; scale=:Bud))
    counts_before = (axis[:PhytomerCount], axis[:DevelopmentSiteCount])
    build_geometry!(topology; parameters, rng=Xoshiro(31))
    checkpoint = Dict(row.organ_id => row for row in geometry_table(topology))
    @test any(row -> row.axis_id == node_id(axis) && row.organ_id != node_id(leaf),
        values(checkpoint))
    phytomer[:AbscisedLeafGeometry] = AMAPSim._leaf_abscission_geometry(leaf)
    @test all(value -> value isa Union{Real,Symbol,AbstractString},
        values(phytomer[:AbscisedLeafGeometry]))

    # A marker cannot hide an extant product or authorize another organ kind.
    phytomer[:AbscisedOrganSymbol] = :Leaf
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        topology.scene; context="leaf abscission test")
    @test_throws ArgumentError AMAPSim._update_axis_dimensions!(
        axis, axis[:DevelopmentSiteCount], parameters; organ_symbol=:Leaf)
    phytomer[:AbscisedOrganSymbol] = nothing

    # The public runtime lifecycle and source MTG operations are both required.
    remove_object!(model, leaf_object.id; recursive=false)
    MultiScaleTreeGraph.prune!(leaf)
    @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
        topology.scene; context="leaf abscission test")
    @test_throws Exception AMAPSim._update_axis_dimensions!(
        axis, axis[:DevelopmentSiteCount], parameters; organ_symbol=:Leaf)
    for invalid_marker in (:Internode, :Flower, "Leaf", true)
        phytomer[:AbscisedOrganSymbol] = invalid_marker
        @test_throws ArgumentError AMAPSim._validate_canonical_mtg(
            topology.scene; context="leaf abscission test")
    end
    phytomer[:AbscisedOrganSymbol] = :Leaf
    @test AMAPSim._validate_canonical_mtg(
        topology.scene; context="leaf abscission test") === topology.scene
    @test AMAPSim._validate_canonical_phytomer_product(phytomer, "test Phytomer") === nothing
    @test AMAPSim._has_abscised_leaf_product(phytomer)
    @test_throws ArgumentError AMAPSim._update_axis_dimensions!(
        axis, axis[:DevelopmentSiteCount], parameters; organ_symbol=:Internode)
    @test AMAPSim._update_axis_dimensions!(
        axis, axis[:DevelopmentSiteCount], parameters; organ_symbol=:Leaf) === nothing
    @test Set(object_ids(model)) == setdiff(ids_before, Set([leaf_object.id]))
    @test Set(object_ids(model; scale=:Bud)) == bud_ids_before
    @test parent(phytomer) !== nothing
    @test (axis[:PhytomerCount], axis[:DevelopmentSiteCount]) == counts_before
    @test rand(copy(s.rng), UInt64, 4) == rng_before
    @test s.development_sites == sites_before
    @test s.event_trace == trace_before
    @test all(node -> node !== leaf, traverse(topology.scene, identity))

    @test build_geometry!(topology; parameters, rng=Xoshiro(31)) === topology
    surviving_geometry = Dict(row.organ_id => row for row in geometry_table(topology))
    @test Set(keys(surviving_geometry)) == setdiff(Set(keys(checkpoint)), Set([node_id(leaf)]))
    for (id, row) in surviving_geometry
        @test row == checkpoint[id]
    end
    @test !PlantGeom.has_geometry(phytomer)

    # Future development must remain valid on the same Leaf-bearing axis.
    # Abscission neither repeats its creation nor alters any architectural draw.
    for _ in 1:4
        run!(model; outputs=:none)
        run!(control; outputs=:none)
        @test AMAPSim._validate_canonical_mtg(
            topology.scene; context="leaf abscission test") === topology.scene
        @test leaf_object.id ∉ object_ids(model)
        @test rand(copy(s.rng), UInt64, 4) ==
            rand(copy(model_status(control, control_topology.plant).rng), UInt64, 4)
    end
    @test s.event_trace == model_status(control, control_topology.plant).event_trace
    @test s.development_sites == model_status(control, control_topology.plant).development_sites
    @test Set(node_id(node) for node in traverse(topology.scene, identity)) ==
        setdiff(Set(node_id(node) for node in traverse(control_topology.scene, identity)),
            Set([node_id(leaf)]))
    @test build_geometry!(topology; parameters, rng=Xoshiro(31)) === topology
    @test all(row -> row.organ_id != node_id(leaf), geometry_table(topology))
end
