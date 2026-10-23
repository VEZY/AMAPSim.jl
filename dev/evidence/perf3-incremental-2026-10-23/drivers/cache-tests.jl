using Test, TOML, PlantGeom
output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"tests.toml")
run=@timed @testset "Final PlantGeom cache tests" begin
    include(joinpath(pkgdir(PlantGeom),"test","test-materialization-cache.jl"))
end
open(output,"w") do io;TOML.print(io,Dict("status"=>"passed","plantgeom_source"=>pathof(PlantGeom),"seconds"=>run.time,"compile_seconds"=>run.compile_time,"test_counts"=>repr(Test.get_test_counts(run.value)));sorted=true);end
