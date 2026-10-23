using Test, TOML, LinearAlgebra
LinearAlgebra.BLAS.set_num_threads(1)
import PlantGeom, AMAPSim
realpath(pkgdir(PlantGeom))==realpath("/Users/rvezy/Documents/dev/AMAPSim/PlantGeom-incremental") || error("wrongPlantGeom")
report=Dict{String,Any}("status"=>"running","plantgeom_source"=>pathof(PlantGeom),"amapsim_source"=>pathof(AMAPSim),"opt_level"=>Int(Base.JLOptions().opt_level))
try
    pg=@timed @testset "PlantGeom frame reconstruction cache" begin
        include(joinpath(pkgdir(PlantGeom),"test","test-reconstruction-frame-cache.jl"))
    end
    include(joinpath(pkgdir(AMAPSim),"examples","interactive_growth","test_frame_reuse.jl"))
    amap=@timed AMAPSimInteractiveFrameReuseTests.run_tests()
    for (name,t) in (("plantgeom",pg),("amapsim",amap))
        report[name]=Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,"allocated_bytes"=>t.bytes,"test_counts"=>repr(Test.get_test_counts(t.value)))
    end
    report["status"]="passed"
finally
    open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"tests.toml"),"w") do io;TOML.print(io,report;sorted=true);end
end
