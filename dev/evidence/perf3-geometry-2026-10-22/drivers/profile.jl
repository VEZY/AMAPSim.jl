const started=time_ns()
using AMAPSim, Random, Profile, TOML, LinearAlgebra
import PlantGeom, MultiScaleTreeGraph
BLAS.set_num_threads(1)
include(joinpath(pkgdir(AMAPSim),"examples/interactive_growth/engine.jl"))
const G=AMAPSimInteractiveGrowth
println("PROVENANCE ", (julia=string(VERSION),project=Base.active_project(),amapsim=pathof(AMAPSim),mtg=pathof(MultiScaleTreeGraph),pg=pathof(PlantGeom),threads=Threads.nthreads(),opt=Base.JLOptions().opt_level,inline=Base.JLOptions().can_inline))
flush(stdout)
for profile in (:rauh,:merisier)
 s=G.GrowthSession(profile)
 for target in s.targets
  Base.invokelatest(advance_to!,s.simulation,target)
 end
 scene=s.topology.scene
 firstcall=@timed Base.invokelatest(build_geometry!,deepcopy(scene);parameters=s.parameters,rng=Xoshiro(0),internode_sides=8)
 println("FIRST ",profile," ",(seconds=firstcall.time,compile=firstcall.compile_time,bytes=firstcall.bytes,nodes=length(MultiScaleTreeGraph.traverse(scene,identity))))
 flush(stdout)
 copies=[deepcopy(scene) for _ in 1:6]
 Profile.clear()
 timing=@timed Profile.@profile for copy in copies
  Base.invokelatest(build_geometry!,copy;parameters=s.parameters,rng=Xoshiro(0),internode_sides=8)
 end
 println("WARM ",profile," ",(seconds=timing.time,compile=timing.compile_time,bytes=timing.bytes))
 Profile.print(stdout;format=:flat,sortedby=:count,mincount=20)
 flush(stdout)
end
println("PROFILE_COMPLETE seconds=",(time_ns()-started)/1e9)
