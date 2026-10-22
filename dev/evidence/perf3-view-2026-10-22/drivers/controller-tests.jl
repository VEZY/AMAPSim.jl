const started=time_ns()
using AMAPSim, LinearAlgebra
BLAS.set_num_threads(1)
include(joinpath(pkgdir(AMAPSim),"examples/interactive_growth/test_controller.jl"))
println("CONTROLLER_DRIVER_COMPLETE seconds=",(time_ns()-started)/1e9)
