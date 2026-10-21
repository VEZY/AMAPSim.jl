"""Headless mesh materialization/copy timings, separate from source geometry."""
module AMAPSimPerf1Mesh
using AMAPSim, SHA, TOML
import PlantGeom
import MultiScaleTreeGraph as MTG

metrics(t, phase, iteration) = Dict("phase"=>phase,"iteration"=>iteration,
    "sample_kind"=>iteration==0 ? "first_mesh_call" : "warm_mesh","evals"=>1,
    "seconds"=>t.time,"compile_seconds"=>t.compile_time,"recompile_seconds"=>t.recompile_time,
    "allocated_bytes"=>t.bytes,"allocation_count"=>Base.gc_alloc_count(t.gcstats),"gc_seconds"=>t.gctime)

function run_mesh_case(path;profile,stage,seed=1,samples=3,signature,output)
    ispath(output) && error("mesh report already exists")
    report = Dict{String,Any}("schema_version"=>1,"kind"=>"headless_mesh_baseline",
        "profile"=>profile,"stage"=>stage,"seed"=>seed,"status"=>"running",
        "measurements"=>Dict{String,Any}[],"repetitions"=>Dict{String,Any}[],
        "scope"=>"fresh generated geometry; CPU materialization and merge, then independent CPU buffer copies; no GPU or rendering")
    expected = nothing
    for iteration in 0:samples
        # Fresh setup is untimed; no mesh/materialization cache is reused.
        result = AMAPSim.generate_plant(path;stage,seed,outputs=:none)
        AMAPSim.build_geometry!(result;parameters=result.parameters)
        before = signature(result)
        GC.gc()
        merged = @timed PlantGeom.build_merged_mesh_with_map(result.topology.plant)
        mesh,face2node = merged.value
        push!(report["measurements"],metrics(merged,"mesh_materialization_and_merge",iteration))
        copied = @timed (vertices=collect(PlantGeom.GeometryBasics.coordinates(mesh)),
            faces=collect(PlantGeom.GeometryBasics.faces(mesh)),face_to_node=copy(face2node))
        push!(report["measurements"],metrics(copied,"cpu_buffer_copy",iteration))
        signature(result) == before || error("mesh materialization changed selected botanical state")
        nodes = MTG.traverse(result.topology.scene,identity)
        ids = Dict(MTG.node_id(node)=>i for (i,node) in enumerate(nodes))
        owners = [ids[Int(id)] for id in face2node]
        count_vertices = PlantGeom.nvertices(mesh)
        count_faces = PlantGeom.nelements(mesh)
        length(owners)==count_faces || error("face-to-owner map mismatch")
        digest = bytes2hex(sha256(repr((copied.value.vertices,copied.value.faces,owners))))
        current = (state=before.sha256,mesh=digest,vertices=count_vertices,triangles=count_faces)
        expected === nothing ? (expected=current) : current==expected || error("fresh merged meshes differ")
        counts = Dict("vertex_count"=>count_vertices,"triangle_count"=>count_faces,
            "face_map_count"=>length(owners),"mesh_owner_count"=>length(unique(owners)),
            "leaf_count"=>get(before.counts,"Leaf_count",0))
        push!(report["repetitions"],Dict("iteration"=>iteration,"equal_to_first"=>true,
            "state_sha256"=>before.sha256,"mesh_sha256"=>digest,"counts"=>counts,
            "retained_mesh_bytes"=>Base.summarysize((mesh,face2node)),
            "retained_copy_bytes"=>Base.summarysize(copied.value)))
        open(output,"w") do io;TOML.print(io,report;sorted=true);end
    end
    report["status"]="complete"
    open(output,"w") do io;TOML.print(io,report;sorted=true);end
    return report
end
end
