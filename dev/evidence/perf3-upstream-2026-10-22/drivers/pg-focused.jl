const started=time_ns()
using Test, GeometryBasics, StaticArrays, MultiScaleTreeGraph, LinearAlgebra,
 Tables, Unitful, PlantGeom, Colors, ColorSchemes
BLAS.set_num_threads(1)
const expected_pg="/private/tmp/perf3-plantgeom-upstream"
@assert realpath(pkgdir(PlantGeom))==realpath(expected_pg)
println("PROVENANCE ",(julia=string(VERSION),project=Base.active_project(),source=pathof(PlantGeom),pg=Base.pkgversion(PlantGeom),mtg=Base.pkgversion(MultiScaleTreeGraph)))
flush(stdout)
const files=("test-transformation-matrix.jl","test-reconstruction-numeric-aliases.jl",
 "test-manual-transform-helpers.jl","test-geometry-convention.jl","test-topology-reconstruction.jl",
 "test-amap-reconstruction-core.jl","test-read_opf.jl","test-read_ops_file.jl",
 "test-read_ops.jl","test-read_ops_gwa.jl","test-write_opf.jl","test-write_ops.jl",
 "test-scene-placement.jl","test-scene-units.jl","test-explicit-terrain-reconstruction.jl")
cd(joinpath(pkgdir(PlantGeom),"test"))
results=@testset "PG reconstruction and IO contracts" begin
 for file in files
  println("PG_FOCUSED_START file=",file," elapsed_seconds=",(time_ns()-started)/1e9);flush(stdout)
  include(joinpath(pkgdir(PlantGeom),"test",file))
 end
end
println("PG_FOCUSED_COUNTS ",Test.get_test_counts(results))
println("PG_FOCUSED_COMPLETE seconds=",(time_ns()-started)/1e9)
