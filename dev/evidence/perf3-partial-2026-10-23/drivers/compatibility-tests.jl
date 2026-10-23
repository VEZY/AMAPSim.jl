using Test, TOML, LinearAlgebra
LinearAlgebra.BLAS.set_num_threads(1)
import PlantGeom, AMAPSim
report=Dict{String,Any}("status"=>"running","plantgeom_source"=>pathof(PlantGeom),"plantgeom_version"=>string(Base.pkgversion(PlantGeom)),"amapsim_source"=>pathof(AMAPSim),"opt_level"=>Int(Base.JLOptions().opt_level))
try
    preflight=@testset "Registered dependency provenance" begin
        @test !isdefined(PlantGeom,:ReconstructionFrameCache)
        @test Base.pkgversion(PlantGeom)==v"0.20.0"
        @test realpath(pkgdir(AMAPSim))==realpath("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
    end
    report["provenance_counts"]=repr(Test.get_test_counts(preflight))
    original=@timed @testset "Ordinary controller" begin
        include(joinpath(pkgdir(AMAPSim),"examples","interactive_growth","test_controller.jl"))
    end
    include(joinpath(pkgdir(AMAPSim),"examples","interactive_growth","test_frame_reuse.jl"))
    focused=@timed AMAPSimInteractiveFrameReuseTests.run_tests()
    for (name,t) in (("ordinary_controller",original),("frame_option",focused))
        report[name]=Dict("seconds"=>t.time,"compile_seconds"=>t.compile_time,"allocated_bytes"=>t.bytes,"test_counts"=>repr(Test.get_test_counts(t.value)))
    end
    report["status"]="passed"
finally
    open(joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"tests.toml"),"w") do io;TOML.print(io,report;sorted=true);end
end
