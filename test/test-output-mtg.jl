@testitem "High-level MTG plant output is overwrite-safe and round-trippable" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(internode_length=0.2, internode_width=0.02)
    features = AMAPSim._native_mtg_features(topology.scene)
    @test AMAPSim._native_mtg_feature_overrides(topology.scene, features) === nothing
    mktempdir() do directory
        path = joinpath(directory, "plant.mtg")
        written = write_plant(path, topology)
        @test written == abspath(path)
        @test isfile(path)

        round_tripped = read_plant(path)
        @test topology_signature(round_tripped) == topology_signature(topology.scene)
        @test round_tripped[:SchemaVersion] == "0.3"
        nodes = Dict(symbol(node) => node for node in traverse(round_tripped, identity))
        @test haskey(nodes, :Phytomer)
        @test !haskey(nodes, :TestSite)
        @test nodes[:Internode][:Length] == 0.2
        @test nodes[:Internode][:Width] == 0.02
        @test nodes[:Bud][:State] == "active"

        @test_throws ArgumentError write_plant(path, topology)
        @test write_plant(path, topology.scene; overwrite=true) == abspath(path)
        @test topology_signature(read_plant(path)) == topology_signature(topology.scene)

        directory_destination = joinpath(directory, "not-a-file.mtg")
        mkdir(directory_destination)
        sentinel = joinpath(directory_destination, "sentinel")
        write(sentinel, "preserve me")
        @test_throws ArgumentError write_plant(
            directory_destination,
            topology;
            overwrite=true,
        )
        @test read(sentinel, String) == "preserve me"
    end
end


@testitem "Plant output discovers topology and attributes added after caching" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(
        internode_length=0.2,
        internode_width=0.02,
    )
    cache_nodes!(topology.scene)
    added = add_initial_plant!(
        topology.scene;
        plant_index=2,
        internode_length=0.3,
        internode_width=0.03,
    )
    added.internode[:PostCacheScalar] = 271_828
    @test length(children(topology.scene)) == 2

    source_signature = topology_signature(topology.scene)
    source_ids = node_id.(AMAPSim._normalization_preorder(topology.scene))
    source_scalar = added.internode[:PostCacheScalar]

    mktempdir() do directory
        mtg_path = joinpath(directory, "post-cache.mtg")
        @test write_plant(mtg_path, topology) == abspath(mtg_path)
        mtg_round_trip = read_plant(mtg_path)
        mtg_internode = MultiScaleTreeGraph.get_node(
            mtg_round_trip,
            node_id(added.internode),
        )
        @test count(
            node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.plant,
            AMAPSim._normalization_preorder(mtg_round_trip),
        ) == 2
        @test mtg_internode[:PostCacheScalar] == source_scalar
        @test topology_signature(topology.scene) == source_signature
        @test node_id.(AMAPSim._normalization_preorder(topology.scene)) == source_ids
        @test added.internode[:PostCacheScalar] == source_scalar

        build_geometry!(topology)
        geometry_signature = topology_signature(topology.scene)
        geometry_ids = node_id.(AMAPSim._normalization_preorder(topology.scene))
        opf_path = joinpath(directory, "post-cache.opf")
        @test write_plant(opf_path, topology) == abspath(opf_path)
        opf_round_trip = read_plant(opf_path)
        opf_internode = MultiScaleTreeGraph.get_node(
            opf_round_trip,
            node_id(added.internode),
        )
        @test count(
            node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.plant,
            AMAPSim._normalization_preorder(opf_round_trip),
        ) == 2
        @test opf_internode[:PostCacheScalar] == source_scalar
        @test topology_signature(topology.scene) == geometry_signature
        @test node_id.(AMAPSim._normalization_preorder(topology.scene)) == geometry_ids
        @test added.internode[:PostCacheScalar] == source_scalar
    end
end


@testitem "Sparse MTG output remaps only topology-local node references" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(plant_index=1)
    retained = add_initial_plant!(topology.scene; plant_index=2)
    bearer_phytomer = retained.phytomer
    bearer_internode = retained.internode
    lateral_axis = AMAPSim._amapsim_node(
        bearer_phytomer,
        :+,
        :Axis,
        1,
        AMAPSIM_MTG_SCALES.axis;
        attributes=(
            DevelopmentSiteCount=1,
            PhytomerCount=1,
            BranchingType="immediate",
            LateralProductionIndex=3,
            Nature=0,
            InitialPhysiologicalAge=4.0,
            WhorlSlot=1,
            WhorlSize=1,
            BearerPhytomerID=node_id(bearer_phytomer),
            BearerAxisID=node_id(retained.axis),
            BearerAxisPhytomerIndex=bearer_phytomer[:AxisPhytomerIndex],
            BearerAxisInternodeIndex=bearer_phytomer[:AxisInternodeIndex],
            BearerInternodeID=node_id(bearer_internode),
        ),
    )
    lateral_axis[:InitializationBearerID] = node_id(lateral_axis)
    lateral_phytomer = AMAPSim._amapsim_node(
        lateral_axis,
        :/,
        :Phytomer,
        1,
        AMAPSIM_MTG_SCALES.phytomer;
        attributes=(
            AxisPhytomerIndex=1,
            GrowthUnitPhytomerIndex=1,
            CyclePhytomerIndex=1,
            ZonePhytomerIndex=1,
            AxisInternodeIndex=1,
            GrowthUnitInternodeIndex=1,
            CycleInternodeIndex=1,
            LegacyAxisTestIndex=1,
            LegacyGrowthUnitTestIndex=1,
            LegacyCycleTestIndex=1,
            LegacyZoneTestIndex=1,
            BranchingState="undifferentiated",
        ),
    )
    native_leaf = AMAPSim._amapsim_node(
        lateral_phytomer,
        :/,
        :Leaf,
        1,
        AMAPSIM_MTG_SCALES.organ;
        attributes=(
            OrganIndex=1,
            RuntimeScaffold=false,
            WhorlSlot=1,
            BearerPhytomerID=node_id(bearer_phytomer),
            BearerAxisID=node_id(retained.axis),
            BearerInternodeID=node_id(bearer_internode),
            PhysiologicalAge=4.0,
            BirthTime=0.0,
            Lifespan=10.0,
            OrganState=:active,
            OrganKind=:leaf,
            GeometryPrototype=:Leaf,
            Length=0.2,
            Width=0.1,
            Thickness=0.01,
        ),
    )
    bearer_internode[:BendingAxisID] = node_id(lateral_axis)
    bearer_internode[:SourceNodeID] = node_id(bearer_internode)
    bearer_internode[:EventID] = 777

    MultiScaleTreeGraph.prune!(topology.plant)
    source_ids = node_id.(traverse(topology.scene, identity))
    @test source_ids != collect(eachindex(source_ids))
    source_signature = topology_signature(topology.scene)
    attribute_snapshot(root) = [
        (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
        for node in traverse(root, identity)
    ]
    source_attributes = attribute_snapshot(topology.scene)
    source_store = node_attributes(topology.scene).ref.store
    source_column_ids = [
        objectid(column)
        for bucket in source_store.buckets for column in bucket.columns
    ]
    source_references = (
        primary_initialization=retained.axis[:InitializationBearerID],
        lateral_initialization=lateral_axis[:InitializationBearerID],
        bearer_phytomer=lateral_axis[:BearerPhytomerID],
        bearer_axis=lateral_axis[:BearerAxisID],
        bearer_internode=lateral_axis[:BearerInternodeID],
        bending=bearer_internode[:BendingAxisID],
        leaf_bearer_phytomer=native_leaf[:BearerPhytomerID],
        leaf_bearer_axis=native_leaf[:BearerAxisID],
        leaf_bearer_internode=native_leaf[:BearerInternodeID],
        source=bearer_internode[:SourceNodeID],
        event=bearer_internode[:EventID],
    )
    function _legacy_native_mtg_serialized_attributes(
        node,
        feature_names,
        nodes,
        serialized_positions,
    )
        serialized = Dict{Symbol,Any}()
        for (name, value) in pairs(node_attributes(node))
            name in feature_names || continue
            serialized[name] = if name in AMAPSim._NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES
                AMAPSim._native_mtg_serialized_reference_id(
                    value,
                    name,
                    node,
                    nodes,
                    serialized_positions,
                )
            else
                value
            end
        end
        return serialized
    end

    function _legacy_native_mtg_serialization_root(root, features, nodes)
        serialized_positions = Dict(
            node_id(node) => serialized_id
            for (serialized_id, node) in enumerate(nodes)
        )
        feature_names = Set(Symbol.(features.NAME))
        copies = Dict{Int,Node}()
        serialized_root = nothing
        for (serialized_id, source) in enumerate(nodes)
            encoding = NodeMTG(
                link(source),
                symbol(source),
                index(source),
                scale(source),
            )
            attributes = _legacy_native_mtg_serialized_attributes(
                source,
                feature_names,
                nodes,
                serialized_positions,
            )
            serialized = if isnothing(parent(source))
                Node(serialized_id, encoding, attributes)
            else
                Node(
                    serialized_id,
                    copies[node_id(parent(source))],
                    encoding,
                    attributes,
                )
            end
            copies[node_id(source)] = serialized
            isnothing(serialized_root) && (serialized_root = serialized)
        end
        return serialized_root
    end

    features = AMAPSim._native_mtg_features(topology.scene)
    source_nodes = AMAPSim._normalization_preorder(topology.scene)
    serialized = _legacy_native_mtg_serialization_root(
        topology.scene,
        features,
        source_nodes,
    )
    @test serialized !== topology.scene
    @test node_id.(traverse(serialized, identity)) ==
          collect(1:length(source_ids))
    serialized_positions = Dict(
        node_id(node) => position for (position, node) in enumerate(source_nodes)
    )
    feature_overrides = AMAPSim._native_mtg_feature_overrides(
        topology.scene,
        features,
        source_nodes,
    )
    @test Set(keys(feature_overrides)) == Set(
        AMAPSim._NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES,
    )
    @test !haskey(feature_overrides, :SourceNodeID)
    @test !haskey(feature_overrides, :EventID)
    for (position, node) in enumerate(source_nodes)
        attributes = node_attributes(node)
        for name in AMAPSim._NATIVE_MTG_NODE_REFERENCE_ATTRIBUTES
            source_value = get(attributes, name, nothing)
            expected_value = source_value === nothing || ismissing(source_value) ?
                             source_value : serialized_positions[Int(source_value)]
            @test feature_overrides[name][position] === expected_value
        end
    end

    mktempdir() do directory
        path = joinpath(directory, "sparse.mtg")
        oracle_path = joinpath(directory, "sparse-copy-oracle.mtg")
        write_mtg(
            oracle_path,
            serialized,
            get_classes(serialized),
            nothing,
            features,
        )
        write_plant(path, topology.scene)
        @test read(path) == read(oracle_path)
        restored = read_plant(path)
        restored_nodes = traverse(restored, identity)
        restored_ids = node_id.(restored_nodes)
        @test restored_ids == collect(eachindex(restored_ids))

        primary_axis = only(
            node for node in restored_nodes
            if symbol(node) == :Axis && symbol(parent(node)) == :Plant
        )
        restored_lateral_axis = only(
            node for node in restored_nodes
            if symbol(node) == :Axis && symbol(parent(node)) == :Phytomer
        )
        restored_bearer_phytomer = parent(restored_lateral_axis)
        restored_bearer_internode = only(
            node for node in children(restored_bearer_phytomer)
            if symbol(node) == :Internode
        )
        restored_leaf = only(
            node for node in restored_nodes if symbol(node) == :Leaf
        )
        primary_initialization_bearer = only(
            node for node in children(primary_axis)
            if symbol(node) == :AnnualShoot
        )
        provenance_internode = only(
            node for node in restored_nodes
            if symbol(node) == :Internode &&
               get(node_attributes(node), :SourceNodeID, nothing) ==
               source_references.source
        )

        @test primary_axis[:InitializationBearerID] ==
              node_id(primary_initialization_bearer)
        @test restored_lateral_axis[:InitializationBearerID] ==
              node_id(restored_lateral_axis)
        @test restored_lateral_axis[:BearerPhytomerID] ==
              node_id(restored_bearer_phytomer)
        @test restored_lateral_axis[:BearerAxisID] == node_id(primary_axis)
        @test restored_lateral_axis[:BearerInternodeID] ==
              node_id(restored_bearer_internode)
        @test provenance_internode[:BendingAxisID] ==
              node_id(restored_lateral_axis)
        restored_leaf_phytomer = parent(restored_leaf)
        @test symbol(restored_leaf_phytomer) == :Phytomer
        @test parent(restored_leaf_phytomer) === restored_lateral_axis
        @test restored_leaf[:BearerPhytomerID] ==
              node_id(restored_bearer_phytomer)
        @test restored_leaf[:BearerAxisID] == node_id(primary_axis)
        @test restored_leaf[:BearerInternodeID] ==
              node_id(restored_bearer_internode)
        @test restored_leaf[:OrganState] === :active
        @test restored_leaf[:OrganKind] === :leaf
        @test restored_leaf[:GeometryPrototype] === :Leaf
        @test restored_leaf[:PhysiologicalAge] == 4.0
        @test restored_lateral_axis[:InitialPhysiologicalAge] == 4.0
        @test get(
            node_attributes(restored_lateral_axis),
            :PhysiologicalAge,
            nothing,
        ) === nothing
        @test AMAPSim.organ_is_active(restored_leaf)
        @test provenance_internode[:SourceNodeID] == source_references.source
        @test provenance_internode[:EventID] == source_references.event

        @test topology_signature(topology.scene) == source_signature
        @test attribute_snapshot(topology.scene) == source_attributes
        @test node_attributes(topology.scene).ref.store === source_store
        @test [
            objectid(column)
            for bucket in source_store.buckets for column in bucket.columns
        ] == source_column_ids
        @test (
            primary_initialization=retained.axis[:InitializationBearerID],
            lateral_initialization=lateral_axis[:InitializationBearerID],
            bearer_phytomer=lateral_axis[:BearerPhytomerID],
            bearer_axis=lateral_axis[:BearerAxisID],
            bearer_internode=lateral_axis[:BearerInternodeID],
            bending=bearer_internode[:BendingAxisID],
            leaf_bearer_phytomer=native_leaf[:BearerPhytomerID],
            leaf_bearer_axis=native_leaf[:BearerAxisID],
            leaf_bearer_internode=native_leaf[:BearerInternodeID],
            source=bearer_internode[:SourceNodeID],
            event=bearer_internode[:EventID],
        ) == source_references

        invalid = build_initial_topology()
        invalid.internode[:BendingAxisID] = 10_000
        invalid_signature = topology_signature(invalid.scene)
        invalid_attributes = attribute_snapshot(invalid.scene)
        destination = joinpath(directory, "preserved.mtg")
        write(destination, "preserve existing destination")
        directory_entries = sort(readdir(directory))
        error = try
            write_plant(destination, invalid; overwrite=true)
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError
        @test occursin(
            "BendingAxisID references absent MTG node 10000",
            sprint(showerror, error),
        )
        @test read(destination, String) == "preserve existing destination"
        @test sort(readdir(directory)) == directory_entries
        @test topology_signature(invalid.scene) == invalid_signature
        @test attribute_snapshot(invalid.scene) == invalid_attributes
    end
end


@testitem "Canonical node identities and bending references reject I/O transactionally" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom

    for invalid_identifier in (1.0, true, "1")
        error = try
            AMAPSim._canonical_node_identifier(invalid_identifier, "test")
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError
        @test occursin(
            "MTG node identifiers must be integers",
            sprint(showerror, error),
        )
    end

    parented_scene = build_initial_topology()
    external_parent = deepcopy(parented_scene.scene)
    empty!(children(external_parent))
    setfield!(parented_scene.scene, :parent, external_parent)
    parent_error = try
        AMAPSim._validate_canonical_mtg(
            parented_scene.scene;
            context="test",
        )
        nothing
    catch caught
        caught
    finally
        setfield!(parented_scene.scene, :parent, nothing)
    end
    @test parent_error isa ArgumentError
    @test sprint(showerror, parent_error) ==
          "ArgumentError: test Scene root must not have a parent"

    mktempdir() do directory
        function assert_write_rejected(
            topology,
            filename,
            expected_error,
            expected_message,
        )
            destination = joinpath(directory, filename)
            sentinel = "preserve $filename"
            write(destination, sentinel)
            directory_entries = sort(readdir(directory))
            node_ids = node_id.(traverse(topology.scene, identity))
            error = try
                write_plant(destination, topology; overwrite=true)
                nothing
            catch caught
                caught
            end
            @test error isa expected_error
            @test occursin(expected_message, sprint(showerror, error))
            @test read(destination, String) == sentinel
            @test sort(readdir(directory)) == directory_entries
            @test node_id.(traverse(topology.scene, identity)) == node_ids
        end

        zero_id = build_initial_topology()
        setfield!(zero_id.internode, :id, 0)
        assert_write_rejected(
            zero_id,
            "zero-id.opf",
            DomainError,
            "MTG node identifiers must be positive",
        )

        duplicate_id = build_initial_topology()
        duplicate_identifier = node_id(duplicate_id.bud)
        setfield!(duplicate_id.internode, :id, duplicate_identifier)
        assert_write_rejected(
            duplicate_id,
            "duplicate-id.mtg",
            ArgumentError,
            "node ID $duplicate_identifier occurs more than once",
        )

        noninteger_bending = build_initial_topology()
        noninteger_bending.internode[:BendingAxisID] = 1.5
        assert_write_rejected(
            noninteger_bending,
            "noninteger-bending.mtg",
            ArgumentError,
            "attribute BendingAxisID must be an integer MTG node identifier",
        )

        nonpositive_bending = build_initial_topology()
        nonpositive_bending.internode[:BendingAxisID] = 0
        assert_write_rejected(
            nonpositive_bending,
            "nonpositive-bending.opf",
            DomainError,
            "attribute BendingAxisID must be positive",
        )

        absent_bending = build_initial_topology()
        absent_bending.internode[:BendingAxisID] = 10_000
        assert_write_rejected(
            absent_bending,
            "absent-bending.mtg",
            ArgumentError,
            "BendingAxisID references absent MTG node 10000",
        )

        nonaxis_bending = build_initial_topology()
        target_id = node_id(nonaxis_bending.phytomer)
        nonaxis_bending.internode[:BendingAxisID] = target_id
        assert_write_rejected(
            nonaxis_bending,
            "nonaxis-bending.opf",
            ArgumentError,
            "BendingAxisID $target_id does not reference an Axis",
        )

        invalid_read = build_initial_topology()
        invalid_target_id = node_id(invalid_read.internode)
        invalid_read.internode[:BendingAxisID] = invalid_target_id
        source = joinpath(directory, "invalid-read.mtg")
        write_mtg(source, invalid_read.scene)
        source_contents = read(source)
        read_error = try
            read_plant(source)
            nothing
        catch caught
            caught
        end
        @test read_error isa ArgumentError
        @test occursin(
            "read_plant node $(node_id(invalid_read.internode)) " *
            "BendingAxisID $invalid_target_id does not reference an Axis",
            sprint(showerror, read_error),
        )
        @test read(source) == source_contents

        invalid_opf_read = build_initial_topology(
            internode_length=0.2,
            internode_width=0.02,
        )
        build_geometry!(invalid_opf_read)
        invalid_opf_target_id = node_id(invalid_opf_read.internode)
        invalid_opf_read.internode[:BendingAxisID] = invalid_opf_target_id
        opf_source = joinpath(directory, "invalid-read.opf")
        PlantGeom.write_opf(
            opf_source,
            invalid_opf_read.scene;
            coordinate_scale=1.0,
        )
        opf_source_contents = read(opf_source)
        opf_read_error = try
            read_plant(opf_source)
            nothing
        catch caught
            caught
        end
        @test opf_read_error isa ArgumentError
        @test occursin(
            "BendingAxisID $invalid_opf_target_id does not reference an Axis",
            sprint(showerror, opf_read_error),
        )
        @test read(opf_source) == opf_source_contents
    end
end


@testitem "Legacy runtime scaffold normalization stays outside Phytomer" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology(runtime_scaffold=true)
    legacy_site = AMAPSim._amapsim_node(
        topology.zone,
        :/,
        :TestSite,
        1,
        AMAPSIM_MTG_SCALES.test_site;
        attributes=(
            TestSiteIndex=1,
            GrowthUnitTestIndex=1,
            CycleTestIndex=1,
            AxisTestIndex=1,
            RealizedInternode=true,
        ),
    )
    MultiScaleTreeGraph.reparent!(topology.internode, legacy_site)
    MultiScaleTreeGraph.reparent!(topology.bud, legacy_site)
    topology.scene[:SchemaVersion] = "0.1"
    for scope in (
        topology.axis,
        topology.growth_unit,
        topology.growth_cycle,
        topology.zone,
    )
        scope[:LegacyTestCount] = scope[:DevelopmentSiteCount]
        delete!(node_attributes(scope), :DevelopmentSiteCount)
    end
    topology.axis[:PhysiologicalAge] = topology.axis[:InitialPhysiologicalAge]
    topology.bud[:PhysiologicalAge] = topology.bud[:CurrentPhysiologicalAge]
    delete!(node_attributes(topology.axis), :InitialPhysiologicalAge)
    delete!(node_attributes(topology.bud), :CurrentPhysiologicalAge)

    mktempdir() do directory
        path = joinpath(directory, "legacy-scaffold.mtg")
        write_mtg(path, topology.scene)
        normalized = read_plant(path; normalize_legacy=true)
        @test !any(
            node -> symbol(node) in (:Phytomer, :TestSite),
            traverse(normalized, identity),
        )
        internode = only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Internode
        )
        bud = only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Bud
        )
        @test internode[:RuntimeScaffold] === true
        @test parent(internode) === parent(bud)
        @test symbol(parent(internode)) == :Zone
        @test write_plant(joinpath(directory, "canonical-scaffold.mtg"), normalized) ==
              abspath(joinpath(directory, "canonical-scaffold.mtg"))
    end
end

@testitem "Plant-file migration is explicit, transactional, and source preserving" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom

    function downgrade_schema!(root, version; alias_only::Bool)
        root[:SchemaVersion] = version
        for node in traverse(root, identity)
            node_symbol = symbol(node)
            attributes = node_attributes(node)
            if node_symbol in (:Axis, :GrowthUnit, :GrowthCycle, :Zone)
                count = get(attributes, :DevelopmentSiteCount, nothing)
                if !(count === nothing || ismissing(count))
                    attributes[:LegacyTestCount] = count
                    delete!(attributes, :DevelopmentSiteCount)
                end
            end
            if node_symbol == :Axis
                age = get(attributes, :InitialPhysiologicalAge, nothing)
                if !(age === nothing || ismissing(age))
                    attributes[:PhysiologicalAge] = age
                    alias_only && delete!(attributes, :InitialPhysiologicalAge)
                end
            elseif node_symbol == :Bud
                age = get(attributes, :CurrentPhysiologicalAge, nothing)
                if !(age === nothing || ismissing(age))
                    attributes[:PhysiologicalAge] = age
                    alias_only && delete!(attributes, :CurrentPhysiologicalAge)
                end
            end
        end
        return root
    end

    topology = build_initial_topology(runtime_scaffold=true)
    legacy_site = AMAPSim._amapsim_node(
        topology.zone,
        :/,
        :TestSite,
        1,
        AMAPSIM_MTG_SCALES.test_site;
        attributes=(
            TestSiteIndex=1,
            GrowthUnitTestIndex=1,
            CycleTestIndex=1,
            AxisTestIndex=1,
            RealizedInternode=true,
        ),
    )
    MultiScaleTreeGraph.reparent!(topology.internode, legacy_site)
    MultiScaleTreeGraph.reparent!(topology.bud, legacy_site)
    downgrade_schema!(topology.scene, "0.1"; alias_only=true)

    mktempdir() do directory
        source = joinpath(directory, "legacy.mtg")
        destination = joinpath(directory, "canonical.mtg")
        write_mtg(source, topology.scene)
        source_bytes = read(source)

        @test_throws ArgumentError read_plant(source)
        @test migrate_plant(
            source,
            destination;
            input_format=:mtg,
            output_format=:mtg,
        ) == abspath(destination)
        @test read(source) == source_bytes
        @test read_plant(source; normalize_legacy=true)[:SchemaVersion] == "0.3"

        migrated = read_plant(destination)
        @test migrated[:SchemaVersion] == "0.3"
        @test migrated[:NormalizedFromSchemaVersion] == "0.1"
        @test !any(
            node -> symbol(node) in (:TestSite, :Metamer),
            traverse(migrated, identity),
        )
        migrated_axis = only(
            node for node in traverse(migrated, identity) if symbol(node) == :Axis
        )
        migrated_bud = only(
            node for node in traverse(migrated, identity) if symbol(node) == :Bud
        )
        @test migrated_axis[:DevelopmentSiteCount] == 0
        @test migrated_axis[:InitialPhysiologicalAge] == 1
        @test migrated_bud[:CurrentPhysiologicalAge] == 1
        @test get(node_attributes(migrated_axis), :LegacyTestCount, nothing) === nothing
        @test get(node_attributes(migrated_axis), :PhysiologicalAge, nothing) === nothing
        @test get(node_attributes(migrated_bud), :PhysiologicalAge, nothing) === nothing

        @test_throws ArgumentError migrate_plant(source, source; overwrite=true)
        source_link = joinpath(directory, "legacy-link.mtg")
        symlink(source, source_link)
        @test_throws ArgumentError migrate_plant(source_link, source; overwrite=true)
        @test read(source) == source_bytes

        sentinel = joinpath(directory, "sentinel.mtg")
        write(sentinel, "preserve me")
        @test_throws ArgumentError migrate_plant(source, sentinel)
        @test read(sentinel, String) == "preserve me"
        @test migrate_plant(source, sentinel; overwrite=true) == abspath(sentinel)
        @test read_plant(sentinel)[:SchemaVersion] == "0.3"

        extensionless_source = joinpath(directory, "legacy-without-extension")
        write_mtg(extensionless_source, topology.scene)
        explicit = joinpath(directory, "canonical-without-extension")
        @test migrate_plant(
            extensionless_source,
            explicit;
            input_format=:mtg,
            output_format=:mtg,
        ) == abspath(explicit)
        @test read_plant(explicit; format=:mtg)[:SchemaVersion] == "0.3"

        previous = build_initial_topology(
            runtime_scaffold=false,
            physiological_age=3,
        )
        previous.growth_unit[:PhysiologicalAge] = 3
        previous.internode[:PhysiologicalAge] = 3
        downgrade_schema!(previous.scene, "0.2"; alias_only=false)
        previous_lateral_axis = AMAPSim._amapsim_node(
            previous.phytomer,
            :+,
            :Axis,
            1,
            AMAPSIM_MTG_SCALES.axis;
            attributes=(
                LegacyTestCount=4,
                PhytomerCount=0,
                InitialPhysiologicalAge=2,
                PhysiologicalAge=2,
                BranchingType="immediate",
                LateralProductionIndex=1,
                WhorlSlot=1,
                WhorlSize=1,
            ),
        )
        previous_lateral_axis[:InitializationBearerID] =
            node_id(previous_lateral_axis)
        previous_source = joinpath(directory, "previous-v0.2.mtg")
        previous_destination = joinpath(directory, "previous-v0.3.mtg")
        write_mtg(previous_source, previous.scene)
        previous_source_bytes = read(previous_source)
        @test_throws ArgumentError read_plant(previous_source)

        normalized_previous = read_plant(
            previous_source;
            normalize_legacy=true,
        )
        @test read(previous_source) == previous_source_bytes
        @test normalized_previous[:SchemaVersion] == "0.3"
        @test normalized_previous[:NormalizedFromSchemaVersion] == "0.2"
        previous_nodes = collect(traverse(normalized_previous, identity))
        previous_axis = only(
            node for node in previous_nodes
            if symbol(node) == :Axis && symbol(parent(node)) == :Plant
        )
        normalized_lateral_axis = only(
            node for node in previous_nodes
            if symbol(node) == :Axis && symbol(parent(node)) == :Phytomer
        )
        previous_bud = only(node for node in previous_nodes if symbol(node) == :Bud)
        previous_growth_unit = only(
            node for node in previous_nodes if symbol(node) == :GrowthUnit
        )
        previous_internode = only(
            node for node in previous_nodes if symbol(node) == :Internode
        )
        @test previous_axis[:DevelopmentSiteCount] == 1
        @test previous_axis[:InitialPhysiologicalAge] == 3
        @test normalized_lateral_axis[:DevelopmentSiteCount] == 4
        @test normalized_lateral_axis[:InitialPhysiologicalAge] == 2
        @test previous_bud[:CurrentPhysiologicalAge] == 3
        @test previous_growth_unit[:PhysiologicalAge] == 3.0
        @test previous_internode[:PhysiologicalAge] == 3.0
        @test all(previous_nodes) do node
            attributes = node_attributes(node)
            node_symbol = symbol(node)
            node_symbol in (:Axis, :GrowthUnit, :GrowthCycle, :Zone) ||
                return true
            return get(attributes, :LegacyTestCount, nothing) === nothing
        end
        @test get(node_attributes(previous_axis), :PhysiologicalAge, nothing) === nothing
        @test get(
            node_attributes(normalized_lateral_axis),
            :PhysiologicalAge,
            nothing,
        ) === nothing
        @test get(node_attributes(previous_bud), :PhysiologicalAge, nothing) === nothing

        @test migrate_plant(previous_source, previous_destination) ==
              abspath(previous_destination)
        @test read(previous_source) == previous_source_bytes
        migrated_previous = read_plant(previous_destination)
        @test topology_signature(migrated_previous) ==
              topology_signature(normalized_previous)
        migrated_previous_nodes = collect(traverse(migrated_previous, identity))
        @test only(
            node[:PhysiologicalAge] for node in migrated_previous_nodes
            if symbol(node) == :GrowthUnit
        ) == 3.0
        @test only(
            node[:PhysiologicalAge] for node in migrated_previous_nodes
            if symbol(node) == :Internode
        ) == 3.0

        count_conflict = build_initial_topology(runtime_scaffold=false)
        downgrade_schema!(count_conflict.scene, "0.2"; alias_only=false)
        count_conflict.axis[:DevelopmentSiteCount] =
            count_conflict.axis[:LegacyTestCount] + 1
        count_conflict_source = joinpath(directory, "v0.2-count-conflict.mtg")
        write_mtg(count_conflict_source, count_conflict.scene)
        count_conflict_bytes = read(count_conflict_source)
        count_conflict_destination = joinpath(
            directory,
            "v0.2-count-conflict-destination.mtg",
        )
        write(count_conflict_destination, "preserve count conflict")
        count_error = try
            migrate_plant(
                count_conflict_source,
                count_conflict_destination;
                overwrite=true,
            )
            nothing
        catch caught
            caught
        end
        @test count_error isa ArgumentError
        @test occursin("conflicting LegacyTestCount", sprint(showerror, count_error))
        @test read(count_conflict_source) == count_conflict_bytes
        @test read(count_conflict_destination, String) == "preserve count conflict"

        age_conflict = build_initial_topology(
            runtime_scaffold=false,
            physiological_age=2,
        )
        downgrade_schema!(age_conflict.scene, "0.2"; alias_only=false)
        age_conflict.axis[:PhysiologicalAge] = 3
        age_conflict_source = joinpath(directory, "v0.2-age-conflict.mtg")
        write_mtg(age_conflict_source, age_conflict.scene)
        age_conflict_bytes = read(age_conflict_source)
        age_conflict_destination = joinpath(
            directory,
            "v0.2-age-conflict-destination.mtg",
        )
        write(age_conflict_destination, "preserve age conflict")
        age_error = try
            migrate_plant(
                age_conflict_source,
                age_conflict_destination;
                overwrite=true,
            )
            nothing
        catch caught
            caught
        end
        @test age_error isa ArgumentError
        @test occursin(
            "inconsistent InitialPhysiologicalAge",
            sprint(showerror, age_error),
        )
        @test read(age_conflict_source) == age_conflict_bytes
        @test read(age_conflict_destination, String) == "preserve age conflict"

        conflicting_suffix = joinpath(directory, "conflicting.opf")
        @test_throws "output_format=:mtg conflicts" migrate_plant(
            source,
            conflicting_suffix;
            output_format=:mtg,
        )

        future = build_initial_topology()
        future.scene[:SchemaVersion] = "9.0"
        future_path = joinpath(directory, "future.mtg")
        write_mtg(future_path, future.scene)
        rejected_destination = joinpath(directory, "future-migrated.mtg")
        @test_throws "future AMAPSim MTG schema" migrate_plant(
            future_path,
            rejected_destination,
        )
        @test !ispath(rejected_destination)

        geometric = build_initial_topology(
            internode_length=0.2,
            internode_width=0.02,
        )
        build_geometry!(geometric)
        opf_source = joinpath(directory, "geometric-source.opf")
        opf_destination = joinpath(directory, "geometric-current.opf")
        write_plant(opf_source, geometric)
        opf_source_bytes = read(opf_source)
        @test migrate_plant(opf_source, opf_destination) ==
              abspath(opf_destination)
        @test read(opf_source) == opf_source_bytes
        opf_source_round_trip = read_plant(opf_source)
        opf_destination_round_trip = read_plant(opf_destination)
        @test topology_signature(opf_destination_round_trip) ==
              topology_signature(opf_source_round_trip)
        source_internode = only(
            node for node in traverse(opf_source_round_trip, identity)
            if symbol(node) == :Internode
        )
        destination_internode = only(
            node for node in traverse(opf_destination_round_trip, identity)
            if symbol(node) == :Internode
        )
        @test PlantGeom.has_geometry(source_internode) &&
              PlantGeom.has_geometry(destination_internode)
        geometry_bounds(node) = (
            PlantGeom.xmin(node),
            PlantGeom.xmax(node),
            PlantGeom.ymin(node),
            PlantGeom.ymax(node),
            PlantGeom.zmin(node),
            PlantGeom.zmax(node),
        )
        @test collect(geometry_bounds(destination_internode)) ≈
              collect(geometry_bounds(source_internode)) atol = 1.0e-12

        unbuilt = build_initial_topology(
            internode_length=0.2,
            internode_width=0.02,
        )
        unbuilt_source = joinpath(directory, "unbuilt.mtg")
        unbuilt_opf = joinpath(directory, "unbuilt.opf")
        write_plant(unbuilt_source, unbuilt)
        @test_throws "plant migration is format-preserving" migrate_plant(
            unbuilt_source,
            unbuilt_opf,
        )
        @test !ispath(unbuilt_opf)
    end
end

@testitem "Legacy native MTG normalization is explicit and botanical" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology()
    legacy_site = topology.phytomer
    topology.scene[:SchemaVersion] = "0.1"
    for scope in (
        topology.axis,
        topology.growth_unit,
        topology.growth_cycle,
        topology.zone,
    )
        scope[:LegacyTestCount] = scope[:DevelopmentSiteCount]
        delete!(node_attributes(scope), :DevelopmentSiteCount)
    end
    topology.axis[:PhysiologicalAge] = topology.axis[:InitialPhysiologicalAge]
    topology.bud[:PhysiologicalAge] = topology.bud[:CurrentPhysiologicalAge]
    delete!(node_attributes(topology.axis), :InitialPhysiologicalAge)
    delete!(node_attributes(topology.bud), :CurrentPhysiologicalAge)
    MultiScaleTreeGraph.symbol!(legacy_site, :TestSite)
    for name in (
        :AxisPhytomerIndex,
        :GrowthUnitPhytomerIndex,
        :CyclePhytomerIndex,
        :ZonePhytomerIndex,
        :LegacyAxisTestIndex,
        :LegacyGrowthUnitTestIndex,
        :LegacyCycleTestIndex,
        :LegacyZoneTestIndex,
    )
        delete!(node_attributes(legacy_site), name)
    end
    legacy_site[:TestSiteIndex] = 1
    legacy_site[:GrowthUnitTestIndex] = 1
    legacy_site[:CycleTestIndex] = 1
    legacy_site[:AxisTestIndex] = 1
    legacy_site[:RealizedInternode] = true
    legacy_lateral_axis = AMAPSim._amapsim_node(
        legacy_site,
        :+,
        :Axis,
        1,
        AMAPSIM_MTG_SCALES.axis;
        attributes=(
            LegacyTestCount=0,
            PhytomerCount=0,
            PhysiologicalAge=1,
            BranchingType="immediate",
            LateralProductionIndex=1,
            WhorlSlot=1,
            WhorlSize=1,
        ),
    )
    legacy_lateral_axis[:InitializationBearerID] = node_id(legacy_lateral_axis)
    failed_site = AMAPSim._amapsim_node(
        topology.zone,
        :/,
        :TestSite,
        2,
        AMAPSIM_MTG_SCALES.test_site;
        attributes=(
            TestSiteIndex=2,
            GrowthUnitTestIndex=2,
            CycleTestIndex=2,
            AxisTestIndex=2,
            RealizedInternode=false,
            BranchingState="undifferentiated",
        ),
    )
    MultiScaleTreeGraph.reparent!(topology.bud, failed_site)

    mktempdir() do directory
        legacy_path = joinpath(directory, "legacy.mtg")
        write_mtg(legacy_path, topology.scene)
        @test_throws ArgumentError read_plant(legacy_path)

        normalized = read_plant(legacy_path; normalize_legacy=true)
        @test normalized[:SchemaVersion] == "0.3"
        @test normalized[:NormalizedFromSchemaVersion] == "0.1"
        @test !any(
            node -> symbol(node) in (:TestSite, :Metamer),
            traverse(normalized, identity),
        )
        phytomer = only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Phytomer
        )
        @test node_id(phytomer) == node_id(legacy_site)
        @test phytomer[:LegacyAxisTestIndex] == 1
        @test phytomer[:AxisPhytomerIndex] == 1
        @test parent(only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Internode
        )) === phytomer
        @test parent(only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Bud
        )) === phytomer
        axis = only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Axis && symbol(parent(node)) == :Plant
        )
        @test axis[:DevelopmentSiteCount] == 2
        @test axis[:PhytomerCount] == 1
        @test axis[:InitialPhysiologicalAge] == 1
        @test get(node_attributes(axis), :LegacyTestCount, nothing) === nothing
        @test get(node_attributes(axis), :PhysiologicalAge, nothing) === nothing
        lateral_axis = only(
            node for node in traverse(normalized, identity)
            if symbol(node) == :Axis && parent(node) === phytomer
        )
        @test parent(lateral_axis) === phytomer
        @test lateral_axis[:BearerPhytomerID] == node_id(phytomer)
        @test lateral_axis[:BearerAxisID] == node_id(axis)
        @test lateral_axis[:BearerAxisPhytomerIndex] ==
              phytomer[:AxisPhytomerIndex]
        @test lateral_axis[:BearerAxisInternodeIndex] ==
              phytomer[:AxisInternodeIndex]
        @test lateral_axis[:BearerInternodeID] == node_id(only(
            child for child in children(phytomer) if symbol(child) == :Internode
        ))
        @test lateral_axis[:InitialPhysiologicalAge] == 1
        @test get(node_attributes(lateral_axis), :PhysiologicalAge, nothing) === nothing

        canonical_path = joinpath(directory, "normalized.mtg")
        @test write_plant(canonical_path, normalized) == abspath(canonical_path)
        round_tripped = read_plant(canonical_path)
        topology_shape(root) = begin
            nodes = collect(traverse(root, identity))
            positions = Dict(node_id(node) => position for
                             (position, node) in enumerate(nodes))
            [(
                parent_position=isnothing(parent(node)) ?
                                nothing : positions[node_id(parent(node))],
                link=link(node),
                symbol=symbol(node),
                index=index(node),
                scale=scale(node),
            ) for node in nodes]
        end
        @test topology_shape(round_tripped) == topology_shape(normalized)
    end
end

@testitem "Metamer is import-only and future schemas are rejected" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    alias_topology = build_initial_topology()
    MultiScaleTreeGraph.symbol!(alias_topology.phytomer, :Metamer)
    future_topology = build_initial_topology()
    future_topology.scene[:SchemaVersion] = "9.0"

    mktempdir() do directory
        alias_path = joinpath(directory, "metamer.mtg")
        write_mtg(alias_path, alias_topology.scene)
        normalized = read_plant(alias_path)
        @test normalized[:SchemaVersion] == "0.3"
        @test normalized[:NormalizedMetamerAlias] === true
        @test count(
            node -> symbol(node) == :Phytomer,
            traverse(normalized, identity),
        ) == 1
        @test !any(
            node -> symbol(node) == :Metamer,
            traverse(normalized, identity),
        )

        future_path = joinpath(directory, "future.mtg")
        write_mtg(future_path, future_topology.scene)
        error = try
            read_plant(future_path)
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError &&
              occursin("future AMAPSim MTG schema", sprint(showerror, error))
    end
end

@testitem "Canonical modular levels may be skipped but never reordered" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    direct = build_initial_topology()
    MultiScaleTreeGraph.reparent!(direct.phytomer, direct.axis)
    for empty_scope in (
        direct.growth_unit,
        direct.growth_cycle,
        direct.zone,
    )
        empty_scope[:DevelopmentSiteCount] = 0
        empty_scope[:PhytomerCount] = 0
    end

    mktempdir() do directory
        direct_path = joinpath(directory, "direct-axis.mtg")
        write_plant(direct_path, direct)
        restored = read_plant(direct_path)
        phytomer = only(
            node for node in traverse(restored, identity)
            if symbol(node) == :Phytomer
        )
        @test symbol(parent(phytomer)) == :Axis
        build_geometry!(restored)

        direct_lateral = build_initial_topology()
        bearer_phytomer = direct_lateral.phytomer
        bearer_internode = direct_lateral.internode
        lateral_axis = AMAPSim._amapsim_node(
            bearer_phytomer,
            :+,
            :Axis,
            1,
            AMAPSIM_MTG_SCALES.axis;
            attributes=(
                DevelopmentSiteCount=1,
                PhytomerCount=1,
                InitialPhysiologicalAge=1,
                BranchingType="immediate",
                LateralProductionIndex=1,
                WhorlSlot=1,
                WhorlSize=1,
                BearerPhytomerID=node_id(bearer_phytomer),
                BearerAxisID=node_id(direct_lateral.axis),
                BearerAxisPhytomerIndex=bearer_phytomer[:AxisPhytomerIndex],
                BearerAxisInternodeIndex=bearer_phytomer[:AxisInternodeIndex],
                BearerInternodeID=node_id(bearer_internode),
            ),
        )
        lateral_axis[:InitializationBearerID] = node_id(lateral_axis)
        lateral_phytomer = AMAPSim._amapsim_node(
            lateral_axis,
            :/,
            :Phytomer,
            1,
            AMAPSIM_MTG_SCALES.phytomer;
            attributes=(
                AxisPhytomerIndex=1,
                GrowthUnitPhytomerIndex=1,
                CyclePhytomerIndex=1,
                ZonePhytomerIndex=1,
                AxisInternodeIndex=1,
                GrowthUnitInternodeIndex=1,
                CycleInternodeIndex=1,
                LegacyAxisTestIndex=1,
                LegacyGrowthUnitTestIndex=1,
                LegacyCycleTestIndex=1,
                LegacyZoneTestIndex=1,
                BranchingState="undifferentiated",
            ),
        )
        AMAPSim._amapsim_node(
            lateral_phytomer,
            :/,
            :Internode,
            1,
            AMAPSIM_MTG_SCALES.organ;
            attributes=(
                OrganIndex=1,
                RuntimeScaffold=false,
                Length=0.1,
                Width=0.01,
            ),
        )
        direct_lateral_path = joinpath(directory, "direct-lateral-axis.mtg")
        write_plant(direct_lateral_path, direct_lateral)
        restored_lateral = read_plant(direct_lateral_path)
        restored_axis = MultiScaleTreeGraph.get_node(
            restored_lateral,
            node_id(lateral_axis),
        )
        restored_phytomer = MultiScaleTreeGraph.get_node(
            restored_lateral,
            node_id(lateral_phytomer),
        )
        @test parent(restored_phytomer) === restored_axis
        @test restored_axis[:PhytomerCount] == 1

        invalid = build_initial_topology()
        AMAPSim._amapsim_node(
            invalid.zone,
            :/,
            :GrowthUnit,
            2,
            AMAPSIM_MTG_SCALES.growth_unit;
            attributes=(DevelopmentSiteCount=0, PhytomerCount=0),
        )
        @test_throws ArgumentError write_plant(
            joinpath(directory, "reordered.mtg"),
            invalid,
        )

        scaffold_phytomer = build_initial_topology()
        scaffold_phytomer.internode[:RuntimeScaffold] = true
        @test_throws ArgumentError write_plant(
            joinpath(directory, "fake-scaffold-phytomer.mtg"),
            scaffold_phytomer,
        )

        noncanonical_types = build_initial_topology()
        noncanonical_types.phytomer[:AxisPhytomerIndex] = 1.0
        @test_throws ArgumentError write_plant(
            joinpath(directory, "float-rank.mtg"),
            noncanonical_types,
        )
        noncanonical_scaffold = build_initial_topology()
        noncanonical_scaffold.internode[:RuntimeScaffold] = "false"
        @test_throws ArgumentError write_plant(
            joinpath(directory, "string-scaffold.mtg"),
            noncanonical_scaffold,
        )
        duplicate_scaffold = build_initial_topology(runtime_scaffold=true)
        AMAPSim._amapsim_node(
            duplicate_scaffold.zone,
            :/,
            :Internode,
            2,
            AMAPSIM_MTG_SCALES.organ;
            attributes=(OrganIndex=1, RuntimeScaffold=true),
        )
        @test_throws ArgumentError write_plant(
            joinpath(directory, "duplicate-scaffold.mtg"),
            duplicate_scaffold,
        )
        legacy_attribute = build_initial_topology()
        legacy_attribute.phytomer[:TestSiteIndex] = 1
        @test_throws ArgumentError write_plant(
            joinpath(directory, "legacy-attribute.mtg"),
            legacy_attribute,
        )
        mismatched_rank = build_initial_topology()
        mismatched_rank.phytomer[:AxisInternodeIndex] = 2
        @test_throws ArgumentError write_plant(
            joinpath(directory, "mismatched-rank.mtg"),
            mismatched_rank,
        )
    end
end

@testitem "Canonical historical ranks are monotonic but may contain holes" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    topology = build_initial_topology()
    second_phytomer = AMAPSim._amapsim_node(
        topology.zone,
        :/,
        :Phytomer,
        2,
        AMAPSIM_MTG_SCALES.phytomer;
        attributes=(
            AxisPhytomerIndex=2,
            GrowthUnitPhytomerIndex=2,
            CyclePhytomerIndex=2,
            ZonePhytomerIndex=2,
            AxisInternodeIndex=2,
            GrowthUnitInternodeIndex=2,
            CycleInternodeIndex=2,
            LegacyAxisTestIndex=3,
            LegacyGrowthUnitTestIndex=3,
            LegacyCycleTestIndex=3,
            LegacyZoneTestIndex=3,
            BranchingState="undifferentiated",
        ),
    )
    AMAPSim._amapsim_node(
        second_phytomer,
        :/,
        :Internode,
        1,
        AMAPSIM_MTG_SCALES.organ;
        attributes=(OrganIndex=1, RuntimeScaffold=false),
    )
    for scope in (
        topology.axis,
        topology.growth_unit,
        topology.growth_cycle,
        topology.zone,
    )
        scope[:DevelopmentSiteCount] = 3
        scope[:PhytomerCount] = 2
    end

    mktempdir() do directory
        with_hole = joinpath(directory, "historical-hole.mtg")
        @test write_plant(with_hole, topology) == abspath(with_hole)

        function assert_exact_rejection(filename, expected_error)
            destination = joinpath(directory, filename)
            sentinel = "preserve $filename"
            write(destination, sentinel)
            error = try
                write_plant(destination, topology; overwrite=true)
                nothing
            catch caught
                caught
            end
            @test error isa ArgumentError
            @test sprint(showerror, error) == "ArgumentError: $expected_error"
            @test read(destination, String) == sentinel
        end

        topology.phytomer[:AxisPhytomerIndex] = 1.0
        assert_exact_rejection(
            "noninteger-rank.mtg",
            "canonical Phytomer $(node_id(topology.phytomer)) " *
            "AxisPhytomerIndex must be stored as an integer in canonical schema v0.3",
        )
        topology.phytomer[:AxisPhytomerIndex] = 1

        second_phytomer[:AxisPhytomerIndex] = 3
        second_phytomer[:AxisInternodeIndex] = 3
        assert_exact_rejection(
            "noncontiguous-rank.mtg",
            "AxisPhytomerIndex values must form a contiguous one-based sequence",
        )
        second_phytomer[:AxisPhytomerIndex] = 2
        second_phytomer[:AxisInternodeIndex] = 2

        second_phytomer[:LegacyAxisTestIndex] = 1
        assert_exact_rejection(
            "duplicate-historical-rank.mtg",
            "Phytomers $(node_id(topology.phytomer)) and " *
            "$(node_id(second_phytomer)) duplicate LegacyAxisTestIndex=1 in " *
            "Axis $(node_id(topology.axis))",
        )
        second_phytomer[:LegacyAxisTestIndex] = 3

        topology.axis[:PhytomerCount] = 1
        assert_exact_rejection(
            "mismatched-phytomer-count.mtg",
            "Axis $(node_id(topology.axis)) PhytomerCount disagrees with its topology",
        )
        topology.axis[:PhytomerCount] = 2

        topology.axis[:DevelopmentSiteCount] = 2
        assert_exact_rejection(
            "undersized-historical-count.mtg",
            "Axis $(node_id(topology.axis)) DevelopmentSiteCount is smaller than its " *
            "phytomer legacy ranks",
        )
        topology.axis[:DevelopmentSiteCount] = 3

        topology.phytomer[:LegacyAxisTestIndex] = 3
        second_phytomer[:LegacyAxisTestIndex] = 2
        assert_exact_rejection(
            "historical-decrease.mtg",
            "LegacyAxisTestIndex must increase with AxisPhytomerIndex in Axis " *
            "$(node_id(topology.axis)); Phytomer $(node_id(topology.phytomer)) " *
            "has historical rank 3 before Phytomer $(node_id(second_phytomer)) " *
            "with rank 2",
        )
    end
end

@testitem "Canonical schema validation rejects invalid output transactionally" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph

    mktempdir() do directory
        attribute_snapshot(root) = [
            (id=node_id(node), attributes=Dict(pairs(node_attributes(node))))
            for node in traverse(root, identity)
        ]
        function assert_rejected(topology, filename, message)
            destination = joinpath(directory, filename)
            sentinel = "preserve $filename"
            write(destination, sentinel)
            signature = topology_signature(topology.scene)
            attributes = attribute_snapshot(topology.scene)
            directory_entries = sort(readdir(directory))
            error = try
                write_plant(destination, topology; overwrite=true)
                nothing
            catch caught
                caught
            end
            @test error isa ArgumentError
            @test occursin(message, sprint(showerror, error))
            @test read(destination, String) == sentinel
            @test topology_signature(topology.scene) == signature
            @test attribute_snapshot(topology.scene) == attributes
            @test sort(readdir(directory)) == directory_entries
        end

        legacy_count = build_initial_topology()
        legacy_count.axis[:LegacyTestCount] =
            legacy_count.axis[:DevelopmentSiteCount]
        assert_rejected(
            legacy_count,
            "legacy-count.mtg",
            "cannot retain LegacyTestCount in canonical schema v0.3",
        )

        missing_count = build_initial_topology()
        delete!(node_attributes(missing_count.axis), :DevelopmentSiteCount)
        assert_rejected(
            missing_count,
            "missing-development-site-count.mtg",
            "requires DevelopmentSiteCount in canonical schema v0.3",
        )

        noninteger_count = build_initial_topology()
        noninteger_count.axis[:DevelopmentSiteCount] = 1.0
        assert_rejected(
            noninteger_count,
            "noninteger-development-site-count.mtg",
            "DevelopmentSiteCount must be stored as an integer in canonical schema v0.3",
        )

        axis_alias = build_initial_topology()
        axis_alias.axis[:PhysiologicalAge] =
            axis_alias.axis[:InitialPhysiologicalAge]
        assert_rejected(
            axis_alias,
            "axis-age-alias.mtg",
            "cannot retain legacy PhysiologicalAge when InitialPhysiologicalAge is required",
        )

        bud_alias = build_initial_topology()
        bud_alias.bud[:PhysiologicalAge] =
            bud_alias.bud[:CurrentPhysiologicalAge]
        assert_rejected(
            bud_alias,
            "bud-age-alias.mtg",
            "cannot retain legacy PhysiologicalAge when CurrentPhysiologicalAge is required",
        )

        wrong_parent = build_initial_topology()
        MultiScaleTreeGraph.reparent!(wrong_parent.bud, wrong_parent.plant)
        assert_rejected(
            wrong_parent,
            "bud-parent.mtg",
            "must be a direct child of a Phytomer, Axis, or available modular container",
        )

        wrong_scale = build_initial_topology()
        setfield!(
            wrong_scale.bud,
            :MTG,
            NodeMTG(:/, :Bud, 1, AMAPSIM_MTG_SCALES.phytomer),
        )
        assert_rejected(
            wrong_scale,
            "bud-scale.mtg",
            "must be at MTG scale $(AMAPSIM_MTG_SCALES.organ)",
        )

        wrong_link = build_initial_topology()
        setfield!(
            wrong_link.bud,
            :MTG,
            NodeMTG(:+, :Bud, 1, AMAPSIM_MTG_SCALES.organ),
        )
        assert_rejected(
            wrong_link,
            "bud-link.mtg",
            "must use the / link from its container",
        )
    end
end

@testitem "High-level plant output rejects unsupported or ambiguous formats" begin
    using AMAPSim
    using AMAPSim.Modeling
    topology = build_initial_topology()
    mktempdir() do directory
        @test_throws ArgumentError write_plant(
            joinpath(directory, "plant.ops"),
            topology,
        )
        @test_throws ArgumentError write_plant(
            joinpath(directory, "plant"),
            topology,
        )
        explicit = joinpath(directory, "plant")
        @test write_plant(explicit, topology; format=:mtg) == abspath(explicit)
        @test topology_signature(read_plant(explicit; format="MTG")) ==
              topology_signature(topology.scene)
        @test_throws ArgumentError read_plant(joinpath(directory, "missing.mtg"))
    end
end

@testitem "OPF rejects geometric runtime scaffolds transactionally" begin
    using AMAPSim
    using AMAPSim.Modeling
    using PlantGeom

    developed = build_initial_topology(
        internode_length=0.2,
        internode_width=0.02,
    )
    build_geometry!(developed)
    scaffold = build_initial_topology(
        internode_length=0.2,
        internode_width=0.02,
        runtime_scaffold=true,
    )
    scaffold.internode[:geometry] = developed.internode[:geometry]
    @test PlantGeom.has_geometry(scaffold.internode)

    mktempdir() do directory
        destination = joinpath(directory, "geometric-scaffold.opf")
        sentinel = "preserve geometric scaffold destination"
        write(destination, sentinel)
        directory_entries = sort(readdir(directory))
        error = try
            write_plant(destination, scaffold; overwrite=true)
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError
        @test occursin(
            "clear their :geometry attributes and rebuild geometry",
            sprint(showerror, error),
        )
        @test read(destination, String) == sentinel
        @test sort(readdir(directory)) == directory_entries
        @test PlantGeom.has_geometry(scaffold.internode)
    end
end

@testitem "High-level OPF output embeds centimetre geometry and round-trips" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom

    topology = build_initial_topology(
        position=(1.0, 2.0, 3.0),
        internode_length=1.0,
        internode_width=0.2,
    )
    second_topology = add_initial_plant!(
        topology.scene;
        plant_index=2,
        position=(5.0, 0.0, 0.0),
        internode_length=0.5,
        internode_width=0.1,
    )
    @test_throws ArgumentError write_plant(tempname() * ".opf", topology)

    build_geometry!(topology; internode_sides=6, cap_ends=true)
    bounds_before = (
        PlantGeom.xmin(topology.internode),
        PlantGeom.xmax(topology.internode),
        PlantGeom.ymin(topology.internode),
        PlantGeom.ymax(topology.internode),
        PlantGeom.zmin(topology.internode),
        PlantGeom.zmax(topology.internode),
    )

    mktempdir() do directory
        path = joinpath(directory, "plant.opf")
        @test write_plant(path, topology) == abspath(path)
        @test isfile(path)
        @test occursin("<opf version=\"2.0\"", read(path, String))

        round_tripped = read_plant(path)
        @test round_tripped[:SchemaVersion] == "0.3"
        @test topology_signature(round_tripped) == topology_signature(topology.scene)
        plants = filter(
            node -> symbol(node) == AMAPSIM_MTG_SYMBOLS.plant,
            traverse(round_tripped, identity),
        )
        @test sort(index.(plants)) == [1, 2]
        @test !any(
            node -> symbol(node) in (:TestSite, :Metamer),
            traverse(round_tripped, identity),
        )
        internode = MultiScaleTreeGraph.get_node(
            round_tripped,
            node_id(topology.internode),
        )
        @test internode[:Length] == 1.0
        @test internode[:Width] == 0.2
        @test PlantGeom.has_geometry(internode)
        second_internode = MultiScaleTreeGraph.get_node(
            round_tripped,
            node_id(second_topology.internode),
        )
        @test second_internode[:Length] == 0.5
        @test second_internode[:Width] == 0.1
        @test PlantGeom.has_geometry(second_internode)

        bounds_after = (
            PlantGeom.xmin(internode),
            PlantGeom.xmax(internode),
            PlantGeom.ymin(internode),
            PlantGeom.ymax(internode),
            PlantGeom.zmin(internode),
            PlantGeom.zmax(internode),
        )
        @test collect(bounds_after) ≈ collect(bounds_before) atol = 1.0e-12

        @test_throws ArgumentError write_plant(path, topology)
        explicit = joinpath(directory, "explicit")
        @test write_plant(explicit, topology; format=:OPF) == abspath(explicit)
        @test topology_signature(read_plant(explicit; format="opf")) ==
              topology_signature(topology.scene)
    end
end

@testitem "OPF retains inactive native Leaves without geometry" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom

    topology = build_initial_topology(
        internode_length=0.2,
        internode_width=0.02,
    )
    leaf_topology = add_initial_plant!(
        topology.scene;
        plant_index=2,
        internode_length=0.1,
        internode_width=0.05,
    )
    inactive_leaf = leaf_topology.internode
    MultiScaleTreeGraph.symbol!(inactive_leaf, :Leaf)
    inactive_leaf[:WhorlSlot] = 2
    inactive_leaf[:OrganState] = :abscised
    inactive_leaf[:OrganKind] = :leaf
    inactive_leaf[:GeometryPrototype] = :Leaf
    inactive_leaf[:Thickness] = 0.001
    build_geometry!(topology)
    @test !AMAPSim.organ_is_active(inactive_leaf)
    @test !PlantGeom.has_geometry(inactive_leaf)

    mktempdir() do directory
        path = joinpath(directory, "inactive-leaf.opf")
        @test write_plant(path, topology) == abspath(path)
        restored = read_plant(path)
        restored_leaf = MultiScaleTreeGraph.get_node(
            restored,
            MultiScaleTreeGraph.node_id(inactive_leaf),
        )
        @test restored_leaf !== nothing
        @test MultiScaleTreeGraph.symbol(restored_leaf) == :Leaf
        @test restored_leaf[:OrganState] === :abscised
        @test !AMAPSim.organ_is_active(restored_leaf)
        @test !PlantGeom.has_geometry(restored_leaf)

        inactive_leaf[:geometry] = topology.internode[:geometry]
        sentinel = "preserve inactive geometry destination"
        write(path, sentinel)
        entries = sort(readdir(directory))
        error = try
            write_plant(path, topology; overwrite=true)
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError
        @test occursin(
            "inactive native organs with materialized geometry",
            sprint(showerror, error),
        )
        @test read(path, String) == sentinel
        @test sort(readdir(directory)) == entries
    end
end
