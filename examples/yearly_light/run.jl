using AMAPSim
using ArchimedLight
using CairoMakie
using CSV
using Dates
using PlantGeom
using SHA
using TOML
using Tables
using Unitful: @u_str

const LIGHT_GEOMETRY_PATH = joinpath(@__DIR__, "..", "ecophysiology", "light_geometry.jl")
include(LIGHT_GEOMETRY_PATH)

const EXAMPLE_DIR = @__DIR__
const REPOSITORY_ROOT = normpath(joinpath(EXAMPLE_DIR, "..", ".."))
const PARAMETER_PATH = joinpath(EXAMPLE_DIR, "input", "tutorial_branching.fpa")
const DEFAULT_OUTPUT_DIR = joinpath(REPOSITORY_ROOT, "docs", "src", "assets")
const YEAR_DATES = collect(Date(2023, 1, 1):Day(1):Date(2023, 12, 31))
const SMOKE_DATES = Date[Date(2023, 1, 1), Date(2023, 4, 30), Date(2023, 6, 29), Date(2023, 8, 28)]
const DEVELOPMENT_START = 0.5
const DEVELOPMENT_END = 2.0
const GROWTH_START_DAY = 60
const GROWTH_END_DAY = 240
const AMAPSIM_CENTIMETRES_TO_METRES = 0.01

"""Map a calendar date onto the tutorial's uncalibrated developmental horizon."""
function development_target(date::Date)
    progress = clamp(
        (dayofyear(date) - GROWTH_START_DAY) / (GROWTH_END_DAY - GROWTH_START_DAY),
        0.0,
        1.0,
    )
    return DEVELOPMENT_START + progress * (DEVELOPMENT_END - DEVELOPMENT_START)
end

"""Synthetic daily-mean PAR forcing used only to exercise the coupling path."""
function daily_weather(date::Date)
    seasonal_cycle = sin(2π * (dayofyear(date) - 80) / 365)
    daily_mean_par = clamp(85.0 + 45.0 * seasonal_cycle, 35.0, 130.0)
    return (
        date=DateTime(date),
        step_duration=86400.0,
        latitude=43.61,
        Ri_PAR_f=daily_mean_par,
    )
end

function light_options()
    return LightOptions(
        turtle_sectors=8,
        all_in_turtle=true,
        pixel_size=0.005,
        scattering=false,
        cache_radiation=true,
        toricity=false,
        radiation_timestep_minutes=360.0,
        radiation_input_semantics=:interval_mean,
        nir_interception=false,
        node_metadata_attributes=(:AxisInternodeIndex,),
    )
end

function light_models()
    woody_surface = translucent(par=0.15, nir=0.30)
    return models_for("amapsim" => ("*" => woody_surface,))
end

function light_scene(topology, date::Date)
    plant = LightGeometry.detached_plant(topology.plant)
    return make_scene(
        domain=(-1.0, -1.0, 1.0, 1.0),
        source_path="AMAPSim generated architecture on $(date)",
    ) do builder
        add_plant!(
            builder,
            plant;
            group="amapsim",
            id=1,
            calendar_date=string(date),
            geometry_length_unit=u"cm",
            source_length_unit="cm",
            scene_length_unit="m",
            source_to_scene_scale=AMAPSIM_CENTIMETRES_TO_METRES,
        )
    end
end

function compact_summary(topology)
    row = only(Tables.namedtupleiterator(summary_table(topology)))
    return (
        node_count=row.node_count,
        axis_count=row.axis_count,
        active_axis_count=row.active_axis_count,
        developed_internode_count=row.developed_internode_count,
        total_internode_length_cm=row.total_internode_length,
    )
end

geometry_signature(summary) = (
    summary.axis_count,
    summary.developed_internode_count,
    summary.total_internode_length_cm,
)

function simulate_year(dates)
    parameters = read_parameters(PARAMETER_PATH)
    topology = build_initial_topology(parameters)
    model = build_model(
        topology;
        development_increment=0.0,
        parameters,
        seed=79,
    )
    simulation = advance_to!(model, development_target(first(dates)); outputs=:none)

    options = light_options()
    models = light_models()
    light_simulation = nothing
    previous_signature = nothing
    scene_update_dates = Date[]
    steps = LightStepResult[]
    rows = NamedTuple[]

    for (index, date) in enumerate(dates)
        target = development_target(date)
        advance_to!(simulation, target)
        summary = compact_summary(topology)
        signature = geometry_signature(summary)

        if light_simulation === nothing || signature != previous_signature
            build_geometry!(topology; parameters, internode_sides=8, cap_ends=true)
            scene = light_scene(topology, date)
            if light_simulation === nothing
                report = check_simulation(
                    scene,
                    [daily_weather(date)];
                    models,
                    options,
                )
                isempty(report.errors) || error(join(report.errors, "\n"))
                light_simulation = LightSimulation(scene, models; options)
            else
                update_scene!(light_simulation, scene)
            end
            push!(scene_update_dates, date)
            previous_signature = signature
        end

        weather = daily_weather(date)
        step = run_light(light_simulation, weather)
        push!(steps, step)
        absorbed_par_j = sum(values(step.budget.absorbed_energy.total.par))
        push!(
            rows,
            (;
                date,
                day_of_year=dayofyear(date),
                development_target=target,
                summary...,
                incident_par_w_m2=weather.Ri_PAR_f,
                absorbed_par_j,
            ),
        )
        if index == 1 || index == length(dates) || index % 30 == 0
            @info "yearly light simulation" day=index total_days=length(dates) date=date scene_updates=length(scene_update_dates)
        end
    end

    return (;
        parameters,
        topology,
        model,
        simulation,
        light_simulation,
        steps,
        rows,
        scene_update_dates,
    )
end

function _finite_absorbed_flux(step)
    values_ = collect(values(step.budget.absorbed_flux.total.par))
    filter!(isfinite, values_)
    return values_
end

function render_outputs(result, dates, poster_path, video_path; render_video::Bool)
    steps = result.steps
    days = [row.day_of_year for row in result.rows]
    absorbed_kj = [row.absorbed_par_j / 1.0e3 for row in result.rows]
    flux_values = reduce(vcat, _finite_absorbed_flux.(steps); init=Float64[])
    color_max = isempty(flux_values) ? 1.0 : max(maximum(flux_values), 1.0)

    figure = Figure(size=(1000, 900), backgroundcolor=:white)
    architecture_axis = Axis3(
        figure[1, 1],
        aspect=:data,
        azimuth=1.15,
        elevation=0.36,
        title="AMAPSim architecture and absorbed PAR — $(first(dates))",
        xlabel="x (m)",
        ylabel="y (m)",
        zlabel="z (m)",
    )
    light_plot = lightplot!(
        architecture_axis,
        steps;
        color=:absorbed_par_flux,
        colormap=:viridis,
        colorrange=(0.0, color_max),
        timestep=1,
    )
    # Keep one camera for the entire year, including the earliest growth stages.
    vertices = Iterators.flatten(step.render_geometry.vertices for step in steps)
    bounds = ntuple(i -> extrema(point[i] for point in vertices), 3)
    span = maximum(hi - lo for (lo, hi) in bounds)
    for (set_limits!, (lo, hi)) in zip((xlims!, ylims!, zlims!), bounds)
        # Leave space for ticks even when the branches lie in a single plane.
        margin = max(0.06 * span, 0.20 * span - (hi - lo) / 2)
        set_limits!(architecture_axis, lo - margin, hi + margin)
    end
    Colorbar(
        figure[1, 2],
        light_plot;
        label="absorbed PAR flux (W m⁻²)",
    )

    series_axis = Axis(
        figure[2, 1:2],
        xlabel="day of year",
        ylabel="absorbed PAR (kJ day⁻¹)",
        xticks=(Int[1, 60, 121, 182, 244, 305, 365], ["Jan", "Mar", "May", "Jul", "Sep", "Nov", "Dec"]),
    )
    lines!(series_axis, days, absorbed_kj; color=:darkgreen, linewidth=2)
    ylims!(series_axis, 0.0, max(maximum(absorbed_kj) * 1.10, 1.0))
    current_day = Observable(1)
    scatter!(
        series_axis,
        lift(index -> [days[index]], current_day),
        lift(index -> [absorbed_kj[index]], current_day);
        color=:orange,
        strokecolor=:black,
        strokewidth=1,
        markersize=13,
    )
    rowsize!(figure.layout, 1, Relative(0.66))
    rowgap!(figure.layout, 24)

    poster_frame = min(length(steps), 240)
    Makie.update!(light_plot; timestep=poster_frame)
    current_day[] = poster_frame
    architecture_axis.title = "AMAPSim architecture and absorbed PAR — $(dates[poster_frame])"
    save(poster_path, figure)

    if render_video
        record(figure, video_path, eachindex(steps); framerate=30) do frame
            Makie.update!(light_plot; timestep=frame)
            current_day[] = frame
            architecture_axis.title = "AMAPSim architecture and absorbed PAR — $(dates[frame])"
        end
    end
    return nothing
end

file_sha256(path) = bytes2hex(SHA.sha256(read(path)))

function final_scene_metrics(result)
    scene = result.light_simulation.scene
    vertices = PlantGeom.GeometryBasics.coordinates(scene.merged_mesh)
    isempty(vertices) && error("The final light scene contains no vertices.")
    bounds_m = [
        minimum(point[1] for point in vertices),
        minimum(point[2] for point in vertices),
        minimum(point[3] for point in vertices),
        maximum(point[1] for point in vertices),
        maximum(point[2] for point in vertices),
        maximum(point[3] for point in vertices),
    ]
    surface_area_m2 = sum(
        node.area for node in values(scene.nodes) if node.area !== nothing;
        init=0.0,
    )
    return (; bounds_m, surface_area_m2)
end

function validate_result(result, dates)
    length(result.steps) == length(dates) || error("Expected one light result per date.")
    length(result.rows) == length(dates) || error("Expected one summary row per date.")
    issorted(dates) && allunique(dates) || error("Simulation dates must be sorted and unique.")
    all(row -> isfinite(row.absorbed_par_j) && row.absorbed_par_j >= 0.0, result.rows) ||
        error("Absorbed PAR must remain finite and non-negative.")
    metrics = final_scene_metrics(result)
    metrics.surface_area_m2 > 0.0 || error("The final light scene has no positive surface area.")
    maximum(abs, metrics.bounds_m) < 2.0 || error(
        "The final scene exceeds the tutorial's two-metre unit sanity bound.",
    )
    return metrics
end

function write_run_record(path, dates, result, artifacts, scene_metrics; render_video::Bool)
    record = Dict(
        "schema_version" => 1,
        "example" => "AMAPSim yearly architecture growth coupled to daily ArchimedLight interception",
        "scope" => "pedagogical synthetic coupling; not a calibrated species or weather simulation",
        "simulation" => Dict(
            "start_date" => string(first(dates)),
            "end_date" => string(last(dates)),
            "day_count" => length(dates),
            "development_start" => DEVELOPMENT_START,
            "development_end" => DEVELOPMENT_END,
            "growth_start_day" => GROWTH_START_DAY,
            "growth_end_day" => GROWTH_END_DAY,
            "seed" => 79,
            "parameter_path" => relpath(PARAMETER_PATH, REPOSITORY_ROOT),
            "parameter_sha256" => file_sha256(PARAMETER_PATH),
            "amapsim_length_unit" => "cm",
            "archimedlight_length_unit" => "m",
            "scene_scale" => AMAPSIM_CENTIMETRES_TO_METRES,
            "scene_update_dates" => string.(result.scene_update_dates),
        ),
        "light" => Dict(
            "forcing" => "synthetic daily-mean PAR",
            "latitude_degrees" => 43.61,
            "turtle_sectors" => 8,
            "pixel_size_m" => 0.005,
            "radiation_timestep_minutes" => 360.0,
            "scattering" => false,
            "toricity" => false,
        ),
        "geometry" => Dict(
            "conversion" => "PlantGeom converts procedural geometry from centimetres to metres during insertion",
            "final_bounds_m" => scene_metrics.bounds_m,
            "final_surface_area_m2" => scene_metrics.surface_area_m2,
        ),
        "environment" => Dict(
            "julia_version" => string(VERSION),
            "amapsim_version" => string(pkgversion(AMAPSim)),
            "archimedlight_version" => string(pkgversion(ArchimedLight)),
            "plantgeom_version" => string(pkgversion(PlantGeom)),
            "driver_sha256" => file_sha256(@__FILE__),
            "light_geometry_sha256" => file_sha256(LIGHT_GEOMETRY_PATH),
            "project_sha256" => file_sha256(joinpath(EXAMPLE_DIR, "Project.toml")),
            "manifest_sha256" => file_sha256(joinpath(EXAMPLE_DIR, "Manifest.toml")),
        ),
        "artifacts" => Dict(
            basename(artifact) => Dict(
                "sha256" => file_sha256(artifact),
                "bytes" => filesize(artifact),
            ) for artifact in artifacts if isfile(artifact)
        ),
        "video_rendered" => render_video,
    )
    open(path, "w") do io
        TOML.print(io, record; sorted=true)
    end
    return path
end

function main(;
    smoke::Bool=false,
    render_video::Bool=!smoke,
    output_dir::AbstractString=DEFAULT_OUTPUT_DIR,
)
    dates = smoke ? SMOKE_DATES : YEAR_DATES
    mkpath(output_dir)
    suffix = smoke ? "-smoke" : ""
    stem = "amapsim-archimedlight-year$(suffix)"
    summary_path = joinpath(output_dir, "$(stem)-daily.csv")
    poster_path = joinpath(output_dir, "$(stem)-poster.png")
    video_path = joinpath(output_dir, "$(stem).mp4")
    record_path = joinpath(output_dir, "$(stem)-run.toml")

    result = simulate_year(dates)
    scene_metrics = validate_result(result, dates)
    CSV.write(summary_path, result.rows)
    render_outputs(result, dates, poster_path, video_path; render_video)
    artifacts = render_video ? (summary_path, poster_path, video_path) : (summary_path, poster_path)
    write_run_record(record_path, dates, result, artifacts, scene_metrics; render_video)

    return (;
        dates=length(dates),
        scene_updates=result.scene_update_dates,
        final_summary=last(result.rows),
        scene_metrics,
        summary_path,
        poster_path,
        video_path=render_video ? video_path : nothing,
        record_path,
    )
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
