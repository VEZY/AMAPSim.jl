using AMAPSim
using AMAPSim.Modeling: valueat
using Distributions: Normal, TDist, Uniform, quantile, truncated
using LinearAlgebra
using MultiScaleTreeGraph
using PlantGeom
import PlantSimEngine
using SHA
using TOML
using Tables

const EXAMPLE_DIR = @__DIR__
const REPOSITORY_ROOT = normpath(joinpath(EXAMPLE_DIR, "..", ".."))
const COFFEE_DRIVER_PATH = @__FILE__
const COFFEE_SOURCE_PATHS = (
    entrypoint=joinpath(EXAMPLE_DIR, "driver.jl"),
    workflow=joinpath(EXAMPLE_DIR, "workflow.jl"),
    run=COFFEE_DRIVER_PATH,
    profile=joinpath(EXAMPLE_DIR, "coffee_profile.jl"),
    traits_geometry=joinpath(EXAMPLE_DIR, "coffee_traits_geometry.jl"),
    validation=joinpath(EXAMPLE_DIR, "coffee_validation.jl"),
    report=joinpath(EXAMPLE_DIR, "coffee_report.jl"),
)

include(COFFEE_SOURCE_PATHS.profile)
include(COFFEE_SOURCE_PATHS.traits_geometry)
include(COFFEE_SOURCE_PATHS.validation)
include(COFFEE_SOURCE_PATHS.report)

function main(;
    smoke::Bool=false,
    render::Bool=!smoke,
    output_dir::AbstractString=DEFAULT_OUTPUT_DIR,
)
    mkpath(output_dir)
    horizons = smoke ? (DEVELOPMENTAL_HORIZONS[2], FINAL_HORIZON) : DEVELOPMENTAL_HORIZONS
    snapshots = [grow_coffee(horizon) for horizon in horizons]
    architecture_rows = validate_architecture.(snapshots)
    geometry_rows = [
        validate_geometry(snapshot; check_idempotence=!smoke && index == lastindex(snapshots)) for
        (index, snapshot) in pairs(snapshots)
    ]
    ensemble = ensemble_summary(
        smoke ? ENSEMBLE_SEEDS[1:3] : ENSEMBLE_SEEDS;
        validate_population=!smoke,
    )
    comparison_snapshot = smoke ? nothing : grow_coffee(
        PLANTGEOM_COMPARISON_HORIZON;
        reconstruct_geometry=true,
    )
    reference_metrics = isnothing(comparison_snapshot) ? nothing :
                        plantgeom_reference_metrics()
    comparison_architecture = isnothing(comparison_snapshot) ? nothing :
                              validate_plantgeom_comparison(comparison_snapshot)
    comparison_rows = isnothing(comparison_snapshot) ? nothing :
                      plantgeom_comparison_rows(comparison_snapshot, reference_metrics)
    continuation_snapshot = smoke ? nothing : grow_coffee(
        CONTINUATION_AUDIT_HORIZON;
        reconstruct_geometry=false,
    )
    continuation_architecture = isnothing(continuation_snapshot) ? nothing :
                                validate_continuing_architecture(
        continuation_snapshot,
        comparison_snapshot,
    )

    parameter_path = joinpath(output_dir, "coffee-parameter-summary.csv")
    topology_path = joinpath(output_dir, "coffee-topology-summary.csv")
    geometry_summary_path = joinpath(output_dir, "coffee-geometry-summary.csv")
    geometry_table_path = joinpath(output_dir, "coffee-final-organs.csv")
    ensemble_path = joinpath(output_dir, "coffee-ensemble-summary.csv")
    manifest_path = joinpath(output_dir, "coffee-run-manifest.toml")
    record_path = joinpath(output_dir, "coffee-example-record.toml")
    mtg_path = joinpath(output_dir, "coffee-final.mtg")
    opf_path = joinpath(output_dir, "coffee-final.opf")
    comparison_path = joinpath(output_dir, "coffee-plantgeom-comparison.csv")
    continuation_path = joinpath(output_dir, "coffee-continuation-audit.csv")

    write_csv(parameter_path, parameter_summary(first(snapshots).parameters))
    write_csv(topology_path, architecture_rows)
    write_csv(geometry_summary_path, geometry_rows)
    write_csv(geometry_table_path, geometry_table(last(snapshots).result))
    write_csv(ensemble_path, ensemble)
    if comparison_rows !== nothing
        write_csv(comparison_path, comparison_rows)
    end
    if continuation_architecture !== nothing
        write_csv(continuation_path, [continuation_architecture])
    end
    manifest_outputs = [
        parameter_path,
        topology_path,
        geometry_summary_path,
        geometry_table_path,
        ensemble_path,
    ]
    comparison_rows !== nothing && push!(manifest_outputs, comparison_path)
    continuation_architecture !== nothing && push!(manifest_outputs, continuation_path)
    write_run_manifest(
        manifest_path,
        last(snapshots).result;
        outputs=manifest_outputs,
        include_geometry=true,
        include_lateral_geometry=true,
        include_mesh_summary=true,
        overwrite=true,
    )
    write_plant(mtg_path, last(snapshots).result; overwrite=true)
    write_plant(opf_path, last(snapshots).result; overwrite=true)

    image_paths = String[]
    svg_renderings = NamedTuple[]
    if render
        for snapshot in snapshots
            camera = COFFEE_SVG_CAMERAS.stage
            image_path = joinpath(
                output_dir,
                "coffee-horizon-$(Int(snapshot.horizon)).svg",
            )
            render_snapshot(
                snapshot,
                image_path;
                azimuth=camera.azimuth,
                elevation=camera.elevation,
                width=COFFEE_SVG_DIMENSIONS.width,
                height=COFFEE_SVG_DIMENSIONS.height,
            )
            push!(image_paths, image_path)
            push!(svg_renderings, _svg_rendering_descriptor(
                image_path;
                seed=snapshot.seed,
                horizon=snapshot.horizon,
                renderer=COFFEE_SVG_RENDERERS.snapshot,
                camera_name=:stage,
                camera,
                source="AMAPSim developmental snapshot",
            ))
        end
        for view_name in COFFEE_FINAL_SVG_VIEWS
            camera = getproperty(COFFEE_SVG_CAMERAS, view_name)
            name = string(view_name)
            image_path = joinpath(output_dir, "coffee-final-$name.svg")
            render_snapshot(
                last(snapshots),
                image_path;
                azimuth=camera.azimuth,
                elevation=camera.elevation,
                width=COFFEE_SVG_DIMENSIONS.width,
                height=COFFEE_SVG_DIMENSIONS.height,
            )
            push!(image_paths, image_path)
            push!(svg_renderings, _svg_rendering_descriptor(
                image_path;
                seed=last(snapshots).seed,
                horizon=last(snapshots).horizon,
                renderer=COFFEE_SVG_RENDERERS.snapshot,
                camera_name=view_name,
                camera,
                source="AMAPSim final developmental snapshot",
            ))
        end
        if comparison_snapshot !== nothing
            for view_name in COFFEE_FINAL_SVG_VIEWS
                camera = getproperty(COFFEE_SVG_CAMERAS, view_name)
                name = string(view_name)
                image_path = joinpath(output_dir, "coffee-comparison-$name.svg")
                render_snapshot(
                    comparison_snapshot,
                    image_path;
                    azimuth=camera.azimuth,
                    elevation=camera.elevation,
                    width=COFFEE_SVG_DIMENSIONS.width,
                    height=COFFEE_SVG_DIMENSIONS.height,
                )
                push!(image_paths, image_path)
                push!(svg_renderings, _svg_rendering_descriptor(
                    image_path;
                    seed=comparison_snapshot.seed,
                    horizon=comparison_snapshot.horizon,
                    renderer=COFFEE_SVG_RENDERERS.snapshot,
                    camera_name=view_name,
                    camera,
                    source="AMAPSim PlantGeom-comparison snapshot",
                ))
            end
            for view_name in COFFEE_REFERENCE_SVG_VIEWS
                camera = getproperty(COFFEE_SVG_CAMERAS, view_name)
                name = string(view_name)
                image_path = joinpath(
                    output_dir,
                    "coffee-plantgeom-reference-$name.svg",
                )
                render_plantgeom_reference(
                    image_path;
                    azimuth=camera.azimuth,
                    elevation=camera.elevation,
                    width=COFFEE_SVG_DIMENSIONS.width,
                    height=COFFEE_SVG_DIMENSIONS.height,
                )
                push!(image_paths, image_path)
                push!(svg_renderings, _svg_rendering_descriptor(
                    image_path;
                    seed=nothing,
                    horizon=nothing,
                    renderer=COFFEE_SVG_RENDERERS.plantgeom_reference,
                    camera_name=view_name,
                    camera,
                    source="static PlantGeom shipped coffee OPF; seed and horizon do not apply",
                ))
            end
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
    comparison_rows !== nothing && push!(artifacts, comparison_path)
    continuation_architecture !== nothing && push!(artifacts, continuation_path)
    write_example_record(
        record_path,
        snapshots,
        ensemble,
        artifacts;
        svg_renderings,
        comparison_snapshot,
        continuation_snapshot,
        reference_metrics,
    )
    return (;
        snapshots,
        ensemble,
        final_architecture=last(architecture_rows),
        final_geometry=last(geometry_rows),
        comparison_snapshot,
        comparison_architecture,
        reference_metrics,
        continuation_snapshot,
        continuation_architecture,
        output_dir=abspath(output_dir),
        artifacts=(artifacts..., record_path),
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
