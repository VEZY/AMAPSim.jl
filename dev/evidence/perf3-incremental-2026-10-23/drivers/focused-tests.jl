using Test, TOML, LinearAlgebra
LinearAlgebra.BLAS.set_num_threads(1)
import PlantGeom, AMAPSim
realpath(pkgdir(PlantGeom)) == realpath("/Users/rvezy/Documents/dev/AMAPSim/PlantGeom-incremental") || error("wrong PlantGeom")
output = joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "tests.toml")
report = Dict{String,Any}("status"=>"running", "plantgeom_source"=>pathof(PlantGeom), "amapsim_source"=>pathof(AMAPSim), "opt_level"=>Int(Base.JLOptions().opt_level))
try
    materialization = @timed @testset "PlantGeom prototype tests" begin
        include(joinpath(pkgdir(PlantGeom), "test", "test-materialization-cache.jl"))
    end
    include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "test_mesh_reuse.jl"))
    controller = @timed AMAPSimInteractiveMeshReuseTests.run_tests()
    for (key, run) in (("plantgeom",materialization), ("controller",controller))
        counts=Test.get_test_counts(run.value)
        report[key] = Dict("seconds"=>run.time,"compile_seconds"=>run.compile_time,"allocated_bytes"=>run.bytes,"test_counts"=>repr(counts))
    end
    report["status"]="passed"
finally
    open(output,"w") do io; TOML.print(io,report;sorted=true);end
end
