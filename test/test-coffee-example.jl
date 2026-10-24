@testitem "Coffee maps only its validated foliar program to native Leaf" begin
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    raw = read_parameters(PARAMETER_PATH)
    @test all(
        profile -> profile.organ_symbol === :Internode,
        raw.lateral_productions,
    )

    mapped = coffee_parameters(raw)
    @test mapped.source === raw.source
    @test mapped.initialization === raw.initialization
    @test mapped.axis === raw.axis
    @test mapped.legacy === raw.legacy
    @test mapped.lateral_productions !== raw.lateral_productions
    @test mapped.lateral_productions[1] === raw.lateral_productions[1]
    @test mapped.lateral_productions[2] === raw.lateral_productions[2]
    @test mapped.lateral_productions[3].organ_symbol === :Leaf

    raw_profile = raw.lateral_productions[COFFEE_LEAF_PRODUCTION_INDEX]
    mapped_profile = mapped.lateral_productions[COFFEE_LEAF_PRODUCTION_INDEX]
    @test mapped_profile.name == raw_profile.name == COFFEE_LEAF_PRODUCTION_NAME
    @test mapped_profile.global_parameters === raw_profile.global_parameters
    @test mapped_profile.branching_models === raw_profile.branching_models
    @test mapped_profile.zones === raw_profile.zones
    @test raw_profile.organ_symbol === :Internode

    from_path = coffee_parameters()
    @test getfield.(from_path.lateral_productions, :organ_symbol) ==
          [:Internode, :Internode, :Leaf]
    @test from_path.source.path == raw.source.path
    @test from_path.source.sha256 == raw.source.sha256
    @test mapped.source.sha256 == raw.source.sha256

    provenance = TOML.parsefile(PROVENANCE_PATH)
    mapping = only(provenance["organ_symbol_mappings"])
    @test mapping["lateral_production_index"] == COFFEE_LEAF_PRODUCTION_INDEX
    @test mapping["lateral_production_name"] == COFFEE_LEAF_PRODUCTION_NAME
    @test mapping["raw_fpa_default"] == "Internode"
    @test mapping["effective_organ_symbol"] == "Leaf"
    @test mapping["scope"] == "coffee example only"

    @test haskey(provenance, "plantgeom_rubi_comparison_targets")
    comparison_targets = provenance["plantgeom_rubi_comparison_targets"]
    @test comparison_targets["developmental_horizon"] ==
          PLANTGEOM_COMPARISON_HORIZON
    @test comparison_targets["primary_metamers"] ==
          PLANTGEOM_RUBI_TARGETS.primary_metamers
    @test occursin("horizon-8 continuation audit", comparison_targets["role"])

    summary = parameter_summary(mapped)
    length_row = only(filter(
        row -> row.name == "trunk/primary/secondary/leaf organ length",
        summary,
    ))
    @test length_row.value == "4 / 3.3 / 2.2 / 13"
    @test valueat(mapped.axis.geometry.initial_organ_length, 0.0) == 4.0
    @test valueat(mapped.axis.geometry.initial_organ_length, 1.0) == 3.3
    symbol_row = only(filter(
        row -> row.name == "effective lateral-production organ symbols",
        summary,
    ))
    @test symbol_row.value == join(
        [
            "$(production_index):$(profile.name)=$(profile.organ_symbol)" for
            (production_index, profile) in
            enumerate(mapped.lateral_productions)
        ],
        " / ",
    )
    @test symbol_row.unit == "MTG symbols"

    wrong_profiles = copy(raw.lateral_productions)
    wrong_profile = raw_profile
    wrong_profiles[COFFEE_LEAF_PRODUCTION_INDEX] =
        AMAPSim.Modeling.LateralProductionParameters(
            "Not the validated foliar production",
            wrong_profile.global_parameters,
            wrong_profile.branching_models,
            wrong_profile.zones,
        )
    wrong = AMAPSimParameters(
        raw.source,
        raw.initialization,
        raw.axis,
        wrong_profiles,
        raw.legacy,
    )
    @test_throws ArgumentError coffee_parameters(wrong)

    incompatible_profiles = copy(raw.lateral_productions)
    incompatible_profiles[COFFEE_LEAF_PRODUCTION_INDEX] =
        AMAPSim.Modeling.LateralProductionParameters(
            raw_profile.name,
            raw_profile.global_parameters,
            raw_profile.branching_models,
            raw_profile.zones;
            organ_symbol=:Flower,
        )
    incompatible = AMAPSimParameters(
        raw.source,
        raw.initialization,
        raw.axis,
        incompatible_profiles,
        raw.legacy,
    )
    @test_throws ArgumentError coffee_parameters(incompatible)
end

@testitem "Coffee source split keeps responsibilities explicit" begin
    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    run_path = joinpath(example_dir, "run.jl")
    include(run_path)

    @test COFFEE_DRIVER_PATH == run_path
    @test propertynames(COFFEE_SOURCE_PATHS) == (
        :entrypoint,
        :workflow,
        :run,
        :profile,
        :traits_geometry,
        :validation,
        :report,
    )
    source_paths = collect(values(COFFEE_SOURCE_PATHS))
    @test length(source_paths) == length(unique(abspath.(source_paths))) == 7
    @test all(isfile, source_paths)
    @test all(path -> dirname(path) == example_dir, source_paths)

    responsibilities = (
        profile=(
            "function coffee_leaf_trait_distributions(",
            "function coffee_parameters(",
        ),
        traits_geometry=(
            "function realize_coffee_variability!(",
            "function grow_coffee(",
        ),
        validation=(
            "function architecture_metrics(",
            "function validate_architecture(",
            "function validate_geometry(",
        ),
        report=(
            "function write_csv(",
            "function render_snapshot(",
            "function write_example_record(",
        ),
    )
    for (responsibility, definitions) in pairs(responsibilities)
        source = read(getproperty(COFFEE_SOURCE_PATHS, responsibility), String)
        @test !isempty(strip(source))
        @test all(definition -> occursin(definition, source), definitions)
    end

    run_source = read(COFFEE_DRIVER_PATH, String)
    include_offsets = [
        first(something(
            findfirst("include(COFFEE_SOURCE_PATHS.$name)", run_source),
            0:0,
        )) for
        name in (:profile, :traits_geometry, :validation, :report)
    ]
    @test all(>(0), include_offsets)
    @test issorted(include_offsets)
    @test occursin("function main(", run_source)
    @test !occursin("function grow_coffee(", run_source)
    @test !occursin("function validate_architecture(", run_source)
    @test !occursin("function render_snapshot(", run_source)
    @test length(readlines(COFFEE_SOURCE_PATHS.entrypoint)) == 10
end

@testitem "Coffee split main smoke records every source and artifact" begin
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    mktempdir() do directory
        result = main(smoke=true, render=true, output_dir=directory)
        record_path = joinpath(directory, "coffee-example-record.toml")
        @test result.output_dir == abspath(directory)
        @test length(result.snapshots) == 2
        @test isfile(record_path)
        @test record_path in result.artifacts

        record = TOML.parsefile(record_path)
        @test record["schema_version"] == COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION
        @test record["driver_sha256"] == file_sha256(COFFEE_DRIVER_PATH)
        @test Set(keys(record["source_files"])) ==
              Set(string.(propertynames(COFFEE_SOURCE_PATHS)))
        @test record["source_files"] == _coffee_source_file_records()

        retained_paths = filter(!=(record_path), collect(result.artifacts))
        recorded_artifacts = record["artifacts"]
        @test Set(keys(recorded_artifacts)) == Set(basename.(retained_paths))
        @test Set(basename.(result.artifacts)) == union(
            Set(keys(recorded_artifacts)),
            Set([basename(record_path)]),
        )
        @test all(retained_paths) do path
            artifact = recorded_artifacts[basename(path)]
            isfile(path) &&
                artifact["sha256"] == file_sha256(path) &&
                artifact["bytes"] == filesize(path)
        end

        svg_paths = filter(path -> endswith(path, ".svg"), retained_paths)
        @test length(svg_paths) ==
              length(result.snapshots) + length(COFFEE_FINAL_SVG_VIEWS)
        @test Set(getindex.(record["svg_renderings"], "relative_path")) ==
              Set(basename.(svg_paths))
        for path in svg_paths
            source = read(path, String)
            @test filesize(path) > 500
            @test startswith(source, "<svg ")
            @test occursin("<metadata>", source)
            @test endswith(strip(source), "</svg>")
        end

        reference_path = joinpath(directory, "coffee-reference-smoke.svg")
        @test render_plantgeom_reference(
            reference_path;
            width=180,
            height=200,
        ) == reference_path
        reference_source = read(reference_path, String)
        @test filesize(reference_path) > 500
        @test startswith(reference_source, "<svg ")
        @test occursin("<metadata>", reference_source)
        @test endswith(strip(reference_source), "</svg>")
    end
end

@testitem "Coffee SVG provenance contract is deterministic and TOML-safe" begin
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    @test COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION == 3
    @test COFFEE_SVG_DIMENSIONS == (width=820, height=900)
    @test keys(COFFEE_SVG_CAMERAS) ==
          (:stage, :front, :side, :top, :perspective)
    @test COFFEE_SVG_CAMERAS.stage == COFFEE_SVG_CAMERAS.perspective
    @test COFFEE_FINAL_SVG_VIEWS == (:front, :side, :top, :perspective)
    @test COFFEE_REFERENCE_SVG_VIEWS == (:front, :perspective)
    @test all(COFFEE_SVG_CAMERAS) do camera
        isfinite(camera.azimuth) && isfinite(camera.elevation)
    end

    package_versions = _coffee_package_versions()
    @test Set(keys(package_versions)) == Set([
        "AMAPSim",
        "Distributions",
        "MultiScaleTreeGraph",
        "PlantGeom",
        "PlantSimEngine",
        "Tables",
    ])
    @test all(version -> version isa String && !isempty(version), values(package_versions))

    environment_files = _example_environment_file_records()
    @test environment_files["Project.toml"]["relative_path"] == "Project.toml"
    @test environment_files["Project.toml"]["sha256"] ==
          file_sha256(joinpath(EXAMPLE_DIR, "Project.toml"))
    @test !isabspath(environment_files["Project.toml"]["relative_path"])
    manifest_path = joinpath(EXAMPLE_DIR, "Manifest.toml")
    if isfile(manifest_path)
        @test environment_files["Manifest.toml"]["relative_path"] ==
              "Manifest.toml"
        @test environment_files["Manifest.toml"]["sha256"] ==
              file_sha256(manifest_path)
    else
        @test !haskey(environment_files, "Manifest.toml")
    end

    leaf_mesh_source = _relative_file_record(
        COFFEE_LEAF_MESH_SOURCE_PATH,
        EXAMPLE_DIR,
    )
    @test leaf_mesh_source["relative_path"] ==
          joinpath("geometry", "coffee_leaf_reference.jl")
    @test leaf_mesh_source["sha256"] == file_sha256(COFFEE_LEAF_MESH_SOURCE_PATH)
    plantgeom_source = _relative_file_record(
        PLANTGEOM_RUBI_OPF_PATH,
        pkgdir(PlantGeom),
    )
    @test plantgeom_source["relative_path"] ==
          joinpath("test", "files", "coffee.opf")
    @test plantgeom_source["sha256"] == file_sha256(PLANTGEOM_RUBI_OPF_PATH)
    @test !isabspath(leaf_mesh_source["relative_path"])
    @test !isabspath(plantgeom_source["relative_path"])

    source_files = _coffee_source_file_records()
    @test Set(keys(source_files)) == Set(string.(propertynames(COFFEE_SOURCE_PATHS)))
    @test all(pairs(COFFEE_SOURCE_PATHS)) do (name, path)
        record = source_files[string(name)]
        record["relative_path"] == relpath(path, EXAMPLE_DIR) &&
            record["sha256"] == file_sha256(path)
    end

    lateral_productions = _effective_lateral_production_records(coffee_parameters())
    @test getindex.(lateral_productions, "lateral_production_index") == [1, 2, 3]
    @test getindex.(lateral_productions, "organ_symbol") ==
          ["Internode", "Internode", "Leaf"]
    @test lateral_productions[3]["name"] == COFFEE_LEAF_PRODUCTION_NAME

    mktempdir() do directory
        first_svg = joinpath(directory, "a-stage.svg")
        second_svg = joinpath(directory, "b-reference.svg")
        write(first_svg, "<svg width=\"820\" height=\"900\"></svg>\n")
        write(second_svg, "<svg width=\"820\" height=\"900\"></svg>\n")
        stage = _svg_rendering_descriptor(
            first_svg;
            seed=CANONICAL_SEED,
            horizon=FINAL_HORIZON,
            renderer=COFFEE_SVG_RENDERERS.snapshot,
            camera_name=:stage,
            camera=COFFEE_SVG_CAMERAS.stage,
            source="minimal AMAPSim snapshot fixture",
        )
        reference = _svg_rendering_descriptor(
            second_svg;
            seed=nothing,
            horizon=nothing,
            renderer=COFFEE_SVG_RENDERERS.plantgeom_reference,
            camera_name=:front,
            camera=COFFEE_SVG_CAMERAS.front,
            source="minimal static PlantGeom fixture",
        )
        svg_records = _svg_rendering_records(
            [reference, stage],
            [second_svg, first_svg],
            directory,
        )
        @test getindex.(svg_records, "relative_path") ==
              ["a-stage.svg", "b-reference.svg"]
        @test svg_records[1]["seed"] == string(CANONICAL_SEED)
        @test svg_records[1]["horizon"] == string(FINAL_HORIZON)
        @test svg_records[2]["seed"] == "not_applicable"
        @test svg_records[2]["horizon"] == "not_applicable"
        @test svg_records[1]["renderer"] == COFFEE_SVG_RENDERERS.snapshot
        @test svg_records[1]["camera"] == Dict(
            "name" => "stage",
            "azimuth_radians" => COFFEE_SVG_CAMERAS.stage.azimuth,
            "elevation_radians" => COFFEE_SVG_CAMERAS.stage.elevation,
        )
        @test svg_records[1]["dimensions"] == Dict(
            "width_px" => 820,
            "height_px" => 900,
        )
        @test svg_records[1]["sha256"] == file_sha256(first_svg)
        @test all(record -> !isabspath(record["relative_path"]), svg_records)
        @test all(record -> record["format"] == "SVG vector", svg_records)
        @test_throws ArgumentError _svg_rendering_records(
            [stage],
            [first_svg, second_svg],
            directory,
        )
        @test_throws ArgumentError _svg_rendering_records(
            [stage, stage],
            [first_svg],
            directory,
        )

        minimal_record = Dict(
            "schema_version" => COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION,
            "driver_sha256" => file_sha256(COFFEE_DRIVER_PATH),
            "source_files" => source_files,
            "effective_lateral_productions" => lateral_productions,
            "environment" => Dict(
                "package_versions" => package_versions,
                "project_files" => environment_files,
            ),
            "leaf_reference_mesh" => Dict("source" => leaf_mesh_source),
            "plantgeom_coffee_opf" => plantgeom_source,
            "svg_renderings" => svg_records,
        )
        first_io = IOBuffer()
        TOML.print(first_io, minimal_record; sorted=true)
        first_serialization = String(take!(first_io))
        second_io = IOBuffer()
        TOML.print(second_io, minimal_record; sorted=true)
        second_serialization = String(take!(second_io))
        @test first_serialization == second_serialization
        parsed = TOML.parse(first_serialization)
        @test parsed["schema_version"] == COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION
        @test parsed["svg_renderings"][1]["relative_path"] == "a-stage.svg"
        @test parsed["effective_lateral_productions"][3]["organ_symbol"] == "Leaf"
    end
end

@testitem "Coffee foliar events emit native Leaves without changing H1 scheduling" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using Random: rand

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    raw_parameters = read_parameters(PARAMETER_PATH)
    direct_parameters = coffee_parameters(raw_parameters)
    raw = generate_plant(raw_parameters; stage=1, seed=CANONICAL_SEED)
    direct = generate_plant(direct_parameters; stage=1, seed=CANONICAL_SEED)

    raw_axes = _coffee_leaf_program_axes(raw)
    direct_axes = _coffee_leaf_program_axes(direct)
    @test length(raw_axes) == length(direct_axes) == 20
    @test getindex.(raw_axes, :WhorlSlot) == getindex.(direct_axes, :WhorlSlot)
    @test all(axis -> axis[:WhorlSlot] in (1, 2), direct_axes)
    @test all(axis -> axis[:WhorlSize] == 2, direct_axes)

    raw_products = reduce(vcat, _axis_internodes.(raw_axes); init=Any[])
    direct_leaves = _coffee_leaves(direct)
    pending_axes = count(isempty ∘ _coffee_axis_direct_leaf_products, direct_axes)
    # Nature-2 birth is anchored to the bearer after the PAR-3 C++ parity fix;
    # even the last foliar programs have dispatched by the H1 boundary.
    @test length(raw_products) == length(direct_leaves) == 20
    @test all(axis -> length(_coffee_axis_direct_leaf_products(axis)) == 1, direct_axes)
    @test pending_axes == 0
    # Raw products follow axis-ID order; the Leaf helper promises product-ID
    # order. Legacy sibling dispatch reverses product allocation within pairs,
    # so compare exact product identities on each bearer axis instead.
    raw_products_by_axis = Dict(
        node_id(axis) => node_id.(_axis_internodes(axis)) for axis in raw_axes
    )
    direct_products_by_axis = Dict(
        node_id(axis) => node_id.(_coffee_axis_direct_leaf_products(axis)) for axis in direct_axes
    )
    @test raw_products_by_axis == direct_products_by_axis
    @test issorted(node_id.(direct_leaves))
    @test all(isempty ∘ _axis_internodes, direct_axes)

    direct_axis_by_id = Dict(node_id(axis) => axis for axis in direct_axes)
    for leaf in direct_leaves
        axis = _owning_axis(leaf)
        @test axis === direct_axis_by_id[node_id(axis)]
        @test parent(leaf) !== nothing && symbol(parent(leaf)) == :Phytomer
        @test link(leaf) == :/
        @test scale(leaf) == AMAPSim.AMAPSIM_MTG_SCALES.organ
        @test index(leaf) == leaf[:OrganIndex] == 1
        @test leaf[:LateralProductionIndex] == COFFEE_LEAF_PRODUCTION_INDEX
        @test leaf[:WhorlSlot] == axis[:WhorlSlot]
        @test leaf[:WhorlSize] == axis[:WhorlSize] == 2
        @test leaf[:BirthTime] == axis[:BirthTime]
        @test leaf[:EmissionTime] == parent(leaf)[:BirthTime]
    end

    direct_objects = model_objects(direct.model; scale=:Leaf)
    @test length(direct_objects) == 20
    @test Set(source_node(direct.model, object) for object in direct_objects) ==
          Set(direct_leaves)
    @test all(direct_objects) do object
        node = source_node(direct.model, object)
        model_status(direct.model, object) === object.status &&
            !haskey(node_attributes(node), :plantsimengine_status)
    end

    raw_status = model_status(raw.model, raw.topology.plant)
    direct_status = model_status(direct.model, direct.topology.plant)
    @test rand(copy(direct_status.rng)) == rand(copy(raw_status.rng))
    @test collect(values(direct_status.event_queue.events)) ==
          collect(values(raw_status.event_queue.events))
    @test length(direct_status.event_trace) == length(raw_status.event_trace)
    for (raw_trace, direct_trace) in
        zip(raw_status.event_trace, direct_status.event_trace)
        @test propertynames(direct_trace) == propertynames(raw_trace)
        for name in propertynames(raw_trace)
            name in (:organ_symbol, :internode_id) && continue
            @test isequal(getfield(direct_trace, name), getfield(raw_trace, name))
        end
    end

    trait_names = getfield.(COFFEE_LEAF_TRAIT_DISTRIBUTIONS, :attribute)
    traits_before_failed_projection = [
        Tuple(get(_attributes(axis), name, nothing) for name in trait_names) for
        axis in direct_axes
    ]
    direct_leaf_program_view = _coffee_leaf_program_view(direct)
    # The compatibility Internode has the same raw MTG id as the native Leaf,
    # but belongs to another model and must therefore fail identity lookup.
    foreign_product = last(raw_products)
    invalid_realized = copy(direct_leaf_program_view.realized)
    invalid_realized[end] = (
        axis=last(invalid_realized).axis,
        leaf=foreign_product,
    )
    scene_version_before_failed_projection =
        PlantGeom.scene_version(direct.topology.scene)
    @test_throws ArgumentError _realize_coffee_variability!(
        direct,
        COFFEE_LEAF_TRAIT_DISTRIBUTIONS,
        (
            axes=direct_leaf_program_view.axes,
            realized=invalid_realized,
            leaves=direct_leaf_program_view.leaves,
        ),
    )
    @test [
        Tuple(get(_attributes(axis), name, nothing) for name in trait_names) for
        axis in direct_axes
    ] == traits_before_failed_projection
    @test PlantGeom.scene_version(direct.topology.scene) ==
          scene_version_before_failed_projection

    realize_coffee_variability!(raw)
    realize_coffee_variability!(direct)
    for (raw_axis, direct_axis) in zip(raw_axes, direct_axes)
        @test node_id(raw_axis) == node_id(direct_axis)
        for name in trait_names
            @test isequal(raw_axis[name], direct_axis[name])
        end
        direct_products = _coffee_axis_direct_leaf_products(direct_axis)
        isempty(direct_products) && continue
        direct_leaf = only(direct_products)
        for name in trait_names
            @test isequal(direct_leaf[name], direct_axis[name])
        end
    end

    derived_dimension_names = (
        :MaturityScale,
        :LeafBladeLength,
        :EstimatedLeafAreaCm2,
        :PetioleLength,
        :Length,
        :Width,
        :Thickness,
    )
    validated_dimension_input_names = (
        :BirthTime,
        :MatureLengthScale,
        :MatureWidthScale,
        :LeafCurvatureScale,
        :LeafPitchOffset,
        :LeafRollOffset,
    )
    status_dimension_names = (:Length, :Width, :Thickness)
    function status_dimension_snapshot(status, name)
        present = hasproperty(status, name)
        return (name, present, present ? getproperty(status, name) : nothing)
    end
    function dimension_transaction_snapshot(result, leaf)
        attributes = _attributes(leaf)
        status = model_status(result.model, leaf)::PlantSimEngine.Status
        return (
            derived=Tuple(
                (
                    name,
                    haskey(attributes, name),
                    get(attributes, name, nothing),
                ) for name in derived_dimension_names
            ),
            inputs=Tuple(
                (
                    name,
                    haskey(attributes, name),
                    get(attributes, name, nothing),
                ) for name in validated_dimension_input_names
            ),
            lifespan=(
                haskey(attributes, :Lifespan),
                get(attributes, :Lifespan, nothing),
            ),
            status_type=typeof(status),
            status_properties=propertynames(status),
            status_node_id=node_id(source_node(result.model, status)),
            status_dimensions=Tuple(
                status_dimension_snapshot(status, name) for
                name in status_dimension_names
            ),
        )
    end

    model_revision_before = PlantSimEngine.Advanced.model_revision(direct.model)
    binding_cache_before = direct.model.binding_cache
    leaf_identities = copy(direct_leaves)
    status_identities = model_status.(Ref(direct.model), direct_leaves)
    status_node_identities = source_node.(Ref(direct.model), status_identities)
    status_property_names = propertynames.(status_identities)
    @test !PlantSimEngine.Advanced.bindings_dirty(direct.model)

    # Both failures are placed on the final Leaf after making an earlier Leaf
    # stale. The validation pass must reject the complete batch before changing
    # any derived MTG value, concrete Status value, or scene version.
    first_leaf = first(direct_leaves)
    first_leaf[:MaturityScale] = -1.0
    first_status = first(status_identities)
    @test first_status.Length isa Float64
    first_status.Length = -1.0
    last_leaf = last(direct_leaves)
    last_attributes = _attributes(last_leaf)
    invalid_leaves = copy(direct_leaves)
    invalid_leaves[end] = foreign_product
    before_failed_status = dimension_transaction_snapshot.(Ref(direct), direct_leaves)
    scene_version_before_failed_status =
        PlantGeom.scene_version(direct.topology.scene)
    @test_throws ArgumentError _apply_leaf_dimensions!(direct, 1, invalid_leaves)
    @test isequal(
        dimension_transaction_snapshot.(Ref(direct), direct_leaves),
        before_failed_status,
    )
    @test PlantGeom.scene_version(direct.topology.scene) ==
          scene_version_before_failed_status
    valid_roll_offset = last_attributes[:LeafRollOffset]
    for invalid_roll_offset in (true, missing)
        last_attributes[:LeafRollOffset] = invalid_roll_offset
        before_failed_numeric =
            dimension_transaction_snapshot.(Ref(direct), direct_leaves)
        scene_version_before_failed_numeric =
            PlantGeom.scene_version(direct.topology.scene)
        @test_throws ArgumentError apply_leaf_dimensions!(direct, 1)
        @test isequal(
            dimension_transaction_snapshot.(Ref(direct), direct_leaves),
            before_failed_numeric,
        )
        @test PlantGeom.scene_version(direct.topology.scene) ==
              scene_version_before_failed_numeric
        last_attributes[:LeafRollOffset] = valid_roll_offset
    end

    sampled_traits_before_dimensions = [
        Tuple(get(_attributes(leaf), name, nothing) for name in trait_names) for
        leaf in direct_leaves
    ]
    birth_times_before_dimensions = getindex.(direct_leaves, :BirthTime)
    scene_version_before_dimensions = PlantGeom.scene_version(direct.topology.scene)
    apply_leaf_dimensions!(direct, 1)
    @test PlantGeom.scene_version(direct.topology.scene) ==
          scene_version_before_dimensions + 1
    after_first_dimensions =
        dimension_transaction_snapshot.(Ref(direct), direct_leaves)
    @test isequal(
        [
            Tuple(get(_attributes(leaf), name, nothing) for name in trait_names) for
            leaf in direct_leaves
        ],
        sampled_traits_before_dimensions,
    )
    @test isequal(
        getindex.(direct_leaves, :BirthTime),
        birth_times_before_dimensions,
    )

    scene_version_before_second_dimensions =
        PlantGeom.scene_version(direct.topology.scene)
    apply_leaf_dimensions!(direct, 1)
    @test PlantGeom.scene_version(direct.topology.scene) ==
          scene_version_before_second_dimensions
    @test isequal(
        dimension_transaction_snapshot.(Ref(direct), direct_leaves),
        after_first_dimensions,
    )

    # Synchronizing an already-declared Status field is not an MTG geometry
    # change and must not invalidate the scene cache.
    first_status.Length = -1.0
    derived_before_status_sync = [
        snapshot.derived for snapshot in
        dimension_transaction_snapshot.(Ref(direct), direct_leaves)
    ]
    scene_version_before_status_sync =
        PlantGeom.scene_version(direct.topology.scene)
    apply_leaf_dimensions!(direct, 1)
    @test first_status.Length == first_leaf[:Length]
    @test [
        snapshot.derived for snapshot in
        dimension_transaction_snapshot.(Ref(direct), direct_leaves)
    ] == derived_before_status_sync
    @test PlantGeom.scene_version(direct.topology.scene) ==
          scene_version_before_status_sync

    update_coffee_leaf_states!(direct, 1)
    apply_coffee_secondary_growth!(direct)
    @test PlantSimEngine.Advanced.model_revision(direct.model) ==
          model_revision_before
    @test direct.model.binding_cache === binding_cache_before
    @test !PlantSimEngine.Advanced.bindings_dirty(direct.model)
    current_leaves = _coffee_leaves(direct)
    @test length(current_leaves) == length(leaf_identities)
    @test all(eachindex(current_leaves)) do index
        current_leaves[index] === leaf_identities[index] &&
            model_status(direct.model, current_leaves[index]) ===
            status_identities[index] &&
            status_node_identities[index] === leaf_identities[index] &&
            propertynames(status_identities[index]) ==
            status_property_names[index]
    end
    @test all(direct_leaves) do leaf
        status = model_status(direct.model, leaf)
        @test status.Length == leaf[:Length]
        @test status.Width == leaf[:Width]
        @test status.Thickness == leaf[:Thickness]
        @test !hasproperty(status, :Lifespan)
        @test !hasproperty(status, :OrganState)
        true
    end

    reconstruct_coffee_geometry!(
        direct;
        parameters=direct_parameters,
        seed=CANONICAL_SEED,
    )
    @test all(direct_leaves) do leaf
        leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh &&
            leaf[:OrganKind] === :leaf &&
            leaf[:GeometryPrototype] === :Leaf &&
            leaf[:SourceNodeID] == node_id(leaf)
    end
    direct_leaf_rows = filter(
        row -> row.organ_symbol === :Leaf,
        geometry_table(direct),
    )
    @test length(direct_leaf_rows) == length(direct_leaves)
    @test all(row -> row.organ_kind === :leaf && row.organ_index == 1, direct_leaf_rows)
end

@testitem "Coffee H3 uses direct native Leaf products" begin
    using MultiScaleTreeGraph
    using PlantSimEngine

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    snapshot = grow_coffee(FINAL_HORIZON; reconstruct_geometry=false)
    result = snapshot.result
    profile = _coffee_leaf_profile(result)
    leaf_program_view = _coffee_leaf_program_view(result)
    leaf_program_axes = leaf_program_view.axes
    leaves = leaf_program_view.leaves
    pending_axes = count(
        isempty ∘ _coffee_axis_direct_leaf_products,
        leaf_program_axes,
    )

    @test getfield.(snapshot.parameters.lateral_productions, :organ_symbol) ==
          [:Internode, :Internode, :Leaf]
    @test profile.organ_symbol === :Leaf
    node_type = typeof(result.topology.scene)
    @test eltype(leaf_program_axes) === node_type
    @test eltype(leaves) === node_type
    @test eltype(leaf_program_view.realized) === NamedTuple{
        (:axis, :leaf),
        Tuple{node_type,node_type},
    }
    @test length(leaf_program_axes) == 613
    @test length(leaves) == 613
    @test pending_axes == 0
    @test all(isempty ∘ _axis_internodes, leaf_program_axes)
    @test all(leaf_program_axes) do axis
        length(_coffee_axis_direct_leaf_products(axis)) == 1
    end
    @test all(leaves) do leaf
        axis = _owning_axis(leaf)
        parent(leaf) !== nothing &&
            symbol(parent(leaf)) == :Phytomer &&
            link(leaf) == :/ &&
            scale(leaf) == AMAPSim.AMAPSIM_MTG_SCALES.organ &&
            index(leaf) == leaf[:OrganIndex] == 1 &&
            leaf[:LateralProductionIndex] == COFFEE_LEAF_PRODUCTION_INDEX &&
            leaf[:WhorlSlot] == axis[:WhorlSlot] &&
            leaf[:WhorlSize] == axis[:WhorlSize] == 2
    end

    leaf_objects = model_objects(result.model; scale=:Leaf)
    @test length(leaf_objects) == length(leaves)
    @test Set(node_id(source_node(result.model, object)) for object in leaf_objects) ==
          Set(node_id.(leaves))
    @test all(leaf_objects) do object
        node = source_node(result.model, object)
        object.scale === :Leaf &&
            model_status(result.model, object) === object.status &&
            !haskey(node_attributes(node), :plantsimengine_status)
    end

    architecture = validate_architecture(snapshot)
    radial = secondary_growth_metrics(snapshot)
    @test architecture.leaf_program_axis_count == 613
    @test architecture.active_leaf_program_axis_count == 613
    @test architecture.pending_leaf_program_axis_count == 0
    @test architecture.native_leaf_count == 613
    @test architecture.active_leaf_count == 613
    @test architecture.abscised_leaf_count == 0
    @test all(leaves) do leaf
        status = model_status(result.model, leaf)
        leaf[:OrganState] === :active &&
            AMAPSim.organ_is_active(leaf) &&
            leaf[:EstimatedLeafAreaCm2] > 0 &&
            status.Length == leaf[:Length] &&
            status.Width == leaf[:Width] &&
            status.Thickness == leaf[:Thickness]
    end
    # Earlier Nature-2 BirthTime also changes expansion age and derived allometry.
    @test architecture.estimated_leaf_area_m2 ≈ 1.5858864465371052
    @test radial.trunk_supported_leaf_area_m2 ≈
          architecture.estimated_leaf_area_m2

    realized_axes = filter(
        axis -> !isempty(_coffee_axis_direct_leaf_products(axis)),
        leaf_program_axes,
    )
    outer_axis = first(realized_axes)
    outer_leaf = only(_coffee_axis_direct_leaf_products(outer_axis))
    nested_axis = AMAPSim._amapsim_node(
        parent(outer_leaf),
        :+,
        :Axis,
        99,
        AMAPSim.AMAPSIM_MTG_SCALES.axis,
    )
    nested_phytomer = AMAPSim._amapsim_node(
        nested_axis,
        :/,
        :Phytomer,
        1,
        AMAPSim.AMAPSIM_MTG_SCALES.phytomer,
    )
    AMAPSim._amapsim_node(
        nested_phytomer,
        :/,
        :Flower,
        1,
        AMAPSim.AMAPSIM_MTG_SCALES.organ;
        attributes=(OrganIndex=1,),
    )
    @test only(_coffee_axis_direct_leaf_products(outer_axis)) === outer_leaf
    @test_throws ArgumentError _coffee_axis_direct_leaf_products(nested_axis)

    rogue_specs = (
        (:Internode, (OrganIndex=2, OrganState=:inactive)),
        (
            :Internode,
            (OrganIndex=2, OrganState=:active, RuntimeScaffold=true),
        ),
        (:Flower, (OrganIndex=2, OrganState=:active)),
    )
    for (rogue_axis, (rogue_symbol, rogue_attributes)) in
        zip(realized_axes, rogue_specs)
        rogue_leaf = only(_coffee_axis_direct_leaf_products(rogue_axis))
        AMAPSim._amapsim_node(
            parent(rogue_leaf),
            :/,
            rogue_symbol,
            2,
            scale(rogue_leaf);
            attributes=rogue_attributes,
        )
        @test_throws ArgumentError _coffee_axis_direct_leaf_products(rogue_axis)
    end
    @test_throws ArgumentError architecture_metrics(snapshot)
    @test_throws ArgumentError validate_architecture(snapshot)
end

@testitem "Direct coffee continuation H1 to H3 matches a fresh H3" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    function normalized_axis_key(result, axis)
        attributes = _attributes(axis)
        bearer_axis_id = get(attributes, :BearerAxisID, nothing)
        bearer_axis_id === nothing && return (:root, index(axis))
        bearer_axis = get_node(result.topology.scene, Int(bearer_axis_id))
        bearer_axis === nothing && error("coffee axis has no bearer Axis")
        return (
            normalized_axis_key(result, bearer_axis),
            _coffee_integral(
                get(attributes, :LateralProductionIndex, nothing),
                "coffee axis LateralProductionIndex",
            ),
            _coffee_integral(
                get(attributes, :BearerAxisInternodeIndex, nothing),
                "coffee axis BearerAxisInternodeIndex",
            ),
            _coffee_integral(
                get(attributes, :WhorlSlot, nothing),
                "coffee axis WhorlSlot",
            ),
        )
    end

    axis_signature_names = (
        :Nature,
        :InitialPhysiologicalAge,
        :BirthTime,
        :Lifespan,
        :MatureLengthScale,
        :MatureWidthScale,
        :LeafCurvatureScale,
        :LeafPitchOffset,
        :LeafRollOffset,
        :Phyllotaxy,
        :YInsertionAngle,
        :InsertionPositionFromTip,
        :WhorlSlot,
        :WhorlSize,
    )
    function normalized_program_signatures(result)
        signatures = Dict{Any,Any}()
        for axis in _coffee_leaf_program_axes(result)
            key = normalized_axis_key(result, axis)
            haskey(signatures, key) && error("duplicate normalized coffee program key")
            products = _coffee_axis_direct_leaf_products(axis)
            signatures[key] = (
                attributes=Tuple(
                    get(_attributes(axis), name, nothing) for
                    name in axis_signature_names
                ),
                realized=!isempty(products),
            )
        end
        return signatures
    end

    leaf_signature_names = (
        :LateralProductionIndex,
        :OrganIndex,
        :BearerAxisPhytomerIndex,
        :BearerAxisInternodeIndex,
        :WhorlSlot,
        :WhorlSize,
        :PhysiologicalAge,
        :BirthTime,
        :EmissionTime,
        :Lifespan,
        :OrganState,
        :MaturityScale,
        :MatureLengthScale,
        :MatureWidthScale,
        :LeafCurvatureScale,
        :LeafPitchOffset,
        :LeafRollOffset,
        :LeafBladeLength,
        :EstimatedLeafAreaCm2,
        :PetioleLength,
        :Length,
        :Width,
        :Thickness,
        :Phyllotaxy,
        :YInsertionAngle,
        :InsertionPositionFromTip,
    )
    probe_points = (
        (0.0, 0.0, 0.0),
        (1.0, 0.0, 0.0),
        (0.0, 1.0, 0.0),
        (0.0, 0.0, 1.0),
    )
    function normalized_leaf_signatures(result)
        signatures = Dict{Any,Any}()
        for leaf in _coffee_leaves(result)
            axis = _owning_axis(leaf)
            only(_coffee_axis_direct_leaf_products(axis)) === leaf ||
                error("coffee Leaf is not its Axis developmental product")
            key = normalized_axis_key(result, axis)
            haskey(signatures, key) && error("duplicate normalized coffee Leaf key")
            geometry = leaf[:geometry]
            signatures[key] = (
                attributes=Tuple(
                    get(_attributes(leaf), name, nothing) for
                    name in leaf_signature_names
                ),
                product_index=index(leaf),
                source_is_self=leaf[:SourceNodeID] == node_id(leaf),
                geometry=Tuple(
                    Tuple(PlantGeom.apply_transformation_to_point(
                        geometry.transformation,
                        point,
                    )) for point in probe_points
                ),
            )
        end
        return signatures
    end

    continued = grow_coffee(1; reconstruct_geometry=false)
    initial_leaves = _coffee_leaves(continued.result)
    initial_ids = Dict(
        normalized_axis_key(continued.result, _owning_axis(leaf)) => node_id(leaf) for
        leaf in initial_leaves
    )
    @test length(initial_ids) == 20
    initial_model_revision = PlantSimEngine.Advanced.model_revision(
        continued.result.model,
    )
    @test !PlantSimEngine.Advanced.bindings_dirty(continued.result.model)

    AMAPSim.advance_to!(continued.result.simulation, FINAL_HORIZON)
    finalize_coffee!(continued.result, FINAL_HORIZON)
    reconstruct_coffee_geometry!(
        continued.result;
        parameters=continued.parameters,
        seed=continued.seed,
    )
    continued_snapshot = (;
        continued...,
        horizon=Float64(FINAL_HORIZON),
    )

    fresh = grow_coffee(FINAL_HORIZON)
    continued_axes = _coffee_leaf_program_axes(continued.result)
    continued_leaves = _coffee_leaves(continued.result)
    @test length(continued_axes) == 613
    @test length(continued_leaves) == 613
    @test count(isempty ∘ _coffee_axis_direct_leaf_products, continued_axes) == 0
    @test all(isempty ∘ _axis_internodes, continued_axes)
    @test PlantSimEngine.Advanced.model_revision(continued.result.model) >
          initial_model_revision
    @test !PlantSimEngine.Advanced.bindings_dirty(continued.result.model)
    @test length(model_objects(continued.result.model; scale=:Leaf)) == 613
    @test all(initial_ids) do (key, leaf_id)
        current_leaf = only(
            _coffee_axis_direct_leaf_products(axis) for
            axis in continued_axes if normalized_axis_key(continued.result, axis) == key
        )
        node_id(only(current_leaf)) == leaf_id
    end
    @test normalized_program_signatures(continued.result) ==
          normalized_program_signatures(fresh.result)
    @test normalized_leaf_signatures(continued.result) ==
          normalized_leaf_signatures(fresh.result)
    @test isequal(
        architecture_metrics(continued_snapshot),
        architecture_metrics(fresh),
    )
    @test model_status(
        continued.result.model,
        continued.result.topology.plant,
    ).event_trace == model_status(
        fresh.result.model,
        fresh.result.topology.plant,
    ).event_trace
end

@testitem "Coffee direct Leaf OPF round-trip preserves native ownership" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    snapshot = grow_coffee(1)
    source_leaves = Dict(
        node_id(leaf) => leaf for leaf in _coffee_leaves(snapshot.result)
    )
    comparison_names = (
        :LateralProductionIndex,
        :WhorlSlot,
        :WhorlSize,
        :BearerPhytomerID,
        :BearerAxisID,
        :BearerAxisPhytomerIndex,
        :BearerAxisInternodeIndex,
        :BearerInternodeID,
        :BirthTime,
        :EmissionTime,
        :PhysiologicalAge,
    )
    probe_points = (
        (0.0, 0.0, 0.0),
        (1.0, 0.0, 0.0),
        (0.0, 1.0, 0.0),
        (0.0, 0.0, 1.0),
    )

    mktempdir() do directory
        opf_path = joinpath(directory, "coffee-direct-leaves.opf")
        @test write_plant(opf_path, snapshot.result) == abspath(opf_path)
        restored = read_plant(opf_path)
        restored_nodes = traverse(restored, identity)
        restored_leaves = filter(node -> symbol(node) == :Leaf, restored_nodes)

        @test length(restored_leaves) == length(source_leaves) == 20
        @test Set(node_id.(restored_leaves)) == Set(keys(source_leaves))
        @test all(
            node -> !haskey(_attributes(node), :plantsimengine_status),
            restored_nodes,
        )
        @test all(
            leaf -> model_status(snapshot.result.model, leaf) isa PlantSimEngine.Status,
            values(source_leaves),
        )
        @test all(restored_leaves) do leaf
            source_leaf = source_leaves[node_id(leaf)]
            attributes = _attributes(leaf)
            source_attributes = _attributes(source_leaf)
            axis = _owning_axis(leaf)
            source_axis = _owning_axis(source_leaf)
            geometry = leaf[:geometry]
            source_geometry = source_leaf[:geometry]
            geometry_matches = all(probe_points) do point
                isapprox(
                    collect(PlantGeom.apply_transformation_to_point(
                        geometry.transformation,
                        point,
                    )),
                    collect(PlantGeom.apply_transformation_to_point(
                        source_geometry.transformation,
                        point,
                    ));
                    atol=1.0e-12,
                    rtol=1.0e-12,
                )
            end
            parent(leaf) !== nothing &&
                symbol(parent(leaf)) == :Phytomer &&
                link(leaf) == :/ &&
                scale(leaf) == AMAPSim.AMAPSIM_MTG_SCALES.organ &&
                index(leaf) == leaf[:OrganIndex] == 1 &&
                leaf[:LateralProductionIndex] == COFFEE_LEAF_PRODUCTION_INDEX &&
                leaf[:WhorlSlot] in (1, 2) &&
                leaf[:WhorlSlot] == axis[:WhorlSlot] &&
                leaf[:WhorlSize] == axis[:WhorlSize] == 2 &&
                node_id(axis) == node_id(source_axis) &&
                only(_coffee_axis_direct_leaf_products(axis)) === leaf &&
                all(
                    name -> isequal(attributes[name], source_attributes[name]),
                    comparison_names,
                ) &&
                PlantGeom.has_geometry(leaf) &&
                attributes[:OrganState] isa Symbol &&
                attributes[:OrganKind] === :leaf &&
                attributes[:GeometryPrototype] === :Leaf &&
                AMAPSim.organ_is_active(leaf) &&
                Int(attributes[:SourceNodeID]) == node_id(leaf) &&
                !PlantGeom.has_geometry(axis) &&
                get(_attributes(axis), :OrganKind, nothing) === nothing &&
                geometry_matches
        end
    end
end

@testitem "Coffee leaf orientation accepts composed geometry transformations" begin
    using LinearAlgebra
    using MultiScaleTreeGraph
    using PlantGeom
    using Random: default_rng

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    scene = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
    function fixture_leaf(slot, transformation)
        axis = Node(
            scene,
            NodeMTG(:/, :Axis, slot, AMAPSim.AMAPSIM_MTG_SCALES.axis),
            Dict{Symbol,Any}(
                :LateralProductionIndex => COFFEE_LEAF_PRODUCTION_INDEX,
                :WhorlSlot => slot,
                :WhorlSize => 2,
            ),
        )
        phytomer = Node(
            axis,
            NodeMTG(:/, :Phytomer, 1, AMAPSim.AMAPSIM_MTG_SCALES.phytomer),
            Dict{Symbol,Any}(),
        )
        return Node(
            phytomer,
            NodeMTG(:/, :Leaf, 1, AMAPSim.AMAPSIM_MTG_SCALES.organ),
            Dict{Symbol,Any}(
                :OrganIndex => 1,
                :OrganState => :active,
                :LeafPitchOffset => 0.15,
                :LeafRollOffset => -0.2,
                :geometry => PlantGeom.Geometry(
                    ref_mesh=COFFEE_LEAF_PROTOTYPE.ref_mesh,
                    transformation=transformation,
                    dUp=0.8,
                    dDwn=0.6,
                ),
            ),
        )
    end
    matrix_of(leaf) = PlantGeom.get_transformation_matrix(
        leaf[:geometry].transformation;
        coordinate_scale=1.0,
    )

    composed_leaf = fixture_leaf(
        1,
        PlantGeom.AffineMap(diagm([2.0, 3.0, 4.0]), [0.3, -0.2, 0.5]),
    )
    PlantGeom.transform_mesh!(
        composed_leaf,
        PlantGeom.pose(rotate=(y=25.0, z=35.0), at=(1.5, -0.7, 2.0), deg=true),
    )
    # Public transform composition creates the wrapper that has no `.linear`.
    @test !hasproperty(composed_leaf[:geometry].transformation, :linear)
    before = matrix_of(composed_leaf)
    affine_leaf = fixture_leaf(2, PlantGeom.AffineMap(before[1:3, 1:3], before[1:3, 4]))
    @test _geometry_direction(composed_leaf) ≈ _geometry_direction(affine_leaf)
    result = (; parameters=coffee_parameters(), topology=(; scene))
    node_ids = node_id.(traverse(scene, identity))
    rng_before = copy(default_rng())

    @test orient_leaf_laminae!(result) === result

    @test copy(default_rng()) == rng_before
    @test node_id.(traverse(scene, identity)) == node_ids
    @test matrix_of(composed_leaf) ≈ matrix_of(affine_leaf)
    for leaf in (composed_leaf, affine_leaf)
        geometry = leaf[:geometry]
        after = matrix_of(leaf)
        @test after[1:3, 4] ≈ before[1:3, 4] atol=1.0e-12
        @test [norm(after[1:3, index]) for index in 1:3] ≈
              [norm(before[1:3, index]) for index in 1:3] atol=1.0e-12
        @test geometry.ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh
        @test geometry.dUp == 0.8
        @test geometry.dDwn == 0.6
        @test after[3, 3] / norm(after[1:3, 3]) >= -1.0e-10
        @test leaf[:DorsiventralRollApplied]
        @test _geometry_direction(leaf) ≈ after[1:3, 1] / norm(after[1:3, 1])
    end
end

@testitem "Standalone coffee example preserves architecture and shared leaf geometry" begin
    using MultiScaleTreeGraph
    using PlantGeom
    using PlantSimEngine
    using TOML

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    @test DEVELOPMENTAL_HORIZONS == (1, 2, 3)
    @test COFFEE_LEAF_PRODUCTION_INDEX == 3
    @test COFFEE_LEAF_PRODUCTION_NAME == "Opposite leaf pairs"
    @test PLANTGEOM_COMPARISON_HORIZON == 5
    @test CONTINUATION_AUDIT_HORIZON == 8
    @test ENSEMBLE_SEEDS == collect(2026:2045)

    parameters = read_parameters(PARAMETER_PATH)
    @test length(parameters.lateral_productions) == 3
    @test parameters.lateral_productions[1].name == "Primary branch pairs"
    @test parameters.lateral_productions[2].name == "Secondary proleptic branches"
    @test parameters.lateral_productions[3].name == "Opposite leaf pairs"
    for zone in parameters.lateral_productions[1].zones
        @test valueat(zone.branching.immediate_initial_probability, 0.0, 6.0) == 1.0
        @test valueat(
            zone.branching.immediate_unbranched_state_probability,
            0.0,
            6.0,
        ) == 0.0
        @test valueat(
            zone.branching.immediate_branched_state_probability,
            0.0,
            6.0,
        ) == 1.0
    end
    for zone in parameters.lateral_productions[2].zones
        @test valueat(zone.branching.immediate_initial_probability, 1.0, 1.0) == 0.0
        @test valueat(
            zone.branching.immediate_unbranched_state_probability,
            1.0,
            1.0,
        ) == 1.0
        @test valueat(
            zone.branching.immediate_branched_state_probability,
            1.0,
            1.0,
        ) == 0.0
    end
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 1.0) == 0
    @test valueat(parameters.axis.growth.test_dormancy_trial_count, 2.0) == -2
    @test valueat(parameters.axis.growth.test_dormancy_probability, 2.0) == 0.65
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 0.0) == 1
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 1.0) == 64
    @test valueat(parameters.axis.topology.maximum_growth_unit_count, 2.0) == 64
    @test valueat(parameters.axis.growth.maximum_test_count, 0.0) == 160
    @test valueat(parameters.axis.growth.maximum_test_count, 1.0) == 3
    @test valueat(parameters.axis.growth.maximum_test_count, 2.0) == 3
    @test COFFEE_PIPE_MODEL.demand_attribute == :EstimatedLeafAreaCm2
    @test COFFEE_PIPE_MODEL.demand_scale == 1.0e-4
    @test COFFEE_PIPE_MODEL.area_coefficient ≈ 2.400041799384522
    @test COFFEE_PIPE_MODEL.demand_exponent ≈ 0.8250499944422907
    @test getfield.(coffee_leaf_trait_distributions(), :attribute) == [
        :MatureLengthScale,
        :MatureWidthScale,
        :LeafCurvatureScale,
        :LeafPitchOffset,
        :LeafRollOffset,
        :Lifespan,
    ]
    @test getfield.(coffee_axis_posture_distributions(), :attribute) == [
        :PostureInsertionAngle,
        :TropicUpturnAngle,
    ]
    @test only(coffee_primary_pair_distributions()).attributes == (
        :PairOppositionResidual,
        :PairCentrePhyllotaxy,
        :Phyllotaxy,
    )
    @test isapprox(
        valueat(parameters.axis.geometry.initial_organ_insertion_angle, 1.0),
        deg2rad(50.0);
        atol=1.0e-6,
    )
    @test isapprox(
        valueat(parameters.axis.geometry.initial_organ_insertion_angle, 2.0),
        deg2rad(60.0);
        atol=1.0e-6,
    )

    output = IOBuffer()
    AMAPSim._write_legacy_parameters(output, parameters)
    round_tripped = read_parameters(
        IOBuffer(String(take!(output)));
        source="coffee-roundtrip.fpa",
    )
    @test round_tripped.initialization == parameters.initialization
    @test getfield.(round_tripped.lateral_productions, :name) ==
          getfield.(parameters.lateral_productions, :name)

    provenance = TOML.parsefile(PROVENANCE_PATH)
    @test provenance["calibration_status"] ==
    "thesis-backed S3 structural target; not a calibrated phenology or crop model"
    @test provenance["rubi_irrigated_s3_targets"]["sample_size"] == 10
    @test RUBI_S3_TARGETS.primary_metamers == (mean=242.4, se=10.1)
    @test RUBI_S3_95_CI_MULTIPLIER ≈ 2.2621571628540993
    @test length(provenance["parameters"]) >= 25
    @test all(
        entry -> lowercase(entry["evidence_class"]) != "calibrated",
        provenance["parameters"],
    )

    snapshot = grow_coffee()
    architecture = validate_architecture(snapshot)
    geometry = validate_geometry(snapshot; check_idempotence=true)
    radial = secondary_growth_metrics(snapshot)
    posture = posture_metrics(snapshot)

    @test architecture.trunk_internode_count == 24
    @test architecture.primary_branch_count == 29
    @test architecture.primary_branch_metamer_count == 255
    @test architecture.primary_branch_pair_count == 12
    @test architecture.primary_metamer_curve_rmse ≈ 0.6322810374705445
    @test architecture.secondary_branch_count == 11
    @test architecture.initiated_secondary_axis_count == 20
    @test architecture.undeveloped_secondary_axis_count == 9
    @test architecture.pending_secondary_bud_count == 5
    @test architecture.dormant_secondary_bud_count == 4
    @test architecture.sampled_secondary_dormancy_count == 15
    @test architecture.mean_secondary_dormancy_test_delay ≈ 1.0666666666666667
    @test architecture.maximum_secondary_dormancy_test_delay == 2
    @test architecture.secondary_branch_metamer_count == 32
    @test architecture.leaf_axis_count == 613
    @test architecture.active_leaf_axis_count == 613
    @test architecture.leaf_program_axis_count == 613
    @test architecture.active_leaf_program_axis_count == 613
    @test architecture.pending_leaf_program_axis_count == 0
    @test architecture.native_leaf_count == 613
    @test architecture.active_leaf_count == 613
    @test architecture.abscised_leaf_count == 0
    @test architecture.developed_leaf_count == 613
    @test architecture.abscised_leaf_axis_count == 0
    @test architecture.leaves_on_secondary_branches_count > 0
    @test architecture.estimated_leaf_area_m2 ≈ 1.5858864465371052
    @test architecture.basal_primary_branch_growth_unit_count == 6
    @test architecture.apical_primary_branch_growth_unit_count == 0
    @test architecture.basal_primary_branch_internode_count == 18
    @test architecture.apical_primary_branch_internode_count == 0
    @test architecture.maximum_primary_growth_unit_metamer_count == 3
    @test architecture.primary_birth_chronology_consistent
    @test architecture.primary_birth_matches_emission_event
    @test architecture.primary_shared_time_per_test
    @test radial.trunk_basal_diameter_cm ≈ 2.297950226523088
    @test radial.trunk_basal_area_cm2 ≈ 4.147354097987811
    @test radial.trunk_supported_leaf_area_m2 ≈ architecture.estimated_leaf_area_m2
    @test radial.trunk_basal_diameter_cm > radial.trunk_apical_diameter_cm
    @test radial.allometry_applied
    @test radial.taper_consistent
    @test posture.posture_applied
    @test 45.0 <= posture.primary_insertion_angle_degrees_median <= 60.0
    @test 2.0 <= posture.primary_upturn_degrees_median <= 12.0
    @test 55.0 <= posture.secondary_insertion_angle_degrees_median <= 65.0
    @test 0.0 <= posture.secondary_upturn_degrees_median <= 4.0
    @test -20.0 <= posture.leaf_elevation_degrees_median <= 0.0
    # Post-PAR-4 frames, reproduced with Julia 1.12.1 and 1.13.1; tolerance unchanged.
    @test geometry.height_cm ≈ 96.46132840239626
    @test 90.0 <= geometry.height_cm <= 110.0
    @test 80.0 <= geometry.crown_width_x_cm <= 120.0
    @test 80.0 <= geometry.crown_width_y_cm <= 125.0

    leaf_program_axes = sort(
        _coffee_leaf_program_axes(snapshot.result);
        by=MultiScaleTreeGraph.node_id,
    )
    leaf_nodes = _coffee_leaves(snapshot.result)
    leaf_objects = PlantSimEngine.model_objects(snapshot.result.model; scale=:Leaf)
    leaf_object_by_id = Dict(
        MultiScaleTreeGraph.node_id(
            PlantSimEngine.source_node(snapshot.result.model, object),
        ) => object for
        object in leaf_objects
    )
    @test length(leaf_program_axes) == 613
    @test length(leaf_nodes) == architecture.developed_leaf_count
    @test length(leaf_objects) == length(leaf_nodes)
    @test count(
        isempty ∘ _coffee_axis_direct_leaf_products,
        leaf_program_axes,
    ) == 0
    @test all(leaf_program_axes) do axis
        attributes = _attributes(axis)
        attributes[:LateralProductionIndex] == COFFEE_LEAF_PRODUCTION_INDEX &&
            attributes[:Nature] == 2 &&
            haskey(attributes, :MatureLengthScale) &&
            haskey(attributes, :MatureWidthScale) &&
            haskey(attributes, :LeafCurvatureScale) &&
            haskey(attributes, :LeafPitchOffset) &&
            haskey(attributes, :LeafRollOffset) &&
            haskey(attributes, :Lifespan) &&
            get(attributes, :OrganState, nothing) === nothing &&
            get(attributes, :geometry, nothing) === nothing &&
            get(attributes, :OrganKind, nothing) === nothing
    end
    axis_only_attributes = (
        :State,
        :Nature,
        :Order,
        :ReiterationOrder,
        :AxisCategory,
        :InitialPhysiologicalAge,
        :BranchingType,
        :InitializationBearerID,
        :PhytomerCount,
        :DevelopmentSiteCount,
    )
    @test all(leaf_nodes) do leaf
        attributes = _attributes(leaf)
        axis = _owning_axis(leaf)
        phytomer = MultiScaleTreeGraph.parent(leaf)
        axis !== nothing && phytomer !== nothing &&
            MultiScaleTreeGraph.symbol(axis) == :Axis &&
            axis[:Nature] == 2 &&
            axis[:LateralProductionIndex] == COFFEE_LEAF_PRODUCTION_INDEX &&
            only(_coffee_axis_direct_leaf_products(axis)) === leaf &&
            MultiScaleTreeGraph.symbol(phytomer) == :Phytomer &&
            MultiScaleTreeGraph.link(leaf) == :/ &&
            MultiScaleTreeGraph.scale(leaf) == AMAPSim.AMAPSIM_MTG_SCALES.organ &&
            MultiScaleTreeGraph.index(leaf) == leaf[:OrganIndex] == 1 &&
            leaf[:LateralProductionIndex] == COFFEE_LEAF_PRODUCTION_INDEX &&
            leaf[:WhorlSlot] == axis[:WhorlSlot] &&
            leaf[:WhorlSlot] in (1, 2) &&
            leaf[:WhorlSize] == axis[:WhorlSize] == 2 &&
            leaf[:PhysiologicalAge] == 4 &&
            leaf[:BirthTime] == axis[:BirthTime] &&
            leaf[:EmissionTime] == phytomer[:BirthTime] &&
            model_status(snapshot.result.model, leaf) ===
                leaf_object_by_id[MultiScaleTreeGraph.node_id(leaf)].status &&
            source_node(
                snapshot.result.model,
                leaf_object_by_id[MultiScaleTreeGraph.node_id(leaf)],
            ) === leaf &&
            all(name -> get(attributes, name, nothing) === nothing, axis_only_attributes)
    end
    @test allunique(MultiScaleTreeGraph.node_id.(_owning_axis.(leaf_nodes)))
    @test all(isempty ∘ _axis_internodes, leaf_program_axes)
    @test all(
        leaf -> leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh,
        leaf_nodes,
    )
    @test all(leaf -> leaf[:DorsiventralRollApplied], leaf_nodes)
    @test all(leaf -> leaf[:EstimatedLeafAreaCm2] > 0, leaf_nodes)
    geometry_rows = geometry_table(snapshot.result)
    leaf_geometry_rows = filter(row -> row.organ_symbol == :Leaf, geometry_rows)
    @test length(leaf_geometry_rows) == length(leaf_nodes)
    @test Set(getfield.(leaf_geometry_rows, :organ_id)) ==
          Set(MultiScaleTreeGraph.node_id.(leaf_nodes))
    @test all(row -> isnothing(row.internode_id), leaf_geometry_rows)
    @test all(row -> isnothing(row.axis_internode_index), leaf_geometry_rows)
    @test all(row -> row.organ_index == 1, leaf_geometry_rows)
    @test all(leaf_nodes) do leaf
        leaf[:SourceNodeID] == MultiScaleTreeGraph.node_id(leaf)
    end

    secondary_axes = _secondary_branch_axes(snapshot.result)
    @test count(axis -> !isempty(_axis_internodes(axis)), secondary_axes) ==
          architecture.secondary_branch_count
    @test all(axis -> axis[:BranchingType] == "delayed_type_1", secondary_axes)
    @test all(axis -> axis[:InitialPhysiologicalAge] == 3, secondary_axes)
    @test all(
        axis -> get(_attributes(axis), :PhysiologicalAge, nothing) === nothing,
        secondary_axes,
    )
    secondary_states = _axis_apical_bud_state.(Ref(snapshot.result), secondary_axes)
    sampled_dormancies = filter(
        !isnothing,
        getfield.(secondary_states, :initial_dormancy),
    )
    @test any(dormancy -> dormancy.test_delay > 0, sampled_dormancies)
    @test all(dormancy -> !dormancy.dead, sampled_dormancies)
    @test length(PlantGeom.GeometryBasics.coordinates(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )) == 319
    @test length(PlantGeom.GeometryBasics.faces(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )) == 560

    paired_primaries = filter(
        group -> length(group) == 2,
        collect(values(_group_axes_by_bearer(_primary_branch_axes(snapshot.result)))),
    )
    @test !isempty(paired_primaries)
    @test all(paired_primaries) do pair
        residuals = getindex.(pair, :PairOppositionResidual)
        centres = getindex.(pair, :PairCentrePhyllotaxy)
        isapprox(residuals[1], residuals[2]; atol=1.0e-12) &&
            abs(residuals[1]) <= deg2rad(5.0) + 1.0e-12 &&
            isapprox(_angle_distance(centres[1], centres[2]), 0.0; atol=1.0e-12)
    end
    pair_attributes = (
        :PairOppositionResidual,
        :PairCentrePhyllotaxy,
        :Phyllotaxy,
    )
    realized_paired_primaries = filter(paired_primaries) do pair
        all(axis -> !isempty(_axis_internodes(axis)), pair)
    end
    @test !isempty(realized_paired_primaries)
    pair_realizations_before = Dict(
        MultiScaleTreeGraph.node_id(axis) => (
            axis=Tuple(axis[attribute] for attribute in pair_attributes),
            first_internode=Tuple(
                first(_axis_internodes(axis))[attribute] for attribute in pair_attributes
            ),
        ) for pair in realized_paired_primaries for axis in pair
    )
    realize_coffee_variability!(snapshot.result)
    @test all(axis for pair in realized_paired_primaries for axis in pair) do axis
        before = pair_realizations_before[MultiScaleTreeGraph.node_id(axis)]
        before.axis == Tuple(axis[attribute] for attribute in pair_attributes) &&
            before.first_internode == Tuple(
                first(_axis_internodes(axis))[attribute] for attribute in pair_attributes
            )
    end

    reference = plantgeom_reference_metrics()
    @test reference.trunk_internode_count == 40
    @test reference.primary_branch_count == 66
    @test reference.primary_branch_metamer_count == 1182
    @test reference.secondary_branch_count == 91
    @test reference.secondary_branch_metamer_count == 631
    @test reference.woody_metamer_count == 1853
    @test reference.developed_leaf_count == 2179
    @test reference.trunk_basal_diameter_cm == 4.1765
    @test reference.trunk_apical_diameter_cm == 0.5
    @test reference.height_cm ≈ 160.4674272008375
    @test reference.primary_insertion_angle_degrees_median ≈ 50.00000201648625
    @test reference.primary_upturn_degrees_median ≈ 6.612363253194744
    @test reference.secondary_insertion_angle_degrees_median ≈ 60.000001483182665
    @test reference.secondary_upturn_degrees_median ≈ 1.0772166245796777
    @test reference.leaf_elevation_degrees_median ≈ -10.668429046521448

    comparison_snapshot = grow_coffee(
        PLANTGEOM_COMPARISON_HORIZON;
        reconstruct_geometry=false,
    )
    comparison = validate_plantgeom_comparison(comparison_snapshot)
    @test comparison.trunk_internode_count == 40
    @test comparison.primary_branch_count == 55
    @test comparison.primary_branch_metamer_count == 936
    @test comparison.secondary_branch_count == 52
    @test comparison.secondary_branch_metamer_count == 380
    @test comparison.woody_metamer_count == 1356
    @test comparison.developed_leaf_count == 2598
    comparison_radial = secondary_growth_metrics(comparison_snapshot)
    @test comparison_radial.trunk_basal_diameter_cm ≈ 4.3854525866226
    @test isapprox(
        comparison_radial.trunk_basal_diameter_cm,
        reference.trunk_basal_diameter_cm;
        rtol=0.05,
    )
    @test comparison_radial.taper_consistent

    continuation_snapshot = grow_coffee(
        CONTINUATION_AUDIT_HORIZON;
        reconstruct_geometry=false,
    )
    continuation = validate_continuing_architecture(
        continuation_snapshot,
        comparison_snapshot,
    )
    @test continuation.trunk_internode_count == 64
    @test continuation.primary_branch_count == 91
    @test continuation.primary_branch_metamer_count == 2789
    @test continuation.secondary_branch_count == 200
    @test continuation.secondary_branch_metamer_count == 2354
    @test continuation.woody_metamer_count == 5207
    @test continuation.basal_primary_branch_growth_unit_count == 20
    @test secondary_growth_metrics(continuation_snapshot).trunk_basal_diameter_cm >
          comparison_radial.trunk_basal_diameter_cm

    horizon_nine = architecture_metrics(grow_coffee(9; reconstruct_geometry=false))
    @test horizon_nine.trunk_internode_count > continuation.trunk_internode_count
    @test horizon_nine.primary_branch_metamer_count >
          continuation.primary_branch_metamer_count
    @test horizon_nine.secondary_branch_metamer_count >
          continuation.secondary_branch_metamer_count

    ensemble = ensemble_summary()
    @test length(ensemble) == length(ENSEMBLE_SEEDS)
    @test all(getfield.(ensemble, :passed))
    @test sum(getfield.(ensemble, :primary_branch_count)) / length(ensemble) ≈ 28.3
    @test sum(getfield.(ensemble, :developed_leaf_count)) / length(ensemble) ≈ 614.5

    include(joinpath(example_dir, "workflow.jl"))
    scientific_workflow = CoffeeScientificWorkflow.default_coffee_workflow()
    rubi_evaluation = first(scientific_workflow.evaluations)
    rubi_observation = first(scientific_workflow.observations)
    rubi_result = CoffeeScientificWorkflow._evaluate_rubi_ensemble(
        (; snapshot, ensemble),
        (rubi_s3=rubi_observation.values,),
        rubi_evaluation.criteria,
    )
    @test rubi_result["ensemble_size"] == length(ENSEMBLE_SEEDS)
    @test rubi_result["ensemble_means"]["primary_branch_count"] ≈ 28.3

    replay = grow_coffee()
    @test architecture_metrics(replay) == architecture
    @test isequal(
        Tables.rowtable(event_table(replay.result)),
        Tables.rowtable(event_table(snapshot.result)),
    )
    @test Tables.rowtable(geometry_table(replay.result)) ==
          Tables.rowtable(geometry_table(snapshot.result))
end

@testitem "Coffee primary-pair variability is idempotent" begin
    using AMAPSim
    using Distributions
    using MultiScaleTreeGraph

    example_dir = normpath(joinpath(@__DIR__, "..", "examples", "coffee"))
    include(joinpath(example_dir, "run.jl"))

    initial_slot_one = 0.4
    axes = [
        Node(
            NodeMTG(:+, :Axis, slot, 2),
            Dict{Symbol,Any}(
                :BearerInternodeID => 17,
                :WhorlSlot => slot,
                :Phyllotaxy => mod(initial_slot_one + (slot - 1) * π, 2π),
            ),
        ) for slot in 1:2
    ]
    rules = coffee_primary_pair_distributions(
        opposition_residual=Uniform(0.02, 0.03),
    )
    realize() = AMAPSim.realize_grouped_attributes!(
        axes,
        rules;
        seed=2026,
        stream=:coffee_primary_pairs,
        overwrite=true,
    )

    realize()
    first_realization = Tuple((
        residual=axis[:PairOppositionResidual],
        centre=axis[:PairCentrePhyllotaxy],
        phyllotaxy=axis[:Phyllotaxy],
    ) for axis in axes)
    realize()
    second_realization = Tuple((
        residual=axis[:PairOppositionResidual],
        centre=axis[:PairCentrePhyllotaxy],
        phyllotaxy=axis[:Phyllotaxy],
    ) for axis in axes)

    @test second_realization == first_realization
    @test first_realization[1].centre == first_realization[2].centre
    @test isapprox(
        first_realization[1].centre,
        mod(initial_slot_one + π / 2, 2π);
        atol=1.0e-15,
    )
    @test isapprox(
        mod(
            first_realization[2].phyllotaxy - first_realization[1].phyllotaxy,
            2π,
        ),
        π + first_realization[1].residual;
        atol=1.0e-15,
    )

    axes[2][:PairCentrePhyllotaxy] += 0.1
    corrupted_before = Tuple(
        Dict{Symbol,Any}(pairs(node_attributes(axis))) for axis in axes
    )
    @test_throws ArgumentError realize()
    @test Tuple(
        Dict{Symbol,Any}(pairs(node_attributes(axis))) for axis in axes
    ) == corrupted_before
end
