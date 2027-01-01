import AMAPSim
using SHA
using TOML

const LEGACY_PLUGIN_NAMES = (
    "AxeBendingTorsionPlugin",
    "F",
    "FwholePlant",
    "GLAmapSim",
    "PTE",
    "WindPlugin",
    "browse",
    "clink",
    "crownShrink",
    "light",
    "palmPlugin",
    "physiomeca",
    "pinalep",
    "profs",
    "rootPlugin",
    "timidity",
    "vlight",
    "Diffusion",
    "ExtractBiomass",
    "GL1",
    "Glds2",
    "LightThroughVoxels",
    "PipeModel",
    "PlantVolume",
    "RecordLog",
    "Thinning",
    "pruner",
    "OutputForestry",
    "OutputGlds",
    "OutputLineTree",
    "OutputLineTreeAmapsim",
    "OutputLineTreeNatfx",
    "OutputMtg",
    "OutputMtgAmapsim",
    "OutputMtgPipe",
    "OutputObj",
    "OutputProfile",
    "OutputRawGlds",
    "OutputVoxelSpace",
)

const LEGACY_COMMAND_MARKERS = (
    "-sGeomSimplification",
    "-STopoSimplification",
    "-deltaDelta",
    "-g[step]",
    "-gl[step]",
    "-a[step]",
    "-n[step]",
    "-oOutputFileName",
    "-cModule",
    "-eModuleData",
    "-foCustomOutputFormat",
    "-fsstep",
    "-swap",
    "-posx",
    "-posy",
    "-posz",
    "-begin",
    "`-h`",
    "MIRScript",
    "gaspcp aerial root",
)

function local_reference_path(html_path::AbstractString, reference::AbstractString)
    startswith(reference, "//") && return nothing
    occursin(r"^[A-Za-z][A-Za-z0-9+.-]*:", reference) && return nothing
    startswith(reference, "#") && return nothing

    path = first(split(first(split(reference, '#')), '?'))
    isempty(path) && return nothing
    startswith(path, "/") && error("Root-relative documentation asset is not portable: $reference")
    return normpath(joinpath(dirname(html_path), path))
end

function check_release_fixture_ledger(docs_root=@__DIR__)
    package_root = normpath(joinpath(docs_root, ".."))
    fixture_root = joinpath(package_root, "test", "fixtures")
    index_path = joinpath(fixture_root, "index.toml")
    release_source_path = joinpath(docs_root, "src", "92-release-checklist.md")
    isfile(release_source_path) || error(
        "Release-checklist source is missing: $release_source_path",
    )
    release_source = read(release_source_path, String)

    verifier_path = joinpath(package_root, "test", "fixture_integrity.jl")
    workflow_path = joinpath(
        package_root,
        ".github",
        "workflows",
        "ReusableTest.yml",
    )
    isfile(verifier_path) || error("Fixture-integrity verifier is missing")
    isfile(workflow_path) || error("Reusable core workflow is missing")
    verifier_source = read(verifier_path, String)
    workflow_source = read(workflow_path, String)
    occursin("fixture snapshots must be written outside", verifier_source) ||
        error("Fixture verifier does not protect the immutable fixture tree")
    for marker in (
        "test/fixture_integrity.jl snapshot",
        "test/fixture_integrity.jl verify",
        "amapsim-fixture-snapshot.toml",
    )
        occursin(marker, workflow_source) || error(
            "Reusable core workflow is missing fixture evidence marker: $marker",
        )
    end

    index_hash = bytes2hex(SHA.sha256(read(index_path)))
    occursin(index_hash, release_source) || error(
        "Release checklist does not record current fixture-index hash $index_hash",
    )

    index = TOML.parsefile(index_path)
    for row in index["fixtures"]
        manifest_hash = row["manifest_sha256"]
        occursin(manifest_hash, release_source) || error(
            "Release checklist does not record manifest hash for $(row["case_name"])",
        )
        manifest = TOML.parsefile(joinpath(fixture_root, row["manifest"]))
        for field in ("parameter_sha256", "expected_sha256")
            occursin(manifest[field], release_source) || error(
                "Release checklist does not record $field for $(row["case_name"])",
            )
        end
    end
    return length(index["fixtures"])
end

function check_workflow_environment_evidence(docs_root=@__DIR__)
    package_root = normpath(joinpath(docs_root, ".."))
    helper_path = joinpath(package_root, "dev", "record_environment.jl")
    isfile(helper_path) || error("Julia environment-evidence helper is missing")
    helper_source = read(helper_path, String)
    for marker in (
        "format_version =",
        "versioninfo(io)",
        "Pkg.PKGMODE_MANIFEST",
    )
        occursin(marker, helper_source) || error(
            "Environment-evidence helper is missing marker: $marker",
        )
    end

    requirements = (
        (
            "ReusableTest.yml",
            ("dev/record_environment.jl", "amapsim-environment.txt"),
        ),
        (
            "ReusableCLITest.yml",
            ("dev/record_environment.jl", "amapsim-cli-environment.txt"),
        ),
        (
            "ReusableExtensionTest.yml",
            ("dev/record_environment.jl", "amapsim-extension-environment.txt"),
        ),
        (
            "Docs.yml",
            ("dev/record_environment.jl", "amapsim-docs-environment.txt"),
        ),
        (
            "ReusableReferenceHarnessTest.yml",
            ("amapsim-reference-environment.json", "stdlib_only"),
        ),
        (
            "ReusableBenchmarkTest.yml",
            (
                "dev/record_environment.jl",
                "amapsim-benchmark-environment.txt",
                "amapsim-benchmark-smoke.toml",
            ),
        ),
    )
    workflow_root = joinpath(package_root, ".github", "workflows")
    for (name, markers) in requirements
        path = joinpath(workflow_root, name)
        isfile(path) || error("Environment-evidence workflow is missing: $name")
        source = read(path, String)
        for marker in (
            markers...,
            "if: \${{ always() }}",
            "actions/upload-artifact@v7",
            "if-no-files-found: error",
        )
            occursin(marker, source) || error(
                "$name is missing environment-evidence marker: $marker",
            )
        end
    end
    return length(requirements)
end

const COFFEE_RECORD_PATH = "src/coffee-assets/coffee-example-record.toml"

const COFFEE_AUTHORED_VECTORS = Set((
    "src/coffee-assets/coffee-observation-to-geometry.svg",
    "src/coffee-assets/coffee-parameter-curves.svg",
))

const COFFEE_GENERATED_SVG_SPECS = Dict(
    "coffee-comparison-front.svg" => (
        horizon="5.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="front",
        azimuth=0.0,
        elevation=0.12,
    ),
    "coffee-comparison-perspective.svg" => (
        horizon="5.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="perspective",
        azimuth=0.78,
        elevation=0.38,
    ),
    "coffee-comparison-side.svg" => (
        horizon="5.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="side",
        azimuth=1.5707963267948966,
        elevation=0.12,
    ),
    "coffee-comparison-top.svg" => (
        horizon="5.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="top",
        azimuth=0.0,
        elevation=1.5407963267948965,
    ),
    "coffee-final-front.svg" => (
        horizon="3.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="front",
        azimuth=0.0,
        elevation=0.12,
    ),
    "coffee-final-perspective.svg" => (
        horizon="3.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="perspective",
        azimuth=0.78,
        elevation=0.38,
    ),
    "coffee-final-side.svg" => (
        horizon="3.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="side",
        azimuth=1.5707963267948966,
        elevation=0.12,
    ),
    "coffee-final-top.svg" => (
        horizon="3.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="top",
        azimuth=0.0,
        elevation=1.5407963267948965,
    ),
    "coffee-horizon-1.svg" => (
        horizon="1.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="stage",
        azimuth=0.78,
        elevation=0.38,
    ),
    "coffee-horizon-2.svg" => (
        horizon="2.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="stage",
        azimuth=0.78,
        elevation=0.38,
    ),
    "coffee-horizon-3.svg" => (
        horizon="3.0",
        seed="2026",
        renderer="render_snapshot/vector-svg-v1",
        camera="stage",
        azimuth=0.78,
        elevation=0.38,
    ),
    "coffee-plantgeom-reference-front.svg" => (
        horizon="not_applicable",
        seed="not_applicable",
        renderer="render_plantgeom_reference/vector-svg-v1",
        camera="front",
        azimuth=0.0,
        elevation=0.12,
    ),
    "coffee-plantgeom-reference-perspective.svg" => (
        horizon="not_applicable",
        seed="not_applicable",
        renderer="render_plantgeom_reference/vector-svg-v1",
        camera="perspective",
        azimuth=0.78,
        elevation=0.38,
    ),
)

const COFFEE_PNG_SOURCES = Dict(
    "src/coffee-assets/coffee-comparison-front.png" =>
        "src/coffee-assets/coffee-comparison-front.svg",
    "src/coffee-assets/coffee-comparison-perspective.png" =>
        "src/coffee-assets/coffee-comparison-perspective.svg",
    "src/coffee-assets/coffee-final-perspective.png" =>
        "src/coffee-assets/coffee-final-perspective.svg",
    "src/coffee-assets/coffee-plantgeom-reference-front.png" =>
        "src/coffee-assets/coffee-plantgeom-reference-front.svg",
    "src/coffee-assets/coffee-plantgeom-reference-perspective.png" =>
        "src/coffee-assets/coffee-plantgeom-reference-perspective.svg",
)

function _documentation_asset_sha256(path::AbstractString)
    return bytes2hex(SHA.sha256(read(path)))
end

function _png_dimensions(path::AbstractString)
    bytes = read(path)
    signature = UInt8[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]
    length(bytes) >= 24 && bytes[1:8] == signature || error(
        "Invalid or truncated PNG asset: $path",
    )
    String(bytes[13:16]) == "IHDR" || error("PNG asset has no leading IHDR chunk: $path")
    width = sum(Int(bytes[16 + index]) << (8 * (4 - index)) for index in 1:4)
    height = sum(Int(bytes[20 + index]) << (8 * (4 - index)) for index in 1:4)
    return (width=width, height=height)
end

function _installed_package_root(package_name::String)
    source_path = Base.find_package(package_name)
    isnothing(source_path) && error(
        "The active environment must resolve $package_name to validate its assets",
    )
    return dirname(dirname(source_path))
end

function _check_coffee_asset_provenance(
    rows_by_path::Dict{String,Dict{String,Any}},
    docs_root::AbstractString,
)
    package_root = normpath(joinpath(docs_root, ".."))
    coffee_root = joinpath(package_root, "examples", "coffee")
    release_source = read(joinpath(docs_root, "src", "92-release-checklist.md"), String)
    record_row = rows_by_path[COFFEE_RECORD_PATH]
    get(record_row, "provenance_kind", nothing) == "generation_record" || error(
        "Coffee generation record must use provenance_kind=generation_record",
    )
    get(record_row, "record_schema_version", nothing) == 3 || error(
        "Coffee ledger entry must pin generation-record schema 3",
    )

    record_path = joinpath(docs_root, COFFEE_RECORD_PATH)
    record = TOML.parsefile(record_path)
    get(record, "schema_version", nothing) == 3 || error(
        "Coffee generation record schema_version must be 3",
    )
    get(record, "canonical_seed", nothing) == 2026 || error(
        "Coffee generation record must pin canonical seed 2026",
    )
    get(record, "developmental_horizons", nothing) == [1, 2, 3] || error(
        "Coffee generation record must pin developmental horizons 1, 2, and 3",
    )

    driver_path = joinpath(coffee_root, "run.jl")
    driver_hash = _documentation_asset_sha256(driver_path)
    get(record, "driver_sha256", nothing) == driver_hash ||
        error("Coffee generation record driver hash does not match examples/coffee/run.jl")
    occursin(driver_hash, release_source) || error(
        "Release checklist does not record the live coffee driver hash",
    )

    expected_source_files = Dict(
        "entrypoint" => "driver.jl",
        "workflow" => "workflow.jl",
        "run" => "run.jl",
        "profile" => "coffee_profile.jl",
        "traits_geometry" => "coffee_traits_geometry.jl",
        "validation" => "coffee_validation.jl",
        "report" => "coffee_report.jl",
    )
    source_files = get(record, "source_files", nothing)
    source_files isa Dict || error(
        "Coffee generation record is missing split source-file evidence",
    )
    sort!(collect(keys(source_files))) == sort!(collect(keys(expected_source_files))) ||
        error("Coffee generation record must contain exactly seven split source files")
    for (name, relative_path) in expected_source_files
        entry = get(source_files, name, nothing)
        entry isa Dict || error(
            "Coffee generation record is missing source-file evidence for $name",
        )
        get(entry, "relative_path", nothing) == relative_path || error(
            "Coffee source-file evidence for $name has an unexpected relative path",
        )
        live_hash = _documentation_asset_sha256(joinpath(coffee_root, relative_path))
        get(entry, "sha256", nothing) == live_hash || error(
            "Coffee source-file hash for $relative_path does not match the live file",
        )
        release_row = "| `examples/coffee/$relative_path` | `$live_hash` |"
        occursin(release_row, release_source) || error(
            "Release checklist does not record the live coffee source $relative_path",
        )
    end

    project_files = record["environment"]["project_files"]
    for filename in ("Project.toml", "Manifest.toml")
        entry = get(project_files, filename, nothing)
        entry isa Dict || error("Coffee generation record is missing $filename evidence")
        get(entry, "relative_path", nothing) == filename || error(
            "Coffee generation record has an unexpected $filename relative path",
        )
        live_hash = _documentation_asset_sha256(joinpath(coffee_root, filename))
        get(entry, "sha256", nothing) == live_hash || error(
            "Coffee generation record $filename hash does not match the live example",
        )
        occursin(live_hash, release_source) || error(
            "Release checklist does not record the live coffee $filename hash",
        )
    end

    leaf_source = record["leaf_reference_mesh"]["source"]
    leaf_relative_path = get(leaf_source, "relative_path", nothing)
    leaf_relative_path == "geometry/coffee_leaf_reference.jl" || error(
        "Coffee generation record has an unexpected leaf reference source",
    )
    live_leaf_hash = _documentation_asset_sha256(joinpath(coffee_root, leaf_relative_path))
    get(leaf_source, "sha256", nothing) == live_leaf_hash || error(
        "Coffee generation record leaf-reference hash does not match the live source",
    )
    occursin(live_leaf_hash, release_source) || error(
        "Release checklist does not record the live coffee leaf-reference hash",
    )

    plantgeom_record = record["plantgeom_coffee_opf"]
    get(plantgeom_record, "package", nothing) == "PlantGeom" || error(
        "Coffee generation record must identify the PlantGeom source package",
    )
    plantgeom_relative_path = get(plantgeom_record, "relative_path", nothing)
    plantgeom_relative_path == "test/files/coffee.opf" || error(
        "Coffee generation record has an unexpected PlantGeom OPF path",
    )
    plantgeom_root = _installed_package_root("PlantGeom")
    plantgeom_opf = joinpath(plantgeom_root, plantgeom_relative_path)
    isfile(plantgeom_opf) || error("Pinned PlantGeom coffee OPF is missing: $plantgeom_opf")
    live_plantgeom_hash = _documentation_asset_sha256(plantgeom_opf)
    get(plantgeom_record, "sha256", nothing) == live_plantgeom_hash || error(
        "Coffee generation record PlantGeom OPF hash does not match the installed source",
    )
    occursin(live_plantgeom_hash, release_source) || error(
        "Release checklist does not record the live PlantGeom coffee OPF hash",
    )

    productions = get(record, "effective_lateral_productions", nothing)
    productions isa Vector || error(
        "Coffee generation record is missing effective lateral productions",
    )
    realized_symbols = [
        (row["lateral_production_index"], row["organ_symbol"])
        for row in productions
    ]
    realized_symbols == [(1, "Internode"), (2, "Internode"), (3, "Leaf")] || error(
        "Coffee generation record must pin organ symbols [Internode, Internode, Leaf]",
    )

    artifact_rows = get(record, "artifacts", nothing)
    artifact_rows isa Dict || error("Coffee generation record is missing artifacts")
    svg_artifacts = Set(
        name for name in keys(artifact_rows) if endswith(name, ".svg")
    )
    svg_artifacts == Set(keys(COFFEE_GENERATED_SVG_SPECS)) || error(
        "Coffee generation record must contain exactly the 13 retained SVG artifacts",
    )

    renderings = get(record, "svg_renderings", nothing)
    renderings isa Vector && length(renderings) == 13 || error(
        "Coffee generation record must contain exactly 13 SVG renderings",
    )
    rendering_paths = [row["relative_path"] for row in renderings]
    allunique(rendering_paths) || error("Coffee SVG rendering paths must be unique")
    Set(rendering_paths) == Set(keys(COFFEE_GENERATED_SVG_SPECS)) || error(
        "Coffee generation record SVG rendering set is incomplete or contains extras",
    )

    for rendering in renderings
        filename = rendering["relative_path"]
        spec = COFFEE_GENERATED_SVG_SPECS[filename]
        ledger_path = "src/coffee-assets/$filename"
        row = rows_by_path[ledger_path]
        get(row, "provenance_kind", nothing) == "generated_vector" || error(
            "$ledger_path must use provenance_kind=generated_vector",
        )
        get(row, "record_path", nothing) == COFFEE_RECORD_PATH || error(
            "$ledger_path must point to the coffee generation record",
        )

        resolved = joinpath(docs_root, ledger_path)
        artifact = artifact_rows[filename]
        actual_hash = _documentation_asset_sha256(resolved)
        expected_hash = row["sha256"]
        get(artifact, "sha256", nothing) == expected_hash || error(
            "$filename artifact hash does not match the asset ledger",
        )
        get(artifact, "bytes", nothing) == filesize(resolved) || error(
            "$filename artifact byte count does not match the retained file",
        )
        recorded_hash = get(rendering, "sha256", nothing)
        recorded_hash == expected_hash && expected_hash == actual_hash || error(
            "$filename rendering, ledger, and retained hashes differ",
        )
        get(rendering, "format", nothing) == "SVG vector" || error(
            "$filename must be recorded as an SVG vector rendering",
        )
        get(rendering, "horizon", nothing) == spec.horizon || error(
            "$filename has an unexpected developmental horizon",
        )
        get(rendering, "seed", nothing) == spec.seed || error(
            "$filename has an unexpected seed",
        )
        get(rendering, "renderer", nothing) == spec.renderer || error(
            "$filename has an unexpected renderer",
        )
        dimensions = rendering["dimensions"]
        get(dimensions, "width_px", nothing) == 820 &&
            get(dimensions, "height_px", nothing) == 900 || error(
            "$filename must retain the recorded 820 by 900 SVG dimensions",
        )
        camera = rendering["camera"]
        get(camera, "name", nothing) == spec.camera &&
            get(camera, "azimuth_radians", nothing) == spec.azimuth &&
            get(camera, "elevation_radians", nothing) == spec.elevation || error(
            "$filename has unexpected camera metadata",
        )
    end

    for path in COFFEE_AUTHORED_VECTORS
        row = rows_by_path[path]
        get(row, "provenance_kind", nothing) == "authored_vector" || error(
            "$path must be classified as authored_vector",
        )
        haskey(row, "record_path") && error(
            "$path is authored explanatory artwork, not a recorded simulation rendering",
        )
    end

    for (png_path, source_path) in COFFEE_PNG_SOURCES
        row = rows_by_path[png_path]
        source_row = rows_by_path[source_path]
        get(row, "provenance_kind", nothing) == "derived_raster" || error(
            "$png_path must use provenance_kind=derived_raster",
        )
        get(row, "source_path", nothing) == source_path || error(
            "$png_path has an unexpected source_path",
        )
        get(row, "source_sha256", nothing) == source_row["sha256"] || error(
            "$png_path source hash does not match its registered SVG",
        )
        get(row, "reproducible", nothing) === false || error(
            "$png_path must explicitly reject byte-reproducibility",
        )
        # Validate the recorded protocol without tying future reviews to old host versions.
        platform = get(row, "rasterization_platform", nothing)
        platform isa AbstractString &&
            occursin(r"^macOS [0-9]+(?:\.[0-9]+){1,2}$", platform) || error(
            "$png_path must record the reviewed macOS rasterization platform",
        )
        command = get(row, "rasterization_command", nothing)
        command isa AbstractString || error(
            "$png_path must record the exact Quick Look invocation",
        )
        arguments = split(command)
        length(arguments) == 7 &&
            arguments[1:5] == ["/usr/bin/qlmanage", "-t", "-s", "1600", "-o"] &&
            startswith(normpath(arguments[6]), "/private/tmp/") &&
            startswith(normpath(arguments[7]), "/private/tmp/") &&
            basename(arguments[7]) == basename(source_path) || error(
            "$png_path must record the exact Quick Look invocation",
        )
        get(row, "rasterization_output_name", nothing) ==
            basename(source_path) * ".png" || error(
            "$png_path must record the promoted Quick Look .svg.png output name",
        )
        get(row, "width_px", nothing) == 1600 &&
            get(row, "height_px", nothing) == 1600 || error(
            "$png_path must record its reviewed 1600 by 1600 dimensions",
        )
        _png_dimensions(joinpath(docs_root, png_path)) == (width=1600, height=1600) ||
            error("$png_path PNG header does not match its recorded dimensions")
        _documentation_asset_sha256(joinpath(docs_root, source_path)) ==
            source_row["sha256"] || error(
            "$png_path source SVG no longer matches its registered hash",
        )
    end

    return nothing
end

function check_documentation_asset_ledger(docs_root=@__DIR__)
    ledger_path = joinpath(docs_root, "assets.toml")
    isfile(ledger_path) || error("Documentation asset ledger is missing")
    ledger = TOML.parsefile(ledger_path)
    get(ledger, "schema_version", nothing) == 2 || error(
        "Documentation asset ledger schema_version must be 2",
    )
    asset_roots = get(ledger, "asset_roots", nothing)
    asset_roots == ["src/assets", "src/coffee-assets"] || error(
        "Documentation asset roots must be exactly src/assets and src/coffee-assets",
    )
    rows = get(ledger, "assets", nothing)
    rows isa Vector && length(rows) == 97 || error(
        "Documentation asset ledger must contain exactly 97 assets",
    )

    resolved_roots = Dict{String,String}()
    for root in asset_roots
        isabspath(root) && error("Documentation asset roots must be relative")
        normalized = replace(normpath(root), '\\' => '/')
        normalized == root || error("Documentation asset root must be normalized: $root")
        resolved = normpath(joinpath(docs_root, root))
        isdir(resolved) || error("Documentation asset root is missing: $root")
        resolved_roots[root] = realpath(resolved)
    end

    registered = String[]
    rows_by_path = Dict{String,Dict{String,Any}}()
    release_source = read(joinpath(docs_root, "src", "92-release-checklist.md"), String)
    for (index, row) in enumerate(rows)
        context = "assets[$index]"
        path = get(row, "path", nothing)
        path isa AbstractString && !isempty(path) || error(
            "$context.path must be a non-empty string",
        )
        isabspath(path) && error("$context.path must be relative")
        normalized = replace(normpath(path), '\\' => '/')
        normalized == path || error("$context.path must be normalized")
        matching_roots = filter(
            root -> startswith(normalized, root * "/"),
            asset_roots,
        )
        length(matching_roots) == 1 || error(
            "$context.path must remain under exactly one registered asset root",
        )
        asset_root = only(matching_roots)
        resolved = normpath(joinpath(docs_root, normalized))
        isfile(resolved) || error("$context.path does not resolve to a file")
        within = relpath(realpath(resolved), resolved_roots[asset_root])
        (within == ".." || startswith(within, ".." * string(Base.Filesystem.path_separator))) &&
            error("$context.path escapes $asset_root")

        expected_hash = get(row, "sha256", nothing)
        expected_hash isa AbstractString && occursin(r"^[0-9a-f]{64}$", expected_hash) ||
            error("$context.sha256 must be a lowercase SHA-256 digest")
        actual_hash = _documentation_asset_sha256(resolved)
        actual_hash == expected_hash || error(
            "$context SHA-256 mismatch: expected $expected_hash, got $actual_hash",
        )
        occursin(normalized, release_source) || error(
            "Release checklist does not inventory documentation asset $normalized",
        )
        occursin(expected_hash, release_source) || error(
            "Release checklist does not record current documentation asset hash $expected_hash",
        )
        expected_license = if normalized == "src/assets/historical/growth.wasm"
            "GPL-3.0-or-later"
        elseif get(row, "provenance_kind", "") == "organ_meshes"
            "CC-BY-4.0"
        else
            "MIT"
        end
        get(row, "license", nothing) == expected_license || error(
            "$context.license must record $expected_license",
        )
        get(row, "media_type", nothing) isa AbstractString || error(
            "$context.media_type must be recorded",
        )
        for field in (
            "provenance_kind",
            "publication_status",
            "provenance",
            "redistribution",
        )
            value = get(row, field, nothing)
            value isa AbstractString && !isempty(value) || error(
                "$context.$field must be a non-empty string",
            )
        end
        push!(registered, normalized)
        rows_by_path[normalized] = row
    end
    allunique(registered) || error("Documentation asset paths must be unique")

    actual = sort!(reduce(vcat, [
        [
            replace(relpath(joinpath(root, file), docs_root), '\\' => '/')
            for (root, _, files) in walkdir(joinpath(docs_root, asset_root))
            for file in files
            if isfile(joinpath(root, file))
        ]
        for asset_root in asset_roots
    ]))
    sort!(registered) == actual || error(
        "Documentation asset ledger does not match the registered asset roots: " *
        "registered=$(sort!(registered)), actual=$actual",
    )

    expected_coffee_paths = union(
        Set("src/coffee-assets/$name" for name in keys(COFFEE_GENERATED_SVG_SPECS)),
        COFFEE_AUTHORED_VECTORS,
        Set(keys(COFFEE_PNG_SOURCES)),
        Set((COFFEE_RECORD_PATH,)),
    )
    actual_coffee_paths = Set(filter(
        path -> startswith(path, "src/coffee-assets/"),
        registered,
    ))
    actual_coffee_paths == expected_coffee_paths || error(
        "Coffee asset ledger must contain exactly 13 generated SVGs, two authored SVGs, " *
        "five derived PNGs, and one generation record",
    )
    all(
        get(rows_by_path[path], "publication_status", nothing) ==
            "reviewed"
        for path in expected_coffee_paths
    ) || error("Every coffee asset must retain reviewed status")

    _check_coffee_asset_provenance(rows_by_path, docs_root)
    return length(rows)
end

function check_legacy_boundary_source(docs_root=@__DIR__)
    boundary_path = joinpath(docs_root, "src", "91-legacy-boundaries.md")
    isfile(boundary_path) || error("Legacy-boundary source is missing: $boundary_path")
    source = read(boundary_path, String)

    for command in LEGACY_COMMAND_MARKERS
        occursin(command, source) || error(
            "Legacy-boundary page does not classify historical command $command",
        )
    end
    for plugin in LEGACY_PLUGIN_NAMES
        occursin("`$plugin`", source) || error(
            "Legacy-boundary page does not inventory archived plugin $plugin",
        )
    end
    occursin("No binary plugin compatibility", source) || error(
        "Legacy-boundary page is missing the binary-compatibility warning",
    )
    return (commands=length(LEGACY_COMMAND_MARKERS), plugins=length(LEGACY_PLUGIN_NAMES))
end

function check_static_export(build_dir=joinpath(@__DIR__, "build"))
    isdir(build_dir) || error("Documentation build directory does not exist: $build_dir")

    html_files = sort!(filter(
        path -> endswith(path, ".html"),
        [joinpath(root, file) for (root, _, files) in walkdir(build_dir) for file in files],
    ))
    isempty(html_files) && error("Static export contains no HTML pages")

    # PlantGeom exports a standalone HTML app. Its links still need checking.
    library = joinpath(build_dir, "organ-library", "index.html")
    isfile(library) || error("Missing PlantGeom organ library: $library")
    binary_references = String[]
    for html_path in html_files
        html = read(html_path, String)
        html_path == library || occursin(r"Bonito\.init_session\([^;]*,\s*false\);"s, html) || error(
            "Bonito page is not initialized as a static session: $html_path",
        )

        for matched in eachmatch(r"(?:href|src)=[\"']([^\"']+)[\"']", html)
            target = local_reference_path(html_path, matched.captures[1])
            isnothing(target) || ispath(target) || error(
                "Missing local static asset $(matched.captures[1]) referenced by $html_path",
            )
        end

        for matched in eachmatch(r"Bonito\.fetch_binary\([\"']([^\"']+)[\"']\)", html)
            target = local_reference_path(html_path, matched.captures[1])
            isnothing(target) && error("Bonito binary reference must be local in $html_path")
            isfile(target) || error("Missing Bonito binary state $target")
            push!(binary_references, target)
        end
    end

    isempty(binary_references) && error("Static export contains no serialized Bonito state")

    home_path = joinpath(build_dir, "index.html")
    isfile(home_path) || error("Static export is missing the documentation home page")
    home_html = read(home_path, String)
    occursin("class=\"VPHome\"", home_html) || error(
        "Documentation home page does not use Bonito's landing-page layout",
    )
    occursin("Grow a plant from the bud up", home_html) || error(
        "Documentation home page is missing its hero message",
    )
    occursin("class=\"VPFeatures\"", home_html) || error(
        "Documentation home page contains no feature cards",
    )
    occursin("assets/amapsim-architecture.svg", home_html) && error(
        "Keep the oversized architecture illustration off the home page",
    )
    occursin("12-native-quickstart.html", home_html) || error(
        "Documentation home page does not link the native API quickstart",
    )
    occursin("assets/coffee-final.webp", home_html) || error(
        "Documentation home page is missing its generated plant example",
    )

    for target in ("first-plant.html", "gallery.html", "assets/guide.js", "assets/guide.css")
        occursin(target, home_html) || error("Home is missing $target")
    end
    catalogue = read(joinpath(build_dir, "catalogue.html"), String)
    for field in AMAPSim.Modeling.legacy_parameter_schema()
        occursin(string(field.legacy_name), catalogue) || error("Missing $(field.name)")
    end
    lab = read(joinpath(build_dir, "branching-lab.html"), String)
    for field in ("id=\"tree-max\"", "assets/motion/timeline.js", "id=\"branching-lab\"", "assets/branching/lab.js", "assets/branching/lab.css",
                  "assets/motion/surface.js", "id=\"tree-wind\"", "value=\"E\"", "data-view=\"plant\"",
                  "value=\"G\"", "tree-bud-note", "read-coffee.html?step=timing#reading-lab",
                  "data-view=\"skeleton\"", "data-view=\"wood\"")
        occursin(field, lab) || error("Missing branching lab element: $field")
    end
    for name in ("lab.js", "lab.css", "model.mjs", "tree.wasm", "geometry.mjs", "organs.json")
        asset = joinpath("assets", "branching", name)
        read(joinpath(build_dir, asset)) == read(joinpath(@__DIR__, "src", asset)) ||
            error("Altered branching lab asset: $asset")
    end

    for (page, species) in (("cherry","merisier"),("rauh","rauh"))
        content = read(joinpath(build_dir, page*".html"), String)
        for field in ("data-species=\"$species\"", "id=\"tree-seed\"", "id=\"tree-max\"", "assets/motion/timeline.js", "id=\"growth-$species\"",
                      "assets/branching/lab.js", "assets/motion/surface.js")
            occursin(field,content) || error("Missing $species element: $field")
        end
        for id in ("tree-branching", "tree-insertion", "tree-branches")
            occursin("id=\"$id\"",content) == (species == "rauh") ||
                error("Unexpected $id control state on $page")
        end
    end
    for name in ("growth.wasm", "model.mjs", "merisier.json", "rauh.json",
                 "feumeri2.json", "feulit2.json", "fleu101.json")
        asset = joinpath("assets", "historical", name)
        read(joinpath(build_dir,asset)) == read(joinpath(@__DIR__, "src",asset)) ||
            error("Altered historical plant asset: $asset")
    end
    reading = read(joinpath(build_dir, "read-coffee.html"), String)
    for field in ("reading-lab", "read-stage", "read-file", "lesson.mjs", "reading.css",
                  "trace-sheet.csv", "calibrate.html", "52-coffee-parameterization.html",
                  "branching-lab.html?example=bud#branching-lab","syllepsis","prolepsis")
        occursin(field, reading) || error("Missing coffee lesson element: $field")
    end
    for name in ("apex.mjs", "reading.mjs", "lesson.mjs", "coffee-skeletons.mjs",
                 "reading.css", "trace-sheet.csv")
        asset = joinpath("assets", "branching", name)
        read(joinpath(build_dir, asset)) == read(joinpath(@__DIR__, "src", asset)) ||
            error("Altered coffee lesson asset: $asset")
    end
    tutorial = read(joinpath(build_dir,"calibrate.html"),String)
    for field in ("calibration.mjs", "calibration.csv", "tree-fitted.fpa", "calibration-lab",
                  "branching-lab.html?example=fit#branching-lab")
        occursin(field,tutorial) || error("Missing calibration exercise element: $field")
    end

    gallery = read(joinpath(build_dir, "gallery.html"), String)
    for field in ("motion-stage", "motion-grow", "motion-max", "assets/motion/timeline.js",
                  "plant-motion", "stem-bend", "leaf-bend", "wind-toggle",
                  "assets/motion/surface.js", "assets/motion/viewer.js")
        occursin(field, gallery) || error("Missing 3D gallery control or script: $field")
    end
    for name in ("coffee", "rauh", "merisier", "CheryTree", "Coco", "fagus", "eucapf2", "pinmar", "pinoir")
        occursin("value=\"$name\"", gallery) || error("Missing 3D plant: $name")
        isfile(joinpath(build_dir, "assets", "motion", "$name.js")) || error("Missing scene: $name")
        for suffix in (".webp", "-final.webp")
            isfile(joinpath(build_dir, "assets", name * suffix)) || error("Missing frame set for $name")
        end
    end

    editor_path = joinpath(build_dir, "66-native-editor.html")
    isfile(editor_path) || error(
        "Static export is missing the native scene editor page: $editor_path",
    )
    editor_html = read(editor_path, String)
    occursin("amapsim-scene-editor", editor_html) || error(
        "Native scene editor page contains no exported editor application",
    )
    occursin("Read-only static export", editor_html) || error(
        "Native scene editor page is missing its no-backend fallback",
    )
    occursin("Explicitly unavailable", editor_html) || error(
        "Native scene editor page does not expose unavailable model extensions",
    )

    interactive_path = joinpath(build_dir, "65-interactive-visualization.html")
    isfile(interactive_path) || error(
        "Static export is missing the interactive visualization page: $interactive_path",
    )
    interactive_html = read(interactive_path, String)
    occursin("WGLMakie.bundled", interactive_html) || error(
        "Interactive visualization page contains no bundled WGLMakie application",
    )
    occursin("<canvas", interactive_html) || error(
        "Interactive visualization page contains no WebGL canvas",
    )
    occursin("geometric_lengths", interactive_html) || error(
        "Interactive visualization page contains no deterministic numerical fallback",
    )
    occursin("Bonito.fetch_binary", interactive_html) || error(
        "Interactive visualization page contains no serialized Bonito state",
    )

    yearly_source_path = joinpath(@__DIR__, "src", "58-yearly-light-coupling.md")
    isfile(yearly_source_path) || error(
        "Yearly AMAPSim × ArchimedLight tutorial source is missing: $yearly_source_path",
    )
    yearly_source = read(yearly_source_path, String)
    occursin("```@example", yearly_source) && error(
        "The yearly light tutorial must not execute the expensive simulation during the docs build",
    )
    yearly_path = joinpath(build_dir, "58-yearly-light-coupling.html")
    isfile(yearly_path) || error(
        "Static export is missing the yearly light tutorial: $yearly_path",
    )
    yearly_html = read(yearly_path, String)
    for marker in (
        "A year of growth and daily light interception",
        "amapsim-archimedlight-year.mp4",
        "amapsim-archimedlight-year-daily.csv",
        "amapsim-archimedlight-year-run.toml",
    )
        occursin(marker, yearly_html) || error(
            "Yearly light tutorial is missing generated-output marker: $marker",
        )
    end

    release_path = joinpath(build_dir, "92-release-checklist.html")
    isfile(release_path) || error(
        "Static export is missing the release checklist: $release_path",
    )
    release_html = read(release_path, String)
    occursin("Release-readiness checklist", release_html) || error(
        "Release-checklist page is missing its title",
    )
    for text in ("Limits of the scientific validation", "independent field observations")
        occursin(text, release_html) || error(
            "Release checklist is missing the scientific validation caveat: $text",
        )
    end
    fixture_count = check_release_fixture_ledger()
    workflow_evidence_count = check_workflow_environment_evidence()
    documentation_asset_count = check_documentation_asset_ledger()

    legacy_path = joinpath(build_dir, "91-legacy-boundaries.html")
    isfile(legacy_path) || error(
        "Static export is missing the legacy-boundary page: $legacy_path",
    )
    legacy_html = read(legacy_path, String)
    occursin("Legacy command-line and plugin boundaries", legacy_html) || error(
        "Legacy-boundary page is missing its title",
    )
    occursin("No binary plugin compatibility", legacy_html) || error(
        "Legacy-boundary page is missing its binary-compatibility warning",
    )
    legacy_count = check_legacy_boundary_source()
    documentation_asset_label =
        documentation_asset_count == 1 ? "asset" : "assets"

    println(
        "Validated $(length(html_files)) static HTML pages and " *
        "$(length(unique(binary_references))) Bonito state files, including the " *
        "landing page, native editor fallback, WGLMakie visualization, release checklist, " *
        "$(legacy_count.commands) legacy command markers, " *
        "$(legacy_count.plugins) archived plugin names, and " *
        "$fixture_count fixture-ledger entries plus " *
        "$documentation_asset_count licensed documentation " *
        "$documentation_asset_label across " *
        "$workflow_evidence_count evidence-producing workflows, in $build_dir",
    )
    return nothing
end

abspath(PROGRAM_FILE) == abspath(@__FILE__) && check_static_export()
