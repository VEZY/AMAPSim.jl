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
            "actions/upload-artifact@v4",
            "if-no-files-found: error",
        )
            occursin(marker, source) || error(
                "$name is missing environment-evidence marker: $marker",
            )
        end
    end
    return length(requirements)
end

function check_documentation_asset_ledger(docs_root=@__DIR__)
    ledger_path = joinpath(docs_root, "assets.toml")
    isfile(ledger_path) || error("Documentation asset ledger is missing")
    ledger = TOML.parsefile(ledger_path)
    get(ledger, "schema_version", nothing) == 1 || error(
        "Documentation asset ledger schema_version must be 1",
    )
    rows = get(ledger, "assets", nothing)
    rows isa Vector && !isempty(rows) || error(
        "Documentation asset ledger must contain at least one asset",
    )

    asset_root = joinpath(docs_root, "src", "assets")
    registered = String[]
    release_source = read(joinpath(docs_root, "src", "92-release-checklist.md"), String)
    for (index, row) in enumerate(rows)
        context = "assets[$index]"
        path = get(row, "path", nothing)
        path isa AbstractString && !isempty(path) || error(
            "$context.path must be a non-empty string",
        )
        isabspath(path) && error("$context.path must be relative")
        normalized = replace(normpath(path), '\\' => '/')
        startswith(normalized, "src/assets/") || error(
            "$context.path must remain under docs/src/assets",
        )
        resolved = normpath(joinpath(docs_root, normalized))
        isfile(resolved) || error("$context.path does not resolve to a file")
        within = relpath(realpath(resolved), realpath(asset_root))
        (within == ".." || startswith(within, ".." * string(Base.Filesystem.path_separator))) &&
            error("$context.path escapes docs/src/assets")

        expected_hash = get(row, "sha256", nothing)
        expected_hash isa AbstractString && occursin(r"^[0-9a-f]{64}$", expected_hash) ||
            error("$context.sha256 must be a lowercase SHA-256 digest")
        actual_hash = bytes2hex(SHA.sha256(read(resolved)))
        actual_hash == expected_hash || error(
            "$context SHA-256 mismatch: expected $expected_hash, got $actual_hash",
        )
        occursin(expected_hash, release_source) || error(
            "Release checklist does not record current documentation asset hash $expected_hash",
        )
        get(row, "license", nothing) == "MIT" || error(
            "$context.license must record the repository MIT license",
        )
        get(row, "media_type", nothing) isa AbstractString || error(
            "$context.media_type must be recorded",
        )
        for field in ("provenance", "redistribution")
            value = get(row, field, nothing)
            value isa AbstractString && !isempty(value) || error(
                "$context.$field must be a non-empty string",
            )
        end
        push!(registered, normalized)
    end
    allunique(registered) || error("Documentation asset paths must be unique")

    actual = sort!([
        replace(relpath(joinpath(root, file), docs_root), '\\' => '/')
        for (root, _, files) in walkdir(asset_root)
        for file in files
        if isfile(joinpath(root, file))
    ])
    sort!(registered) == actual || error(
        "Documentation asset ledger does not match docs/src/assets: " *
        "registered=$(sort!(registered)), actual=$actual",
    )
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

    binary_references = String[]
    for html_path in html_files
        html = read(html_path, String)
        occursin(r"Bonito\.init_session\([^;]*,\s*false\);"s, html) || error(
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
    occursin("Plant architecture, grown from bud-scale rules", home_html) || error(
        "Documentation home page is missing its hero message",
    )
    occursin("class=\"VPFeatures\"", home_html) || error(
        "Documentation home page contains no feature cards",
    )
    occursin("assets/amapsim-architecture.svg", home_html) || error(
        "Documentation home page is missing its architecture illustration",
    )
    occursin("12-native-quickstart.html", home_html) || error(
        "Documentation home page does not link the native API quickstart",
    )
    occursin("coffee-assets/coffee-final-perspective.png", home_html) || error(
        "Documentation home page is missing its generated plant example",
    )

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
    occursin("The first release is not ready yet", release_html) || error(
        "Release-checklist page is missing its current blocker",
    )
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
