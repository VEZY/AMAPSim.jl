# Coffee tabular output, SVG rendering, and reproducibility records.
function _csv_cell(value)
    ismissing(value) && return ""
    text = string(value)
    if occursin(',', text) || occursin('"', text) || occursin('\n', text)
        escaped = replace(text, "\"" => "\"\"")
        return "\"" * escaped * "\""
    end
    return text
end

function write_csv(path, table)
    rows = Tables.rowtable(table)
    isempty(rows) && error("Cannot infer CSV columns from an empty table.")
    names = propertynames(first(rows))
    open(path, "w") do io
        write(io, join(string.(names), ','), '\n')
        for row in rows
            write(io, join((_csv_cell(getproperty(row, name)) for name in names), ','), '\n')
        end
    end
    return path
end

function parameter_summary(parameters)
    axis = parameters.axis
    primary, secondary, leaves = parameters.lateral_productions
    effective_organ_declarations = [
        "$(production_index):$(profile.name)=$(profile.organ_symbol)" for
        (production_index, profile) in enumerate(parameters.lateral_productions)
    ]
    return [
        (
            name="effective lateral-production organ symbols",
            value=join(effective_organ_declarations, " / "),
            unit="MTG symbols",
            evidence="raw FPA compatibility defaults plus the explicit coffee-scoped profile-3 mapping",
        ),
        (
            name="trunk/primary/secondary/leaf maximum growth-unit count",
            value="1 / 64 / 64 / 1",
            unit="growth units",
            evidence="one continuous PA1 unit; non-limiting PA2/PA3 operational bounds",
        ),
        (
            name="trunk/primary/secondary/leaf tests per growth unit",
            value="160 / 3 / 3 / 1",
            unit="metamers or organs",
            evidence="20-horizon PA1 capacity; three-metamers-per-lateral-unit law",
        ),
        (
            name="trunk/primary/secondary/leaf local growth rhythm",
            value="0.05 / 2.85 / 2.3 / 100",
            unit="relative rate",
            evidence="tuned to Rubi S3 architecture",
        ),
        (
            name="trunk/primary/secondary/leaf organ length",
            value="4 / 3.3 / 2.2 / 13",
            unit="cm",
            evidence="PlantGeom specimen scale plus authored",
        ),
        (
            name="trunk/primary/secondary/leaf width or diameter",
            value="0.9 / 0.45 / 0.28 / 5",
            unit="cm",
            evidence="primary diameter before secondary-growth allometry",
        ),
        (
            name="pipe-model cross-section coefficient",
            value=string(COFFEE_PIPE_MODEL.area_coefficient),
            unit="cm2 / m2^p of historically supported leaf area",
            evidence="derived from Rubi S3 basal area and PlantGeom specimen",
        ),
        (
            name="pipe-model demand exponent",
            value=string(COFFEE_PIPE_MODEL.demand_exponent),
            unit="p",
            evidence="derived from Rubi S3 basal area and PlantGeom specimen",
        ),
        (
            name="PA2 insertion angle",
            value=string(round(
                rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 1.0));
                digits=1,
            )),
            unit="degrees",
            evidence="specimen-derived central fallback; distribution overrides it",
        ),
        (
            name="PA3 secondary insertion angle",
            value=string(round(
                rad2deg(valueat(axis.geometry.initial_organ_insertion_angle, 2.0));
                digits=1,
            )),
            unit="degrees",
            evidence="specimen-derived central fallback; distribution overrides it",
        ),
        (
            name="PA2 / PA3 sampled insertion",
            value="Truncated Normal around 48 / 60",
            unit="degrees",
            evidence="measured PlantGeom transforms; AMAPSim-owned distributions",
        ),
        (
            name="PA2 / PA3 total tropic upturn",
            value="Truncated Normal around 7 / 1.5",
            unit="degrees per axis",
            evidence="specimen-informed temporary proxy; not light-driven",
        ),
        (
            name="first primary branch rank",
            value=string(valueat(primary.global_parameters.production_start, 0.0)),
            unit="trunk rank",
            evidence="tuned",
        ),
        (
            name="primary branches per eligible rank",
            value=string(valueat(primary.global_parameters.axillary_count, 0.0)),
            unit="axes",
            evidence="coffee opposite-node organization",
        ),
        (
            name="primary branch realization probability",
            value=string(valueat(primary.global_parameters.axillary_probability, 0.0)),
            unit="probability",
            evidence="tuned to S3 primary branch count",
        ),
        (
            name="primary metamer-position relationship",
            value="-1 + 1.2x - 0.01x^2",
            unit="metamers; x=trunk metamers above insertion",
            evidence="measured Rubi irrigated relationship (R2=0.94)",
        ),
        (
            name="secondary branch realization probability",
            value=string(valueat(secondary.global_parameters.axillary_probability, 1.0)),
            unit="probability per eligible primary metamer",
            evidence="tuned to S3 secondary branch count",
        ),
        (
            name="secondary branch type",
            value="delayed type 1 (proleptic)",
            unit="AMAPSim branching pathway",
            evidence="coffee architecture description",
        ),
        (
            name="secondary proleptic dormancy",
            value="NegativeBinomial(2, 0.65)",
            unit="PA3 metamer-emission intervals",
            evidence="Snoeck law family; authored illustrative parameters",
        ),
        (
            name="leaves per metamer",
            value=string(valueat(leaves.global_parameters.axillary_count, 0.0)),
            unit="axes",
            evidence="observed",
        ),
        (
            name="leaf realization probability",
            value=string(valueat(leaves.global_parameters.axillary_probability, 0.0)),
            unit="probability",
            evidence="authored",
        ),
        (
            name="primary-pair opposition residual",
            value="Uniform(-5, 5)",
            unit="degrees",
            evidence="authored naturalism tolerance",
        ),
        (
            name="leaf lifespan",
            value="Truncated(Normal(3.7, 0.45), 3.05, 5.0)",
            unit="developmental horizons",
            evidence="authored pending calendar-time calibration",
        ),
        (
            name="Rubi leaf-area allometry",
            value="0.4616l + 0.3067l^2",
            unit="cm2; l in cm",
            evidence="measured relationship (R2=0.994)",
        ),
        (
            name="successive pair rotation",
            value=string(round(
                rad2deg(valueat(leaves.global_parameters.phyllotaxy_angle, 0.0));
                digits=1,
            )),
            unit="degrees",
            evidence="observed",
        ),
    ]
end

function _transformed_point(geometry, point)
    matrix = PlantGeom.transformation_matrix4(geometry.transformation)
    transformed = matrix * [point[1], point[2], point[3], 1.0]
    return (transformed[1], transformed[2], transformed[3])
end

function _projection_basis(azimuth, elevation)
    right = (cos(azimuth), sin(azimuth), 0.0)
    view = (
        -sin(azimuth) * cos(elevation),
        cos(azimuth) * cos(elevation),
        sin(elevation),
    )
    up = (
        right[2] * view[3] - right[3] * view[2],
        right[3] * view[1] - right[1] * view[3],
        right[1] * view[2] - right[2] * view[1],
    )
    return right, up, view
end

_dot3(a, b) = a[1] * b[1] + a[2] * b[2] + a[3] * b[3]

function _leaf_outline_coordinates(ref_mesh)
    coordinates = PlantGeom.GeometryBasics.coordinates(ref_mesh.mesh)
    column_count = 11
    length(coordinates) % column_count == 0 ||
        error("The coffee reference mesh grid changed; update the SVG outline sampler.")
    lower = coordinates[1:column_count:end]
    upper = coordinates[column_count:column_count:end]
    return vcat(lower[1:2:end], reverse(upper[1:2:end]))
end

function render_snapshot(
    snapshot,
    path;
    azimuth=COFFEE_SVG_CAMERAS.stage.azimuth,
    elevation=COFFEE_SVG_CAMERAS.stage.elevation,
    width::Integer=COFFEE_SVG_DIMENSIONS.width,
    height::Integer=COFFEE_SVG_DIMENSIONS.height,
)
    endswith(lowercase(path), ".svg") ||
        throw(ArgumentError("the dependency-free coffee renderer writes SVG files"))
    right, up, view = _projection_basis(azimuth, elevation)
    leaf_outline = _leaf_outline_coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh)
    geometry_rows = geometry_table(snapshot.result)
    shapes = NamedTuple[]

    for row in geometry_rows
        node = MultiScaleTreeGraph.get_node(
            snapshot.result.topology.scene,
            row.organ_id,
        )
        node === nothing && error("geometry row refers to an unknown organ")
        geometry = node[:geometry]
        kind = row.organ_kind
        if kind == :leaf
            world = [_transformed_point(geometry, point) for point in leaf_outline]
            projected = [(_dot3(point, right), _dot3(point, up)) for point in world]
            depth = sum(_dot3(point, view) for point in world) / length(world)
            push!(shapes, (; kind=:leaf, projected, depth, model_width=0.0))
        else
            world = [
                (row.base_x, row.base_y, row.base_z),
                (row.tip_x, row.tip_y, row.tip_z),
            ]
            projected = [(_dot3(point, right), _dot3(point, up)) for point in world]
            depth = sum(_dot3(point, view) for point in world) / length(world)
            model_width = (Float64(row.base_width) + Float64(row.top_width)) / 2
            push!(shapes, (; kind=:wood, projected, depth, model_width))
        end
    end
    isempty(shapes) && error("Cannot render an empty plant.")

    all_points = reduce(vcat, getfield.(shapes, :projected))
    umin, umax = extrema(first.(all_points))
    vmin, vmax = extrema(last.(all_points))
    margin = 32.0
    title_height = 34.0
    scale = min(
        (width - 2margin) / max(umax - umin, eps()),
        (height - 2margin - title_height) / max(vmax - vmin, eps()),
    )
    screen(point) = (
        margin + (point[1] - umin) * scale,
        height - margin - (point[2] - vmin) * scale,
    )
    number(value) = string(round(value; digits=2))

    mkpath(dirname(path))
    open(path, "w") do io
        write(io, """<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height" role="img" aria-labelledby="title description">
<title id="title">AMAPSim coffee plant at developmental horizon $(snapshot.horizon)</title>
<desc id="description">Original vector projection generated from the realized PlantGeom transforms for seed $(snapshot.seed).</desc>
<metadata>generator=examples/coffee/run.jl; seed=$(snapshot.seed); horizon=$(snapshot.horizon); units=cm</metadata>
<rect width="100%" height="100%" fill="#f7f5ed"/>
<text x="$(width / 2)" y="25" text-anchor="middle" font-family="system-ui,sans-serif" font-size="17" fill="#263126">Developmental horizon $(snapshot.horizon)</text>
<g stroke-linejoin="round" stroke-linecap="round">
""")
        for shape in sort(shapes; by=shape -> shape.depth)
            points = screen.(shape.projected)
            if shape.kind == :leaf
                coordinates = join(
                    ("$(number(point[1])),$(number(point[2]))" for point in points),
                    " ",
                )
                write(io, "<polygon points=\"$coordinates\" fill=\"#2f7d45\" fill-opacity=\"0.82\" stroke=\"#205b32\" stroke-width=\"0.45\"/>\n")
            else
                start, stop = points
                line_width = clamp(shape.model_width * scale * 0.55, 0.65, 14.0)
                write(io, "<line x1=\"$(number(start[1]))\" y1=\"$(number(start[2]))\" x2=\"$(number(stop[1]))\" y2=\"$(number(stop[2]))\" stroke=\"#735139\" stroke-width=\"$(number(line_width))\"/>\n")
            end
        end
        write(io, "</g>\n</svg>\n")
    end
    return path
end

_cross2(origin, a, b) =
    (a[1] - origin[1]) * (b[2] - origin[2]) -
    (a[2] - origin[2]) * (b[1] - origin[1])

function _convex_hull(points)
    ordered = sort!(unique(collect(points)); by=point -> (point[1], point[2]))
    length(ordered) <= 2 && return ordered
    lower = Tuple{Float64,Float64}[]
    for point in ordered
        while length(lower) >= 2 && _cross2(lower[end - 1], lower[end], point) <= 0
            pop!(lower)
        end
        push!(lower, point)
    end
    upper = Tuple{Float64,Float64}[]
    for point in Iterators.reverse(ordered)
        while length(upper) >= 2 && _cross2(upper[end - 1], upper[end], point) <= 0
            pop!(upper)
        end
        push!(upper, point)
    end
    return vcat(lower[1:(end - 1)], upper[1:(end - 1)])
end

function render_plantgeom_reference(
    path;
    source_path::AbstractString=PLANTGEOM_RUBI_OPF_PATH,
    azimuth=COFFEE_SVG_CAMERAS.perspective.azimuth,
    elevation=COFFEE_SVG_CAMERAS.perspective.elevation,
    width::Integer=COFFEE_SVG_DIMENSIONS.width,
    height::Integer=COFFEE_SVG_DIMENSIONS.height,
)
    endswith(lowercase(path), ".svg") || throw(ArgumentError(
        "the dependency-free PlantGeom reference renderer writes SVG files",
    ))
    isfile(source_path) || throw(ArgumentError(
        "PlantGeom Rubi OPF not found at $source_path",
    ))
    reference = PlantGeom.read_opf(source_path)
    right, up, view = _projection_basis(azimuth, elevation)
    shapes = NamedTuple[]
    for node in MultiScaleTreeGraph.traverse(reference, identity)
        symbol = MultiScaleTreeGraph.symbol(node)
        symbol in (:Metamer, :Leaf) || continue
        mesh = PlantGeom.refmesh_to_mesh(node)
        coordinates = PlantGeom.GeometryBasics.coordinates(mesh)
        world = [(point[1], point[2], point[3]) for point in coordinates]
        projected = Tuple{Float64,Float64}[
            (_dot3(point, right), _dot3(point, up)) for point in world
        ]
        hull = _convex_hull(projected)
        length(hull) >= 3 || continue
        depth = sum(_dot3(point, view) for point in world) / length(world)
        push!(shapes, (; kind=symbol == :Leaf ? :leaf : :wood, projected=hull, depth))
    end
    isempty(shapes) && error("Cannot render an empty PlantGeom reference plant.")

    all_points = reduce(vcat, getfield.(shapes, :projected))
    umin, umax = extrema(first.(all_points))
    vmin, vmax = extrema(last.(all_points))
    margin = 32.0
    title_height = 34.0
    scale = min(
        (width - 2margin) / max(umax - umin, eps()),
        (height - 2margin - title_height) / max(vmax - vmin, eps()),
    )
    screen(point) = (
        margin + (point[1] - umin) * scale,
        height - margin - (point[2] - vmin) * scale,
    )
    number(value) = string(round(value; digits=2))

    mkpath(dirname(path))
    open(path, "w") do io
        write(io, """<svg xmlns="http://www.w3.org/2000/svg" width="$width" height="$height" viewBox="0 0 $width $height" role="img" aria-labelledby="title description">
<title id="title">PlantGeom shipped Rubi coffee specimen</title>
<desc id="description">Vector projection regenerated from the geometry embedded in PlantGeom's shipped coffee OPF specimen.</desc>
<metadata>generator=examples/coffee/run.jl; source=$(basename(source_path)); units=m</metadata>
<rect width="100%" height="100%" fill="#f7f5ed"/>
<text x="$(width / 2)" y="25" text-anchor="middle" font-family="system-ui,sans-serif" font-size="17" fill="#263126">PlantGeom Rubi specimen</text>
<g stroke-linejoin="round" stroke-linecap="round">
""")
        for shape in sort(shapes; by=shape -> shape.depth)
            points = screen.(shape.projected)
            coordinates = join(
                ("$(number(point[1])),$(number(point[2]))" for point in points),
                " ",
            )
            if shape.kind == :leaf
                write(io, "<polygon points=\"$coordinates\" fill=\"#2f7d45\" fill-opacity=\"0.86\" stroke=\"#205b32\" stroke-width=\"0.35\"/>\n")
            else
                write(io, "<polygon points=\"$coordinates\" fill=\"#735139\" fill-opacity=\"0.94\" stroke=\"#5e402d\" stroke-width=\"0.25\"/>\n")
            end
        end
        write(io, "</g>\n</svg>\n")
    end
    return path
end

file_sha256(path) = bytes2hex(SHA.sha256(read(path)))

function _relative_file_record(path::AbstractString, root::AbstractString)
    isfile(path) || throw(ArgumentError("provenance source not found at $path"))
    relative_path = relpath(abspath(path), abspath(root))
    isabspath(relative_path) && error("provenance paths must be relative")
    return Dict(
        "relative_path" => relative_path,
        "sha256" => file_sha256(path),
    )
end

function _coffee_source_file_records()
    return Dict(
        string(name) => _relative_file_record(path, EXAMPLE_DIR) for
        (name, path) in pairs(COFFEE_SOURCE_PATHS)
    )
end

function _example_environment_file_records()
    records = Dict{String,Any}()
    for filename in ("Project.toml", "Manifest.toml")
        path = joinpath(EXAMPLE_DIR, filename)
        isfile(path) || continue
        records[filename] = _relative_file_record(path, EXAMPLE_DIR)
    end
    return records
end

function _coffee_package_versions()
    return Dict(
        "AMAPSim" => string(pkgversion(AMAPSim)),
        "Distributions" => string(pkgversion(parentmodule(Normal))),
        "MultiScaleTreeGraph" => string(pkgversion(MultiScaleTreeGraph)),
        "PlantGeom" => string(pkgversion(PlantGeom)),
        "PlantSimEngine" => string(pkgversion(PlantSimEngine)),
        "Tables" => string(pkgversion(Tables)),
    )
end

function _effective_lateral_production_records(parameters)
    return [
        Dict(
            "lateral_production_index" => production_index,
            "name" => profile.name,
            "organ_symbol" => string(profile.organ_symbol),
        ) for (production_index, profile) in
        enumerate(parameters.lateral_productions)
    ]
end

function _svg_rendering_descriptor(
    path::AbstractString;
    seed,
    horizon,
    renderer::AbstractString,
    camera_name::Symbol,
    camera,
    source::AbstractString,
    width::Integer=COFFEE_SVG_DIMENSIONS.width,
    height::Integer=COFFEE_SVG_DIMENSIONS.height,
)
    return (
        path=String(path),
        seed=isnothing(seed) ? "not_applicable" : string(seed),
        horizon=isnothing(horizon) ? "not_applicable" : string(horizon),
        renderer=String(renderer),
        camera_name=string(camera_name),
        camera_azimuth_radians=Float64(camera.azimuth),
        camera_elevation_radians=Float64(camera.elevation),
        width_px=Int(width),
        height_px=Int(height),
        source=String(source),
    )
end

function _svg_rendering_records(renderings, artifacts, record_directory)
    expected_paths = sort!(
        unique([
            abspath(artifact) for artifact in artifacts if
            isfile(artifact) && endswith(lowercase(artifact), ".svg")
        ]),
    )
    described_paths = sort!(unique([
        abspath(rendering.path) for rendering in renderings
    ]))
    described_paths == expected_paths || throw(ArgumentError(
        "every retained SVG artifact must have exactly one provenance record",
    ))
    length(described_paths) == length(renderings) || throw(ArgumentError(
        "SVG provenance records must not repeat an artifact",
    ))

    records = Dict{String,Any}[]
    for rendering in renderings
        endswith(lowercase(rendering.path), ".svg") || throw(ArgumentError(
            "coffee visual provenance records vector SVG artifacts only",
        ))
        isfile(rendering.path) || throw(ArgumentError(
            "rendered SVG not found at $(rendering.path)",
        ))
        relative_path = relpath(abspath(rendering.path), abspath(record_directory))
        isabspath(relative_path) && error("rendered SVG paths must be relative")
        push!(records, Dict(
            "relative_path" => relative_path,
            "sha256" => file_sha256(rendering.path),
            "format" => "SVG vector",
            "seed" => rendering.seed,
            "horizon" => rendering.horizon,
            "renderer" => rendering.renderer,
            "source" => rendering.source,
            "camera" => Dict(
                "name" => rendering.camera_name,
                "azimuth_radians" => rendering.camera_azimuth_radians,
                "elevation_radians" => rendering.camera_elevation_radians,
            ),
            "dimensions" => Dict(
                "width_px" => rendering.width_px,
                "height_px" => rendering.height_px,
            ),
        ))
    end
    sort!(records; by=record -> record["relative_path"])
    return records
end

function write_example_record(
    path,
    snapshots,
    ensemble,
    artifacts;
    svg_renderings=NamedTuple[],
    comparison_snapshot=nothing,
    continuation_snapshot=nothing,
    reference_metrics=nothing,
)
    final_architecture = architecture_metrics(last(snapshots))
    final_geometry = geometry_metrics(last(snapshots))
    record = Dict(
        "schema_version" => COFFEE_EXAMPLE_RECORD_SCHEMA_VERSION,
        "example" => "Coffea arabica cv. Rubi, irrigated S3 structural example",
        "scope" => "thesis-backed structural target; developmental time is not mapped to days after planting",
        "canonical_seed" => CANONICAL_SEED,
        "developmental_horizons" => collect(DEVELOPMENTAL_HORIZONS),
        "ensemble_seeds" => collect(getfield.(ensemble, :seed)),
        "ensemble_passed" => all(getfield.(ensemble, :passed)),
        "parameter_sha256" => file_sha256(PARAMETER_PATH),
        "provenance_sha256" => file_sha256(PROVENANCE_PATH),
        "driver_sha256" => file_sha256(COFFEE_DRIVER_PATH),
        "source_files" => _coffee_source_file_records(),
        "effective_lateral_productions" =>
            _effective_lateral_production_records(last(snapshots).parameters),
        "leaf_reference_mesh" => Dict(
            "name" => COFFEE_LEAF_PROTOTYPE.ref_mesh.name,
            "shared_by_all_leaves" => true,
            "vertex_count" => length(PlantGeom.GeometryBasics.coordinates(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
            "triangle_count" => length(PlantGeom.GeometryBasics.faces(COFFEE_LEAF_PROTOTYPE.ref_mesh.mesh)),
            "source" => _relative_file_record(
                COFFEE_LEAF_MESH_SOURCE_PATH,
                EXAMPLE_DIR,
            ),
        ),
        "plantgeom_coffee_opf" => merge(
            Dict("package" => "PlantGeom"),
            _relative_file_record(PLANTGEOM_RUBI_OPF_PATH, pkgdir(PlantGeom)),
        ),
        "final_architecture" => Dict(string(name) => value for (name, value) in pairs(final_architecture)),
        "final_geometry" => Dict(string(name) => value for (name, value) in pairs(final_geometry)),
        "environment" => Dict(
            "julia_version" => string(VERSION),
            "amapsim_version" => string(pkgversion(AMAPSim)),
            "plantgeom_version" => string(pkgversion(PlantGeom)),
            "package_versions" => _coffee_package_versions(),
            "project_files" => _example_environment_file_records(),
        ),
        "artifacts" => Dict(
            basename(artifact) => Dict(
                "sha256" => file_sha256(artifact),
                "bytes" => filesize(artifact),
            ) for artifact in artifacts if isfile(artifact)
        ),
        "svg_renderings" => _svg_rendering_records(
            svg_renderings,
            artifacts,
            dirname(path),
        ),
    )
    if comparison_snapshot !== nothing
        record["plantgeom_comparison"] = Dict(
            "horizon" => comparison_snapshot.horizon,
            "plantgeom_rubi_targets" => Dict(
                string(name) => value for
                (name, value) in pairs(PLANTGEOM_RUBI_TARGETS)
            ),
            "realized_amapsim" => Dict(
                string(name) => value for
                (name, value) in pairs(coffee_comparison_metrics(comparison_snapshot))
            ),
            "measured_plantgeom" => Dict(
                string(name) => value for
                (name, value) in pairs(reference_metrics)
            ),
        )
    end
    if continuation_snapshot !== nothing
        record["continuation_audit"] = Dict(
            "horizon" => continuation_snapshot.horizon,
            "realized_architecture" => Dict(
                string(name) => value for
                (name, value) in pairs(late_architecture_metrics(continuation_snapshot))
            ),
        )
    end
    open(path, "w") do io
        TOML.print(io, record; sorted=true)
    end
    return path
end
