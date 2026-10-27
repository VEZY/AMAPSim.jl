using Test,TOML
result=@testset "Final organ Status contracts" begin
    Base.include(StatusValidation,joinpath(pkgdir(PlantSimEngine),"test/test-organ-status-assembly.jl"))
end
c=Test.get_test_counts(result)
report=Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors)
open(joinpath(OUT,"final-assembly-tests.toml"),"w")do io;TOML.print(io,report);end
report
