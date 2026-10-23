using Test, TOML, LinearAlgebra, PlantGeom, MultiScaleTreeGraph, GeometryBasics, StaticArrays
import PlantGeom: RGB, RGBA, nvertices, nelements
LinearAlgebra.BLAS.set_num_threads(1)
realpath(pkgdir(PlantGeom))==realpath("/Users/rvezy/Documents/dev/AMAPSim/PlantGeom-incremental") || error("wrongPlantGeom")
report=Dict{String,Any}("status"=>"running","plantgeom_source"=>pathof(PlantGeom),"opt_level"=>Int(Base.JLOptions().opt_level))
try
    cd(joinpath(pkgdir(PlantGeom),"test"))
    for file in ("test-geometry-convention.jl","test-topology-reconstruction.jl","test-amap-reconstruction-core.jl","test-prototype-api.jl","test-procedural-geometry.jl","test-materialization-cache.jl")
        t=@timed @testset "$file" begin;include(joinpath(pkgdir(PlantGeom),"test",file));end
        report[file]=Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,"allocated_bytes"=>t.bytes,"test_counts"=>repr(Test.get_test_counts(t.value)))
    end
    report["status"]="passed"
finally
    open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"tests.toml"),"w") do io;TOML.print(io,report;sorted=true);end
end
