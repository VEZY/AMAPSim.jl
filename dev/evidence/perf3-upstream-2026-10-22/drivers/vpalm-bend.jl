# Existing VPalm bend contracts, including the allocation budget, with normal -O2.
const VPALM_BEND_STARTED = time_ns()
using Test, PlantGeom, XPalm, Unitful, CSV, DataFrames, GeometryBasics, LinearAlgebra
BLAS.set_num_threads(1)
const VPalm = XPalm.load_vpalm!()
println("VPALM_BEND PlantGeom=", pathof(PlantGeom))
include(joinpath(pkgdir(XPalm), "test", "test-vpalm-bend.jl"))
println("VPALM_BEND_COMPLETE seconds=", (time_ns()-VPALM_BEND_STARTED)/1e9)
