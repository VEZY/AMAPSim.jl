using AMAPSim
using Bonito
using Documenter
import PlantGeom

DocMeta.setdocmeta!(AMAPSim, :DocTestSetup, :(using AMAPSim); recursive = true)

const home = (
    name = "AMAPSim.jl",
    text = "Grow a plant from the bud up",
    tagline = "Turn field observations into branching rules. Simulate a plant in Julia, follow each shoot through time and inspect the resulting architecture in 3D.",
    image = "assets/coffee-final.webp",
    actions = [
        (text="Build your first plant", link="first-plant.html", theme="brand"),
        (text="Explore the gallery", link="gallery.html", theme="alt"),
    ],
    features = [
        (title="Read a plant", details="Distinguish a flush, an axis and a branch. Follow one bud from a field sketch to a multiscale graph.", link="origins.html"),
        (title="Calibrate a species", details="Start with the main axis. Add laterals, leaf blades and curvature as the measurements allow.", link="field.html"),
        (title="Look up a parameter", details="Find a law by its botanical name or FPA identifier. Check the units, allowed values and position in the file.", link="catalogue.html"),
    ],
)

const pages = [
    "Home" => "index.md",
    "Your first plant" => "first-plant.md",
    "Growth gallery" => [
        "Compare models" => "gallery.md",
        "Reference meshes" => "meshes.md",
        "Arabica coffee" => "coffee.md",
        "Wild cherry" => "cherry.md",
        "Rauh architecture" => "rauh.md",
        "Historical plant collection" => "collection.md",
    ],
    "Calibrate a species" => [
        "1. Record a plant" => "field.md",
        "2. Build the axes" => "axes.md",
        "3. Give organs shape" => "shape.md",
        "4. Test predictions" => "evaluate.md",
    ],
    "Getting started" => "10-getting-started.md",
    "Native API quickstart" => "12-native-quickstart.md",
    "Botanical foundations" => [
        "From AMAP to the MTG" => "origins.md",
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
        "Search all FPA laws" => "catalogue.md",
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
        assets = ["assets/guide.css", "assets/guide.js"],
        description = "A Julia implementation of the AMAPSim plant architecture model.",
    ),
    pages,
)

include(joinpath(pkgdir(PlantGeom), "docs", "export_organ_library.jl"))
const LOCAL_DRAWINGS = get(ENV, "AMAPSIM_DOCS_MESHES", "false") == "true" &&
                       get(ENV, "CI", "false") != "true"
const MESH_COUNT = export_organ_library(
    joinpath(@__DIR__, "build", "organ-library"); historical=LOCAL_DRAWINGS,
)
include(joinpath(@__DIR__, "check_static_export.jl"))
check_static_export()

# Manual branch validation builds and checks the complete site without publishing.
if get(ENV, "CI", "false") == "true" &&
   get(ENV, "GITHUB_EVENT_NAME", "") != "workflow_dispatch"
    deploydocs(; repo = "github.com/VEZY/AMAPSim.jl")
end
