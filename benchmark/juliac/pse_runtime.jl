import PlantSimEngine
include("pse_runtime_path.jl")
root = pse_qualification_root()
realpath(pkgdir(PlantSimEngine)) == realpath(ENV["PSE_JULIAC_ROOT"]) ||
    error("PlantSimEngine was not loaded from the pinned PSE checkout")
include(joinpath(root, "app", "src", "object_program.jl"))
