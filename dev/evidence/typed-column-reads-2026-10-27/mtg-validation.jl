using Test,TOML,MultiScaleTreeGraph
const ROOT="/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl"
const OUT="/private/tmp/amapsim-next-hotspot-20261027"
push!(LOAD_PATH,joinpath(pkgdir(MultiScaleTreeGraph),"test"));push!(LOAD_PATH,joinpath(ROOT,"test"));push!(LOAD_PATH,joinpath(pkgdir(PlantSimEngine),"test"))
module CompleteMTGValidation
using Test
result=@testset "Complete MTG suite" begin
 cd(joinpath(pkgdir(Main.MultiScaleTreeGraph),"test"))do
  include(joinpath(pkgdir(Main.MultiScaleTreeGraph),"test/runtests.jl"))
 end
end
end
function testcounts(set)
 c=Test.get_test_counts(set)
 Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors,"broken"=>c.broken+c.cumulative_broken)
end
report=Dict("mtg"=>testcounts(CompleteMTGValidation.result))
open(joinpath(OUT,"mtg-validation.toml"),"w")do io;TOML.print(io,report);end
report
