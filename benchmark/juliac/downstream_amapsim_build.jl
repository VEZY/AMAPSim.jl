# Load through the Kaimon-owned JuliaC build environment.
import JuliaC
import PlantSimEngine

function build_amapsim(; project=joinpath(@__DIR__, "app"), destination)
    return PlantSimEngine.Compilation.compile(project; destination, name="amapsim")
end
