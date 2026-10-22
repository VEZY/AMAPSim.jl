const started=time_ns()
using PlantGeom, LinearAlgebra
BLAS.set_num_threads(1)
@assert realpath(pkgdir(PlantGeom))==realpath("/private/tmp/perf3-plantgeom-upstream")
include(joinpath(pkgdir(PlantGeom),"test/runtests.jl"))
println("PG_FULL_COMPLETE seconds=",(time_ns()-started)/1e9)
