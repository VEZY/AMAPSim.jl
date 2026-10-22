const started=time_ns()
using AMAPSim, PlantGeom, MultiScaleTreeGraph, Random, Serialization, Profile, LinearAlgebra
BLAS.set_num_threads(1)
const out=ENV["AMAPSIM_PERF3_OUTPUT_DIR"]
entries=open(deserialize,"/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin")
selected=filter(e->e.horizon==3,entries)
for e in selected
 scene=deepcopy(e.scene)
 @time AMAPSim.build_geometry!(scene;parameters=e.parameters,rng=Xoshiro(0))
end
for e in selected
 scenes=[deepcopy(e.scene) for _ in 1:8]
 Profile.clear()
 Profile.@profile for scene in scenes
  AMAPSim.build_geometry!(scene;parameters=e.parameters,rng=Xoshiro(0))
 end
 open(joinpath(out,string(e.profile)*"-profile.txt"),"w") do io
  Profile.print(io;format=:flat,sortedby=:count,mincount=4,C=false)
 end
 println("PROFILE_COMPLETE ",e.profile," elapsed=",(time_ns()-started)/1e9)
end
println("GEOMETRY_PROFILE_COMPLETE seconds=",(time_ns()-started)/1e9,
 " pg=",pathof(PlantGeom)," amap=",pathof(AMAPSim))
