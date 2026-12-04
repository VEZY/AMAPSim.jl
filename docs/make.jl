using AMAPSim
using Bonito
using Documenter

DocMeta.setdocmeta!(AMAPSim, :DocTestSetup, :(using AMAPSim); recursive = true)

const home = (
    name = "AMAPSim.jl",
    text = "Plant architecture, grown from bud-scale rules",
    tagline = "Define reusable plant models, compose heterogeneous scenes with " *
              "PlantSimEngine, or bring historical FPA parameters into the same Julia workflow.",
    image = "assets/amapsim-architecture.svg",
    actions = [
        (text = "Define a scene", link = "12-native-quickstart.html", theme = "brand"),
        (
            text = "Open the editor",
            link = "66-native-editor.html",
            theme = "alt",
        ),
        (
            text = "View on GitHub",
            link = "https://github.com/VEZY/AMAPSim.jl",
            theme = "alt",
        ),
    ],
    features = [
        (
            icon = "🌱",
            title = "Stable botanical identities",
            details = "Name axis categories yourself and keep axis, meristem, and growth-unit physiological ages distinct.",
            link = "37-axis-categories.html",
        ),
        (
            icon = "⚙️",
            title = "Replaceable models",
            details = "Attach named applications, override one template, plant, or object, and predeclare biological switching.",
            link = "56-model-replacement.html",
        ),
        (
            icon = "📄",
            title = "Heterogeneous scenes",
            details = "Reuse a template across plants or compile unrelated species and model sets into one runtime.",
            link = "39-templates-and-scenes.html",
        ),
        (
            icon = "🌳",
            title = "Safe model exchange",
            details = "Share versioned TOML backed by an explicit model registry, without evaluating code.",
            link = "44-native-toml.html",
        ),
        (
            icon = "🔬",
            title = "One-way legacy import",
            details = "Read FPA with full provenance while keeping RAP compatibility claims outside the native API.",
            link = "40-parameters.html",
        ),
        (
            icon = "🔗",
            title = "Open Julia ecosystem",
            details = "Compile to PlantSimEngine, reconstruct with PlantGeom, and inspect ordinary MTG and Tables objects.",
            link = "55-architecture-model.html",
        ),
    ],
)

const pages = [
    "Home" => "index.md",
    "Getting started" => "10-getting-started.md",
    "Native API quickstart" => "12-native-quickstart.md",
    "Botanical foundations" => [
        "Reading a plant" => "20-botanical-concepts.md",
        "Growth and branching" => "25-growth-and-branching.md",
        "Architecture through ontogeny" => "30-architecture-and-ontogeny.md",
        "Botany in AMAPSim" => "35-botany-in-amapsim.md",
        "Axis categories and physiological age" => "37-axis-categories.md",
        "Applications and selectors" => "38-applications-and-selectors.md",
        "Plant templates and scenes" => "39-templates-and-scenes.md",
        "Child-axis initiation" => "41-axis-initiation.md",
    ],
    "Model and parameters" => [
        "Parameters and legacy files" => "40-parameters.md",
        "Parameterization workflow" => "42-parameterization-workflow.md",
        "Parameter units" => "43-parameter-units.md",
        "Native TOML exchange" => "44-native-toml.md",
        "Sampling and bud events" => "45-stochastic-events.md",
        "Development kernels" => "47-development-kernels.md",
        "Branching kernels" => "48-branching-kernels.md",
        "Geometry kernels" => "49-geometry-kernels.md",
    ],
    "Worked coffee example" => [
        "Start here: field to model" => "49-coffee-tutorial.md",
        "Part 1 — Observe and specify" => "50-coffee-architecture-review.md",
        "Part 2.1 — Botany to parameters" => "52-coffee-parameterization.md",
        "Part 2.2 — Run the model" => "51-coffee-example.md",
        "Part 2.3 — Validate growth and geometry" => "53-coffee-growth-and-geometry.md",
    ],
    "Architecture and workflows" => [
        "Architecture topology" => "50-topology.md",
        "PlantSimEngine model" => "55-architecture-model.md",
        "Replacing and switching models" => "56-model-replacement.md",
        "Scientific workflow boundary" => "57-scientific-workflows.md",
        "Yearly growth and daily light" => "58-yearly-light-coupling.md",
        "Leaf photosynthesis and allocation" => "59-leaf-photosynthesis-and-allocation.md",
        "Plant input and output" => "60-input-output.md",
        "Command-line application" => "62-command-line.md",
        "Interactive visualization" => "65-interactive-visualization.md",
        "Native scene editor" => "66-native-editor.md",
        "Reference axis and historical workflow" => "67-historical-workflow.md",
    ],
    "Validation and development" => [
        "Validation" => "70-validation.md",
        "Performance" => "75-performance.md",
        "Developer architecture" => "80-developer-architecture.md",
        "Contributing" => "85-contributing.md",
        "Supported and deferred features" => "90-supported-features.md",
        "Legacy command line and plugins" => "91-legacy-boundaries.md",
        "Release checklist" => "92-release-checklist.md",
    ],
    "API reference" => "95-reference.md",
]

makedocs(;
    modules = [AMAPSim],
    checkdocs = :exports,
    authors = "Rémi Vezy <VEZY@users.noreply.github.com>",
    repo = "https://github.com/VEZY/AMAPSim.jl/blob/{commit}{path}#{line}",
    sitename = "AMAPSim.jl",
    format = Bonito.DocumenterBonito(;
        repo = "github.com/VEZY/AMAPSim.jl",
        devbranch = "main",
        devurl = "dev",
        home = home,
        description = "A Julia implementation of the AMAPSim plant architecture model.",
    ),
    pages,
)

include(joinpath(@__DIR__, "check_static_export.jl"))
check_static_export()

# Manual branch validation builds and checks the complete site without publishing.
if get(ENV, "CI", "false") == "true" &&
   get(ENV, "GITHUB_EVENT_NAME", "") != "workflow_dispatch"
    deploydocs(; repo = "github.com/VEZY/AMAPSim.jl")
end
