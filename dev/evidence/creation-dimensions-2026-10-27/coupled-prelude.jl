using Test,TOML,AMAPSim,PlantSimEngine,PlantGeom,ArchimedLight
const ROOT=pkgdir(AMAPSim)
const OUT="/private/tmp/amapsim-creation-dimensions-20261027"
function testcounts(set)
 c=Test.get_test_counts(set)
 Dict("passed"=>c.passes+c.cumulative_passes,"failed"=>c.fails+c.cumulative_fails,"errored"=>c.errors+c.cumulative_errors,"broken"=>c.broken+c.cumulative_broken)
end
