@testmodule DimensionUpdatePerformanceFixtures begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using Random: default_rng
    using Serialization: serialize

    # Frozen pre-optimization kernels from d122f36. Keep these independent of
    # the optimized first-product and bearer-axis selection helpers.
    function historical_update_axis_dimensions!(
        parent_axis,
        actual_test_count::Integer,
        parameters;
        theoretical_test_count=actual_test_count,
        organ_symbol::Symbol=:Internode,
    )
        actual_test_count = AMAPSim._validate_development_count(
            actual_test_count,
            "actual axis test count for geometry",
        )
        theoretical_test_count = AMAPSim._validate_development_count(
            theoretical_test_count,
            "theoretical axis test count for geometry",
        )
        theoretical_test_count >= actual_test_count || throw(DomainError(
            theoretical_test_count,
            "theoretical geometry test count cannot be smaller than the realized count",
        ))
        # These helpers already return Float64 ages and Int ranks. Keep that
        # contract visible across heterogeneous MTG attributes and dynamic calls.
        initial_reference_age = AMAPSim._axis_initial_reference_age(parent_axis)::Float64
        scope_totals = Dict{Tuple{Int,Symbol,Bool},Int}()
        phytomers = AMAPSim._axis_owned_nodes(parent_axis, AMAPSIM_MTG_SYMBOLS.phytomer)
        filter!(phytomers) do node
            axis_phytomer_index = get(
                MultiScaleTreeGraph.node_attributes(node),
                :AxisPhytomerIndex,
                nothing,
            )
            return axis_phytomer_index isa Integer
        end
        sort!(phytomers; by=node -> node[:AxisPhytomerIndex])
        for phytomer in phytomers
            if AMAPSim._has_abscised_leaf_product(phytomer)
                organ_symbol === AMAPSIM_MTG_SYMBOLS.leaf || throw(ArgumentError(
                    "an abscised Leaf Phytomer cannot stand in for a $organ_symbol product",
                ))
                continue
            end
            organ = only(
                child for child in MultiScaleTreeGraph.children(phytomer)
                if symbol(child) == organ_symbol &&
                   scale(child) == AMAPSIM_MTG_SCALES.organ
            )
            reference_age = AMAPSim._geometry_reference_age(
                phytomer,
                initial_reference_age,
            )::Float64
            topology_position = AMAPSim._geometry_position_for_phytomer(
                phytomer,
                parent_axis,
                parameters,
                reference_age,
                scope_totals,
            )::Int
            index_from_end = Base.Checked.checked_sub(
                theoretical_test_count,
                AMAPSim._validate_development_count(
                    phytomer[:LegacyAxisTestIndex],
                    "axis test index for organ geometry",
                ),
            )::Int
            dimensions = internode_dimensions(
                parameters,
                initial_reference_age,
                reference_age,
                topology_position,
                index_from_end,
            )
            PlantGeom.set_growth_attributes!(
                organ,
                (
                    Length=dimensions.length,
                    Width=dimensions.diameter,
                    Thickness=dimensions.diameter,
                    GeometryPosition=topology_position,
                    IndexFromTheoreticalEnd=index_from_end,
                );
                bump_scene=false,
            )
            organ_attributes = MultiScaleTreeGraph.node_attributes(organ)
            stored_primary_diameter = get(
                organ_attributes,
                :PrimaryGrowthDiameter,
                nothing,
            )
            if stored_primary_diameter !== nothing &&
               !ismissing(stored_primary_diameter)
                organ_attributes[:PrimaryGrowthDiameter] = dimensions.diameter
            end
            sympodial_boundary = get(
                organ_attributes,
                :SympodialBoundary,
                nothing,
            )
            if sympodial_boundary isa AbstractString
                transition = get(
                    organ_attributes,
                    :SympodialTransition,
                    false,
                ) === true
                angle = transition ?
                        sympodial_angle(parameters, reference_age, index_from_end) :
                        0.0
                PlantGeom.set_growth_attributes!(
                    organ,
                    (SympodialAngle=angle,);
                    bump_scene=false,
                )
            end
        end
        updated_child_count = historical_update_lateral_insertion_angles!(parent_axis, parameters)
        (!isempty(phytomers) || updated_child_count > 0) &&
            PlantGeom.bump_scene_version!(parent_axis)
        return nothing
    end

    function historical_update_lateral_insertion_angles!(bearer_axis, parameters)
        growth_units = AMAPSim._axis_owned_nodes(bearer_axis, AMAPSIM_MTG_SYMBOLS.growth_unit)
        filter!(growth_units) do node
            physiological_age = get(
                MultiScaleTreeGraph.node_attributes(node),
                :PhysiologicalAge,
                nothing,
            )
            return physiological_age isa Real
        end
        total_growth_units = length(growth_units)
        child_axes = traverse(
            bearer_axis,
            identity;
            type=typeof(bearer_axis),
            filter_fun=node -> begin
                symbol(node) == AMAPSIM_MTG_SYMBOLS.axis || return false
                node === bearer_axis && return false
                attributes = MultiScaleTreeGraph.node_attributes(node)
                return get(attributes, :BearerAxisID, nothing) ==
                       node_id(bearer_axis)
            end,
        )
        sort!(child_axes; by=node_id)
        for child_axis in child_axes
            bearer_phytomer = parent(child_axis)
            bearer_growth_unit = AMAPSim._normalization_scope(
                bearer_phytomer,
                AMAPSIM_MTG_SYMBOLS.growth_unit,
            )
            scope_count, growth_unit_index = if symbol(bearer_growth_unit) ==
                                               AMAPSIM_MTG_SYMBOLS.growth_unit
                (
                    total_growth_units,
                    AMAPSim._validate_development_count(
                        bearer_growth_unit[:GrowthUnitIndex],
                        "bearer growth-unit index for insertion angle",
                    ),
                )
            else
                (1, 1)
            end
            growth_unit_index > 0 || throw(DomainError(
                growth_unit_index,
                "bearer growth-unit index must be one-based",
            ))
            position_from_tip = (scope_count - (growth_unit_index - 1) - 2)::Int
            get(
                MultiScaleTreeGraph.node_attributes(child_axis),
                :BranchingType,
                nothing,
            ) == "immediate" && (position_from_tip += 1)
            angle = branch_insertion_angle(
                parameters,
                AMAPSim._axis_initial_reference_age(child_axis)::Float64,
                position_from_tip,
            )
            PlantGeom.set_growth_attributes!(
                child_axis,
                (YInsertionAngle=angle, InsertionPositionFromTip=position_from_tip);
                bump_scene=false,
            )
            child_axis_attributes = MultiScaleTreeGraph.node_attributes(child_axis)
            lateral_index_value = get(
                child_axis_attributes,
                :LateralProductionIndex,
                nothing,
            )
            product_symbol = if lateral_index_value === nothing ||
                                ismissing(lateral_index_value)
                AMAPSIM_MTG_SYMBOLS.internode
            else
                lateral_index = AMAPSim._validate_development_count(
                    lateral_index_value,
                    "lateral-production index for insertion angle",
                )
                1 <= lateral_index <= length(parameters.lateral_productions) ||
                    throw(BoundsError(parameters.lateral_productions, lateral_index))
                parameters.lateral_productions[lateral_index].organ_symbol
            end
            child_products = AMAPSim._axis_owned_nodes(child_axis, product_symbol)
            filter!(child_products) do node
                axis_product_index = get(
                    MultiScaleTreeGraph.node_attributes(parent(node)),
                    :AxisInternodeIndex,
                    nothing,
                )
                return axis_product_index isa Integer
            end
            if !isempty(child_products)
                first_product = argmin(
                    node -> parent(node)[:AxisInternodeIndex],
                    child_products,
                )
                PlantGeom.set_growth_attributes!(
                    first_product,
                    (
                        YInsertionAngle=angle,
                        InsertionPositionFromTip=position_from_tip,
                    );
                    bump_scene=false,
                )
            end
        end
        return length(child_axes)
    end


    function state(scene)
        [(node_id(node), parent(node) === nothing ? nothing : node_id(parent(node)),
          link(node), symbol(node), scale(node), deepcopy(Dict(pairs(node_attributes(node)))))
         for node in traverse(scene, identity)]
    end
    function rng_state()
        io = IOBuffer()
        serialize(io, copy(default_rng()))
        take!(io)
    end
    function first_product_oracle(axis, product_symbol)
        products = AMAPSim._axis_owned_nodes(axis, product_symbol)
        filter!(products) do node
            get(node_attributes(parent(node)), :AxisInternodeIndex, nothing) isa Integer
        end
        isempty(products) && return nothing
        return argmin(node -> parent(node)[:AxisInternodeIndex], products)
    end
end

@testitem "First axis product reduction preserves explicit ranks, ties and live topology" setup=[DimensionUpdatePerformanceFixtures, AxisOwnedTraversalFixtures] begin
    using AMAPSim
    using MultiScaleTreeGraph
    using .DimensionUpdatePerformanceFixtures: first_product_oracle, state, rng_state
    using .AxisOwnedTraversalFixtures: fixture

    f = fixture()
    f.first_phytomer[:AxisInternodeIndex] = 4
    f.direct_phytomer[:AxisInternodeIndex] = 2
    f.last_phytomer[:AxisInternodeIndex] = 2
    f.nested_phytomer[:AxisInternodeIndex] = -10
    before, rng_before = state(f.scene), rng_state()
    for product_symbol in (:Internode, :Leaf, :Flower)
        @test AMAPSim._first_axis_product(f.axis, product_symbol) ===
            first_product_oracle(f.axis, product_symbol)
    end
    @test AMAPSim._first_axis_product(f.axis, :Internode) === f.direct_internode
    @test AMAPSim._first_axis_product(f.axis, :Leaf) === f.last_leaf
    @test isequal(state(f.scene), before)
    @test rng_state() == rng_before

    cache_nodes!(f.axis)
    reparent!(f.direct_phytomer, f.last_growth_unit)
    @test AMAPSim._first_axis_product(f.axis, :Internode) === f.last_internode
    @test AMAPSim._first_axis_product(f.axis, :Internode) ===
        first_product_oracle(f.axis, :Internode)
    f.last_phytomer[:AxisInternodeIndex] = missing
    @test AMAPSim._first_axis_product(f.axis, :Internode) === f.direct_internode
    reparent!(f.direct_phytomer, f.nested_axis)
    @test AMAPSim._first_axis_product(f.axis, :Internode) === f.first_internode
    pop!(f.first_phytomer, :AxisInternodeIndex)
    @test AMAPSim._first_axis_product(f.axis, :Internode) === nothing
    @test AMAPSim._first_axis_product(f.axis, :Internode) ===
        first_product_oracle(f.axis, :Internode)
end

@testitem "Dimension and insertion updates match historical kernels across FPA geometry modes" setup=[DimensionUpdatePerformanceFixtures, BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using .DimensionUpdatePerformanceFixtures:
        historical_update_axis_dimensions!, state, rng_state

    # Cover both rank directions and all normalization scopes, including
    # dynamic maturation, age-specific negative diameter control and sympody.
    for counting_base in (0.0, 1.0), counting_unit in (0.0, 1.0, 2.0), direction in (0.0, 1.0)
        parameters = BotanicalArchitectureFixtures.parameters(
            maximum_test_count=2.0,
            preformed_count=2.0,
            maximum_growth_units=2.0,
            topology_counting_base=counting_base,
            topology_counting_unit=counting_unit,
            geometry_counting_direction=direction,
            lateral_nature=0.0,
            axillary_count=1.0,
            axillary_probability=1.0,
            immediate_branched_state_probability=0.0,
            maximum_branching_order=2.0,
            initial_organ_length=10.0,
            length_variation_ratio=2.0,
            length_variation_zone=3.0,
            initial_organ_diameter=2.0,
            diameter_variation_ratio=-1.5,
            diameter_variation_zone=2.0,
            initial_organ_insertion_angle=60.0,
            insertion_angle_variation_ratio=0.5,
            insertion_angle_variation_zone=3.0,
            sympodial_probability_between_growth_units=-1.0,
            initial_sympodial_angle=60.0,
            final_sympodial_angle=20.0,
            sympodial_angle_variation_zone=2.0,
        )
        topology = build_initial_topology(parameters)
        model = build_model(topology;
            development_increment=4.0, parameters, seed=77)
        run!(model; outputs=:none)
        for node in AMAPSim._axis_owned_nodes(topology.axis, :Internode)
            node[:PrimaryGrowthDiameter] = -9.0
        end
        old_scene = deepcopy(topology.scene)
        old_axis = only(node for node in traverse(old_scene, identity)
                        if node_id(node) == node_id(topology.axis))
        actual_count = topology.axis[:DevelopmentSiteCount]
        rng_before = rng_state()
        scene_version_before = PlantGeom.scene_version(topology.scene)
        historical_update_axis_dimensions!(old_axis, actual_count, parameters;
            theoretical_test_count=actual_count + 3)
        AMAPSim._update_axis_dimensions!(topology.axis, actual_count, parameters;
            theoretical_test_count=actual_count + 3)
        @test isequal(state(topology.scene), state(old_scene))
        @test PlantGeom.scene_version(topology.scene) == scene_version_before + 1
        @test rng_state() == rng_before
    end
end

@testitem "Insertion updates preserve historical results after reparenting and compression" setup=[DimensionUpdatePerformanceFixtures, BotanicalArchitectureFixtures] begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantSimEngine
    using .DimensionUpdatePerformanceFixtures:
        historical_update_lateral_insertion_angles!, state, rng_state

    parameters = BotanicalArchitectureFixtures.parameters(
        maximum_test_count=2.0, preformed_count=2.0,
        maximum_growth_units=2.0, lateral_nature=0.0,
        axillary_count=1.0, axillary_probability=1.0,
        immediate_branched_state_probability=0.0,
        maximum_branching_order=2.0,
        initial_organ_insertion_angle=60.0,
        insertion_angle_variation_ratio=0.5,
        insertion_angle_variation_zone=3.0,
    )
    topology = build_initial_topology(parameters)
    model = build_model(topology;
        development_increment=4.0, parameters, seed=79)
    run!(model; outputs=:none)
    axes = filter(node -> symbol(node) == :Axis, traverse(topology.scene, identity))
    @test length(axes) >= 2

    function check_update(axis)
        historical_scene = deepcopy(topology.scene)
        historical_axis = only(node for node in traverse(historical_scene, identity)
                               if node_id(node) == node_id(axis))
        rng_before = rng_state()
        expected_count = historical_update_lateral_insertion_angles!(historical_axis, parameters)
        @test AMAPSim._update_lateral_insertion_angles!(axis, parameters) == expected_count
        @test isequal(state(topology.scene), state(historical_scene))
        @test rng_state() == rng_before
    end
    foreach(check_update, axes)

    # Move a lateral to a different supported bearer, updating the authoritative
    # metadata as normalization requires. Selections must use the live tree.
    branch = first(axis for axis in axes if axis !== topology.axis)
    sites = AMAPSim._axis_owned_nodes(topology.axis, :Phytomer)
    target = last(sites)
    cache_nodes!(topology.scene)
    reparent!(branch, target)
    branch[:BearerAxisID] = node_id(topology.axis)
    branch[:BearerPhytomerID] = node_id(target)
    branch[:BearerAxisPhytomerIndex] = target[:AxisPhytomerIndex]
    branch[:BearerAxisInternodeIndex] = target[:AxisInternodeIndex]
    branch[:BearerInternodeID] = node_id(only(
        node for node in children(target) if symbol(node) == :Internode))
    foreach(check_update, axes)

    # Project away intervening containers while preserving axis ownership.
    # The fallback insertion scope for direct Phytomers must stay identical.
    for axis in axes
        for phytomer in AMAPSim._axis_owned_nodes(axis, :Phytomer)
            reparent!(phytomer, axis)
        end
    end
    foreach(check_update, axes)
end
