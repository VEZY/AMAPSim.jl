using Test, TOML, LinearAlgebra
LinearAlgebra.BLAS.set_num_threads(1)
import PlantGeom, AMAPSim
output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"tests.toml")
report=Dict{String,Any}("status"=>"running","plantgeom_source"=>pathof(PlantGeom),"plantgeom_version"=>string(Base.pkgversion(PlantGeom)),"amapsim_source"=>pathof(AMAPSim),"opt_level"=>Int(Base.JLOptions().opt_level))
try
    preflight = @testset "Registered dependency provenance" begin
        @test !isdefined(PlantGeom,:GeometryMaterializationCache)
        @test Base.pkgversion(PlantGeom)==v"0.20.0"
        @test realpath(pkgdir(AMAPSim))==realpath("/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl")
    end
    report["preflight_counts"]=repr(Test.get_test_counts(preflight))
    default = @timed @testset "Ordinary registered PlantGeom controller" begin
        include(joinpath(pkgdir(AMAPSim),"examples","interactive_growth","test_controller.jl"))
    end
    include(joinpath(pkgdir(AMAPSim),"examples","interactive_growth","test_mesh_reuse.jl"))
    unsupported = @timed AMAPSimInteractiveMeshReuseTests.run_tests()
    for (key,run) in (("ordinary_controller",default),("unsupported_optin",unsupported))
        report[key]=Dict("seconds"=>run.time,"compile_seconds"=>run.compile_time,"allocated_bytes"=>run.bytes,"test_counts"=>repr(Test.get_test_counts(run.value)))
    end
    report["status"]="passed"
finally
    open(output,"w") do io; TOML.print(io,report;sorted=true);end
end
