using AMAPSim
using Bonito
using Documenter

DocMeta.setdocmeta!(AMAPSim, :DocTestSetup, :(using AMAPSim); recursive = true)

const home = (
    name = "AMAPSim.jl",
    text = "Plant architecture, grown from bud-scale rules",
    tagline = "Read historical AMAPSim parameters, simulate explicit botanical " *
              "events in Julia, and inspect or export the resulting architecture.",
    image = "assets/amapsim-architecture.svg",
    actions = [
        (text = "Get started", link = "10-getting-started.html", theme = "brand"),
        (
            text = "Explore a plant",
            link = "65-interactive-visualization.html",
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
            title = "Botanical development",
            details = "Grow explicit buds, axes, growth units, and branches from inspectable rules.",
            link = "20-botanical-concepts.html",
        ),
        (
            icon = "⚙️",
            title = "Composable simulations",
            details = "Run AMAPSim as an ordinary PlantSimEngine model with plant-local state.",
            link = "55-architecture-model.html",
        ),
        (
            icon = "📄",
            title = "Traceable parameters",
            details = "Read and validate version-2 parameter files while retaining source provenance.",
            link = "40-parameters.html",
        ),
        (
            icon = "🌳",
            title = "Geometry and exchange",
            details = "Reconstruct with PlantGeom, explore in WebGL, and write MTG or embedded OPF.",
            link = "60-input-output.html",
        ),
        (
            icon = "🔬",
            title = "Evidence-led compatibility",
            details = "Keep package tests, historical captures, and scientific parity claims distinct.",
            link = "70-validation.html",
        ),
        (
            icon = "🔗",
            title = "Open Julia objects",
            details = "Work directly with MultiScaleTreeGraph topology and Tables-compatible results.",
            link = "50-topology.html",
        ),
    ],
)

const pages = [
    "Home" => "index.md",
    "Getting started" => "10-getting-started.md",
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
        "Coffee architecture review" => "50-coffee-architecture-review.md",
        "Grow a coffee plant" => "51-coffee-example.md",
        "Botany to parameters" => "52-coffee-parameterization.md",
        "Growth, geometry, and validation" => "53-coffee-growth-and-geometry.md",
    ],
    "Architecture and workflows" => [
        "Architecture topology" => "50-topology.md",
        "PlantSimEngine model" => "55-architecture-model.md",
        "Yearly growth and daily light" => "58-yearly-light-coupling.md",
        "Plant input and output" => "60-input-output.md",
        "Command-line application" => "62-command-line.md",
        "Interactive visualization" => "65-interactive-visualization.md",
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

if get(ENV, "CI", "false") == "true"
    deploydocs(; repo = "github.com/VEZY/AMAPSim.jl")
end
