using AMAPSim
using AMAPSim.Modeling: valueat
using LinearAlgebra
using MultiScaleTreeGraph
using PlantGeom
using Random
using SHA
using TOML
using Tables

include(joinpath(@__DIR__, "geometry", "coffee_leaf_reference.jl"))

const EXAMPLE_DIR = @__DIR__
const REPOSITORY_ROOT = normpath(joinpath(EXAMPLE_DIR, "..", ".."))
const PARAMETER_PATH = joinpath(EXAMPLE_DIR, "input", "coffee_demo.fpa")
const PROVENANCE_PATH = joinpath(EXAMPLE_DIR, "input", "parameter_provenance.toml")
const DEFAULT_OUTPUT_DIR = joinpath(EXAMPLE_DIR, "output")

const CANONICAL_SEED = 2026
const DEVELOPMENTAL_HORIZONS = (1, 2, 3)
const FINAL_HORIZON = last(DEVELOPMENTAL_HORIZONS)
const ENSEMBLE_SEEDS = collect(CANONICAL_SEED:(CANONICAL_SEED + 19))
const LEAF_EXPANSION_HORIZON = 1.0

function _load_csv()
    Base.find_package("CSV") === nothing && error(
        "CSV is required to write the example outputs; use examples/coffee/Project.toml.",
    )
    @eval import CSV
    return nothing
end

function _load_render_backend()
    Base.find_package("CairoMakie") === nothing && error(
        "CairoMakie is required to render the example; use examples/coffee/Project.toml.",
    )
    @eval using CairoMakie
    return nothing
end

_attributes(node) = MultiScaleTreeGraph.node_attributes(node)

function _owning_axis(node)
    current = MultiScaleTreeGraph.parent(node)
    while current !== nothing && MultiScaleTreeGraph.symbol(current) != :Axis
        current = MultiScaleTreeGraph.parent(current)
    end
    return current
end

function _developed_internodes(root)
    return filter(MultiScaleTreeGraph.traverse(root, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Internode || return false
        return get(_attributes(node), :RuntimeScaffold, false) !== true
    end
end

function _axis_internodes(axis)
    return filter(_developed_internodes(axis)) do node
        _owning_axis(node) === axis
    end
end

function _axes(result)
    return filter(MultiScaleTreeGraph.traverse(result.topology.scene, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Axis
    end
end

function _leaf_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :Nature, nothing) == 2
    end
end

function _branch_axes(result)
    return filter(_axes(result)) do axis
        get(_attributes(axis), :LateralProductionIndex, nothing) == 1
    end
end

function apply_leaf_dimensions!(result, horizon::Real)
    for axis in _leaf_axes(result)
        birth_time = get(_attributes(axis), :BirthTime, 0.0)
        birth_time isa Real || throw(ArgumentError("leaf BirthTime must be real"))
        maturity = clamp(
            (Float64(horizon) - Float64(birth_time)) / LEAF_EXPANSION_HORIZON,
            0.35,
            1.0,
        )
        for leaf in _axis_internodes(axis)
            leaf[:OrganKind] = :leaf
            leaf[:MaturityScale] = maturity
            leaf[:LeafBladeLength] = COFFEE_LEAF_BLADE_LENGTH_CM * maturity
            leaf[:PetioleLength] =
                (COFFEE_LEAF_TOTAL_LENGTH_CM - COFFEE_LEAF_BLADE_LENGTH_CM) *
                maturity
            leaf[:Length] = COFFEE_LEAF_TOTAL_LENGTH_CM * maturity
            leaf[:Width] = COFFEE_LEAF_WIDTH_CM * (0.55 + 0.45 * maturity)
            leaf[:Thickness] = COFFEE_LEAF_CURVATURE_DEPTH_CM
        end
    end
    return result
end

function grow_coffee(
    horizon::Real=FINAL_HORIZON;
    seed::Integer=CANONICAL_SEED,
    reconstruct_geometry::Bool=true,
)
    parameters = read_parameters(PARAMETER_PATH)
    result = generate_plant(parameters; stage=horizon, seed)
    apply_leaf_dimensions!(result, horizon)
    if reconstruct_geometry
        build_geometry!(
            result;
            parameters,
            rng=Xoshiro(seed),
            internode_sides=8,
            cap_ends=true,
            organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
        )
    end
    return (; horizon=Float64(horizon), seed=Int(seed), parameters, result)
end

function architecture_metrics(snapshot)
    result = snapshot.result
    branches = _branch_axes(result)
    leaves = _leaf_axes(result)
    trunk = result.topology.axis
    branch_bearers = sort(Int[
        get(_attributes(axis), :BearerAxisInternodeIndex, 0) for axis in branches
    ])
    pair_counts = Dict{Int,Int}()
    for bearer in branch_bearers
        pair_counts[bearer] = get(pair_counts, bearer, 0) + 1
    end
    leaf_internode_count = sum(length(_axis_internodes(axis)) for axis in leaves; init=0)
    return (
        seed=snapshot.seed,
        horizon=snapshot.horizon,
        trunk_internode_count=length(_axis_internodes(trunk)),
        primary_branch_count=length(branches),
        primary_branch_pair_count=count(==(2), values(pair_counts)),
        first_primary_branch_rank=isempty(branch_bearers) ? missing : first(branch_bearers),
        last_primary_branch_rank=isempty(branch_bearers) ? missing : last(branch_bearers),
        leaf_axis_count=length(leaves),
        developed_leaf_count=leaf_internode_count,
        total_axis_count=length(_axes(result)),
        developed_internode_count=length(_developed_internodes(result.topology.scene)),
    )
end

function _mesh_area(mesh)
    coordinates = PlantGeom.GeometryBasics.coordinates(mesh)
    faces = PlantGeom.GeometryBasics.faces(mesh)
    return sum(faces; init=0.0) do face
        a = coordinates[face[1]]
        b = coordinates[face[2]]
        c = coordinates[face[3]]
        0.5 * norm(cross(b - a, c - a))
    end
end

function geometry_metrics(snapshot)
    rows = geometry_table(snapshot.result)
    leaf_rows = filter(row -> row.organ_kind == :leaf, rows)
    wood_rows = filter(row -> row.organ_kind == :wood, rows)
    merged_mesh, _ = PlantGeom.build_merged_mesh_with_map(snapshot.result.topology.plant)
    coordinates = PlantGeom.GeometryBasics.coordinates(merged_mesh)
    faces = PlantGeom.GeometryBasics.faces(merged_mesh)
    bounds = (
        xmin=minimum(point[1] for point in coordinates),
        xmax=maximum(point[1] for point in coordinates),
        ymin=minimum(point[2] for point in coordinates),
        ymax=maximum(point[2] for point in coordinates),
        zmin=minimum(point[3] for point in coordinates),
        zmax=maximum(point[3] for point in coordinates),
    )
    return (
        seed=snapshot.seed,
        horizon=snapshot.horizon,
        organ_count=length(rows),
        wood_count=length(wood_rows),
        leaf_count=length(leaf_rows),
        vertex_count=length(coordinates),
        triangle_count=length(faces),
        surface_area_cm2=_mesh_area(merged_mesh),
        height_cm=bounds.zmax - bounds.zmin,
        crown_width_x_cm=bounds.xmax - bounds.xmin,
        crown_width_y_cm=bounds.ymax - bounds.ymin,
        bounds...,
    )
end

function validate_architecture(snapshot)
    metrics = architecture_metrics(snapshot)
    snapshot.horizon == FINAL_HORIZON || return metrics
    metrics.trunk_internode_count == 24 || error("Expected 24 trunk internodes.")
    metrics.primary_branch_count == 16 || error("Expected eight primary branch pairs.")
    metrics.primary_branch_pair_count == 8 || error("Every primary branch rank must retain both slots.")
    metrics.first_primary_branch_rank == 7 || error("Primary branching must begin at trunk rank 7.")
    metrics.last_primary_branch_rank == 14 || error("Primary branching must end at trunk rank 14.")
    380 <= metrics.developed_leaf_count <= 450 || error("Final leaf count left the declared envelope.")

    all(_leaf_axes(snapshot.result)) do axis
        isempty(filter(MultiScaleTreeGraph.traverse(axis, identity)) do node
            node !== axis && MultiScaleTreeGraph.symbol(node) == :Axis
        end) && length(_axis_internodes(axis)) == 1
    end || error("Nature-2 leaf axes must be one-organ, non-branching axes.")

    all(_branch_axes(snapshot.result)) do axis
        attributes = _attributes(axis)
        get(attributes, :PhysiologicalAge, nothing) == 2 &&
            get(attributes, :Order, nothing) == 1
    end || error("Primary branches must be PA2 axes of branching order 1.")
    return metrics
end

function validate_geometry(snapshot; check_idempotence::Bool=false)
    rows = geometry_table(snapshot.result)
    all(rows) do row
        row.geometric_length > 0 && all(isfinite, (
            row.base_x,
            row.base_y,
            row.base_z,
            row.tip_x,
            row.tip_y,
            row.tip_z,
            row.geometric_length,
        ))
    end || error("All realized organs must have finite positive geometry.")

    leaves = reduce(vcat, _axis_internodes.(_leaf_axes(snapshot.result)); init=Any[])
    all(leaf -> leaf[:geometry] isa PlantGeom.Geometry, leaves) ||
        error("Every leaf must use reference-mesh geometry.")
    all(leaf -> leaf[:geometry].ref_mesh === COFFEE_LEAF_PROTOTYPE.ref_mesh, leaves) ||
        error("All leaves must share the canonical reference mesh.")
    all(leaf -> 4.5 <= leaf[:Length] <= COFFEE_LEAF_TOTAL_LENGTH_CM, leaves) ||
        error("Leaf lengths left the configured maturity envelope.")
    all(leaf -> 2.5 <= leaf[:Width] <= COFFEE_LEAF_WIDTH_CM, leaves) ||
        error("Leaf widths left the configured maturity envelope.")

    wood = filter(_developed_internodes(snapshot.result.topology.scene)) do node
        get(_attributes(node), :OrganKind, nothing) == :wood
    end
    all(node -> node[:geometry] isa PlantGeom.ExtrudedTubeGeometry, wood) ||
        error("Every woody organ must retain tube geometry.")

    reference_coordinates = PlantGeom.GeometryBasics.coordinates(
        COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh,
    )
    all(point -> all(isfinite, point), reference_coordinates) ||
        error("The canonical leaf mesh contains non-finite vertices.")
    _mesh_area(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh) > 0 ||
        error("The canonical leaf mesh must have positive area.")

    if check_idempotence
        nodes = _developed_internodes(snapshot.result.topology.scene)
        before = Dict(
            MultiScaleTreeGraph.node_id(node) =>
                PlantGeom.transformation_matrix4(node[:geometry].transformation) for
            node in nodes
        )
        build_geometry!(
            snapshot.result;
            rng=Xoshiro(snapshot.seed),
            internode_sides=8,
            cap_ends=true,
            organ_prototypes=Dict(:Leaf => coffee_leaf_prototype()),
        )
        for node in nodes
            after = PlantGeom.transformation_matrix4(node[:geometry].transformation)
            before[MultiScaleTreeGraph.node_id(node)] ≈ after ||
                error("Geometry reconstruction is not idempotent.")
        end
    end
    return geometry_metrics(snapshot)
end

function parameter_summary(parameters)
    axis = parameters.axis
    branches, leaves = parameters.lateral_productions
    return [
        (name="trunk/branch/leaf maximum test count", value="24 / 12 / 1", unit="organs", evidence="tuned"),
        (name="trunk/branch/leaf organ length", value="5 / 3.3 / 13", unit="cm", evidence="observed range plus tuned"),
        (name="trunk/branch/leaf width or diameter", value="0.9 / 0.45 / 5", unit="cm", evidence="observed range plus authored"),
        (name="PA2 insertion angle", value=string(round(rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 1.0)); digits=1)), unit="degrees", evidence="observed range"),
        (name="PA3 insertion angle", value=string(round(rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 2.0)); digits=1)), unit="degrees", evidence="authored"),
        (name="first primary branch rank", value=string(valueat(branches.global_parameters.production_start, 0.0)), unit="trunk rank", evidence="observed range"),
        (name="primary branches per eligible rank", value=string(valueat(branches.global_parameters.axillary_count, 0.0)), unit="axes", evidence="derived"),
        (name="leaves per metamer", value=string(valueat(leaves.global_parameters.axillary_count, 0.0)), unit="axes", evidence="observed"),
        (name="leaf realization probability", value=string(valueat(leaves.global_parameters.axillary_probability, 0.0)), unit="probability", evidence="authored"),
        (name="successive pair rotation", value=string(round(rad2deg(valueat(leaves.global_parameters.phyllotaxy_angle, 0.0)); digits=1)), unit="degrees", evidence="observed"),
    ]
end

function ensemble_summary(seeds=ENSEMBLE_SEEDS)
    rows = map(seeds) do seed
        snapshot = grow_coffee(FINAL_HORIZON; seed, reconstruct_geometry=false)
        metrics = architecture_metrics(snapshot)
        passed = metrics.trunk_internode_count == 24 &&
                 metrics.primary_branch_count == 16 &&
                 metrics.primary_branch_pair_count == 8 &&
                 metrics.first_primary_branch_rank == 7 &&
                 metrics.last_primary_branch_rank == 14 &&
                 380 <= metrics.developed_leaf_count <= 450
        merge(metrics, (; passed))
    end
    all(row -> row.passed, rows) || error("At least one predeclared ensemble seed failed.")
    return rows
end

function render_snapshot(snapshot, path; azimuth=0.78, elevation=0.38)
    _load_render_backend()
    figure, axis, _ = visualize(snapshot.result; reconstruct_geometry=false)
    axis.azimuth[] = azimuth
    axis.elevation[] = elevation
    axis.title = "Coffee architecture - developmental horizon $(snapshot.horizon)"
    CairoMakie.save(path, figure; px_per_unit=2)
    return path
end

file_sha256(path) = bytes2hex(SHA.sha256(read(path)))

function write_example_record(path, snapshots, ensemble, artifacts)
    final_architecture = architecture_metrics(last(snapshots))
    final_geometry = geometry_metrics(last(snapshots))
    record = Dict(
        "schema_version" => 1,
        "example" => "Young Coffea arabica under a simplified Roux programme",
        "scope" => "authored pedagogical parameterization; not a calibrated crop model",
        "canonical_seed" => CANONICAL_SEED,
        "developmental_horizons" => collect(DEVELOPMENTAL_HORIZONS),
        "ensemble_seeds" => collect(getfield.(ensemble, :seed)),
        "ensemble_passed" => all(getfield.(ensemble, :passed)),
        "parameter_sha256" => file_sha256(PARAMETER_PATH),
        "provenance_sha256" => file_sha256(PROVENANCE_PATH),
        "driver_sha256" => file_sha256(@__FILE__),
        "leaf_reference_mesh" => Dict(
            "name" => COFFEE_LEAF_PROTOTYPE.ref_mesh.name,
            "shared_by_all_leaves" => true,
            "vertex_count" => length(PlantGeom.GeometryBasics.coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
            "triangle_count" => length(PlantGeom.GeometryBasics.faces(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
        ),
        "final_architecture" => Dict(string(name) => value for (name, value) in pairs(final_architecture)),
        "final_geometry" => Dict(string(name) => value for (name, value) in pairs(final_geometry)),
        "environment" => Dict(
            "julia_version" => string(VERSION),
            "amapsim_version" => string(pkgversion(AMAPSim)),
            "plantgeom_version" => string(pkgversion(PlantGeom)),
        ),
        "artifacts" => Dict(
            basename(artifact) => Dict(
                "sha256" => file_sha256(artifact),
                "bytes" => filesize(artifact),
            ) for artifact in artifacts if isfile(artifact)
        ),
    )
    open(path, "w") do io
        TOML.print(io, record; sorted=true)
    end
    return path
end

function main(;
    smoke::Bool=false,
    render::Bool=!smoke,
    output_dir::AbstractString=DEFAULT_OUTPUT_DIR,
)
    _load_csv()
    mkpath(output_dir)
    horizons = smoke ? (DEVELOPMENTAL_HORIZONS[2], FINAL_HORIZON) : DEVELOPMENTAL_HORIZONS
    snapshots = [grow_coffee(horizon) for horizon in horizons]
    architecture_rows = validate_architecture.(snapshots)
    geometry_rows = [
        validate_geometry(snapshot; check_idempotence=!smoke && index == lastindex(snapshots)) for
        (index, snapshot) in pairs(snapshots)
    ]
    ensemble = ensemble_summary(smoke ? ENSEMBLE_SEEDS[1:3] : ENSEMBLE_SEEDS)

    parameter_path = joinpath(output_dir, "coffee-parameter-summary.csv")
    topology_path = joinpath(output_dir, "coffee-topology-summary.csv")
    geometry_summary_path = joinpath(output_dir, "coffee-geometry-summary.csv")
    geometry_table_path = joinpath(output_dir, "coffee-final-organs.csv")
    ensemble_path = joinpath(output_dir, "coffee-ensemble-summary.csv")
    manifest_path = joinpath(output_dir, "coffee-run-manifest.toml")
    record_path = joinpath(output_dir, "coffee-example-record.toml")
    mtg_path = joinpath(output_dir, "coffee-final.mtg")
    opf_path = joinpath(output_dir, "coffee-final.opf")

    CSV.write(parameter_path, parameter_summary(first(snapshots).parameters))
    CSV.write(topology_path, architecture_rows)
    CSV.write(geometry_summary_path, geometry_rows)
    CSV.write(geometry_table_path, geometry_table(last(snapshots).result))
    CSV.write(ensemble_path, ensemble)
    write_run_manifest(
        manifest_path,
        last(snapshots).result;
        outputs=(parameter_path, topology_path, geometry_summary_path, geometry_table_path, ensemble_path),
        include_geometry=true,
        include_lateral_geometry=true,
        include_mesh_summary=true,
        overwrite=true,
    )
    write_plant(mtg_path, last(snapshots).result; overwrite=true)
    write_plant(opf_path, last(snapshots).result; overwrite=true)

    image_paths = String[]
    if render
        for snapshot in snapshots
            image_path = joinpath(
                output_dir,
                "coffee-horizon-$(replace(string(snapshot.horizon), '.' => '-')).png",
            )
            render_snapshot(snapshot, image_path)
            push!(image_paths, image_path)
        end
        for (name, azimuth, elevation) in (
            ("front", 0.0, 0.12),
            ("side", π / 2, 0.12),
            ("top", 0.0, π / 2 - 0.03),
            ("perspective", 0.78, 0.38),
        )
            image_path = joinpath(output_dir, "coffee-final-$name.png")
            render_snapshot(last(snapshots), image_path; azimuth, elevation)
            push!(image_paths, image_path)
        end
    end

    artifacts = [
        parameter_path,
        topology_path,
        geometry_summary_path,
        geometry_table_path,
        ensemble_path,
        manifest_path,
        mtg_path,
        opf_path,
        image_paths...,
    ]
    write_example_record(record_path, snapshots, ensemble, artifacts)
    return (;
        snapshots,
        ensemble,
        final_architecture=last(architecture_rows),
        final_geometry=last(geometry_rows),
        output_dir=abspath(output_dir),
        artifacts=(artifacts..., record_path),
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
