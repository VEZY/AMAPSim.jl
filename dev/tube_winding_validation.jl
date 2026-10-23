"""Bounded before/after validation of actual Rauh/Merisier tubes; run via Kaimon.

`run(output; baseline=nothing)` writes primitive-only `archive.bin` externally.
Pass that archive (or its directory) as `baseline` for strict corrected winding.
This compares Julia meshes, preserving the existing conditional native replay;
it does not establish native tessellation or global raw-RNG parity.
"""
module AMAPSimTubeWindingValidation

using AMAPSim, Random, SHA, Serialization, TOML, LinearAlgebra
import PlantGeom
import MultiScaleTreeGraph as MTG
include(joinpath(@__DIR__, "geometry_parity.jl"))
const G = AMAPSimGeometryParity
const GB = PlantGeom.GeometryBasics
const ATOL = 1e-9 # cm² / cm³, well-conditioned Float64 analytic mesh checks
const RTOL = 1e-10
const DEGENERATE_TWICE_AREA = 1e-12 # cm²; never normalize collapsed triangles

check(value, message) = value || error(message)
sha(bytes::Vector{UInt8}) = bytes2hex(sha256(bytes))
sha(path::AbstractString) = sha(read(path))
bytes(@nospecialize(x)) = Base.invokelatest(G._serialized_rng_state, x)
plain(x::Union{Nothing,Missing,AbstractString,Number,Bool}) = x
plain(x::Symbol) = String(x)
plain(x::Enum) = (string(typeof(x)), Int(x))
plain(x::Union{Tuple,AbstractArray}) = map(plain, collect(x))
plain(x::NamedTuple) = Dict(string(k) => plain(v) for (k,v) in pairs(x))
plain(x::AbstractDict) = Dict(string(k) => plain(v) for (k,v) in x)
plain(x) = error("nonportable validation value: $(typeof(x))")

function sources()
    files = [@__FILE__, joinpath(@__DIR__, "geometry_parity.jl")]
    for root in (pkgdir(AMAPSim), pkgdir(PlantGeom))
        for (directory, _, names) in walkdir(joinpath(root, "src")), name in names
            endswith(name, ".jl") && push!(files, joinpath(directory, name))
        end
        for name in ("Project.toml", "Manifest.toml")
            isfile(joinpath(root, name)) && push!(files, joinpath(root, name))
        end
    end
    active = Base.active_project()
    if active !== nothing
        push!(files, active)
        manifest = joinpath(dirname(active), "Manifest.toml")
        isfile(manifest) && push!(files, manifest)
    end
    return Dict(abspath(file) => sha(file) for file in unique(files))
end

# Freeze physical MTG attributes, excluding only explicitly geometry-owned output
# metadata and PSE's attached status object. Native final physical state is also
# independently checked by replay_snapshot, including the private site ledger.
# The scene invalidation counter is observed separately, with exactly +1 per
# reconstruction; it is not a botanical attribute.
const OUTPUT_ATTRIBUTES = Set((:geometry, :plantsimengine_status, :BaseDiameterRatio,
    :OrganKind, :GeometryPrototype, :SourceNodeID, :GravityBendingAngle,
    :SympodialDirectionSign, :_scene_version))
function physical(scene)
    nodes = collect(MTG.traverse(scene, identity))
    ranks = Dict(Int(MTG.node_id(node)) => i for (i,node) in enumerate(nodes))
    return [Dict("symbol" => string(MTG.symbol(node)), "index" => MTG.index(node),
        "scale" => MTG.scale(node), "link" => string(MTG.link(node)),
        "parent" => MTG.parent(node) === nothing ? 0 : ranks[Int(MTG.node_id(MTG.parent(node)))],
        "attributes" => Dict(string(k) => plain(v) for (k,v) in pairs(MTG.node_attributes(node))
            if Symbol(k) ∉ OUTPUT_ATTRIBUTES && !startswith(string(k), "Geometry"))) for node in nodes]
end

function check_physical(actual, expected, label)
    check(length(actual)==length(expected), "$label: physical node count changed")
    for (rank,(a,b)) in enumerate(zip(actual,expected))
        isequal(a,b) && continue
        changed = sort!([key for key in union(keys(a["attributes"]),keys(b["attributes"]))
            if haskey(a["attributes"],key)!=haskey(b["attributes"],key) ||
                !isequal(get(a["attributes"],key,nothing),get(b["attributes"],key,nothing))])
        topology = [key for key in ("symbol","index","scale","link","parent") if !isequal(a[key],b[key])]
        error("$label: node[$rank] $(b["symbol"])[$(b["index"])]; changed attributes=$(join(changed[1:min(end,12)],',')) (total=$(length(changed))); changed topology=$(join(topology,','))")
    end
    return true
end

function mesh_record(node, row, capped, fixed)
    geometry = node[:geometry]
    check(geometry isa PlantGeom.ExtrudedTubeGeometry, "owner is not a default tube")
    check(length(geometry.path) == 2 && geometry.n_sides == 8,
        "analytic checks require the actual two-ring n8 AMAP prototype")
    check(geometry.widths === nothing && geometry.heights === nothing &&
        geometry.radii !== nothing && length(geometry.radii)==2 &&
        all(r -> isfinite(r) && r>=0,geometry.radii), "unsupported nonhomothetic tube scales")
    mesh = PlantGeom.refmesh_to_mesh(node)
    vertices = [Float64.(collect(p)) for p in GB.coordinates(mesh)]
    faces = [Tuple(Int.(collect(f))) for f in GB.faces(mesh)]
    check(all(p -> all(isfinite,p), vertices), "nonfinite mesh coordinates")
    check(all(f -> length(f) == 3 && all(i -> 1 <= i <= length(vertices), f), faces), "invalid triangle")
    check(length(vertices) == (capped ? 18 : 16) && length(faces) == (capped ? 32 : 16), "tube topology changed")
    base = Float64.(collect(geometry.transformation(first(geometry.path))))
    tip = Float64.(collect(geometry.transformation(last(geometry.path))))
    height = norm(tip-base)
    main = height > 0 ? (tip-base)/height : zeros(3)
    origin = reduce(+, vertices)/length(vertices)
    edges = Dict{Tuple{Int,Int},Vector{Int}}()
    areas, normals = Float64[], Vector{Float64}[]
    volume = 0.0; degenerate = 0; side_ok = cap_ok = true
    for (j,f) in enumerate(faces)
        a,b,c = vertices[collect(f)]
        v = cross(b-a,c-a); twice_area = norm(v)
        push!(areas, twice_area/2)
        volume += dot(a-origin,cross(b-origin,c-origin))/6
        for (u,w) in ((f[1],f[2]),(f[2],f[3]),(f[3],f[1]))
            push!(get!(edges,minmax(u,w),Int[]), u < w ? 1 : -1)
        end
        if twice_area <= DEGENERATE_TWICE_AREA
            degenerate += 1; push!(normals,zeros(3)); continue
        end
        normal = v/twice_area; push!(normals,normal)
        if j <= 16
            center = (a+b+c)/3
            radial = center-base-dot(center-base,main)*main
            side_ok &= (fixed ? 1 : -1)*dot(normal,radial) > 0
        elseif height > 0
            # Caps alternate bottom/top, independently of their vertex order.
            expected = isodd(j) ? -main : main
            cap_ok &= (fixed ? 1 : -1)*dot(normal,expected) > 1-1e-8
        end
    end
    boundary = count(v -> length(v)==1, values(edges))
    nonmanifold = count(v -> length(v)>2, values(edges))
    conflicts = count(v -> length(v)==2 && sum(v)!=0, values(edges))
    check(boundary == (capped ? 0 : 16) && nonmanifold == 0 && conflicts == 0, "unhealthy tube topology")
    check(length(vertices)-length(edges)+length(faces) == (capped ? 2 : 0), "tube Euler characteristic changed")
    # Independent homothetic polygon frustum: actual source radii + affine
    # dimensions permit elliptical sections too. Whole curved axes are not
    # treated as one straight frustum. Nonzero owners must have parallel rings.
    ring_area(ring) = abs(sum(dot(cross(vertices[ring+i]-base,
        vertices[ring+mod(i,8)+1]-base),main) for i in 1:8))/2
    a0,a1 = ring_area(0),ring_area(8)
    expected_volume = height*(a0+sqrt(a0*a1)+a1)/3
    expected_lateral = 0.0
    for i in 1:8
        k = mod(i,8)+1
        e0,e1 = vertices[k]-vertices[i],vertices[8+k]-vertices[8+i]
        separation = (vertices[8+i]+vertices[8+k]-vertices[i]-vertices[k])/2
        edge = norm(e0)>0 ? e0 : e1
        slant = norm(edge)>0 ? norm(separation-dot(separation,edge)/dot(edge,edge)*edge) : 0.0
        expected_lateral += (norm(e0)+norm(e1))*slant/2
    end
    analytic_area = expected_lateral+(capped ? a0+a1 : 0.0)
    regular = height > 0 && a0 > DEGENERATE_TWICE_AREA && a1 > DEGENERATE_TWICE_AREA
    if regular
        check(side_ok && cap_ok, "unexpected $(fixed ? "candidate outward" : "baseline inward") normals")
        check(isapprox(sum(areas),analytic_area;atol=ATOL,rtol=RTOL), "polygon frustum area differs")
        if capped
            sign_expected = fixed ? 1 : -1
            check(sign_expected*volume > 0 && isapprox(volume,sign_expected*expected_volume;atol=ATOL,rtol=RTOL), "closed signed volume differs")
        end
    end
    metrics = Dict("area_cm2"=>sum(areas), "signed_volume_cm3"=>volume,
        "analytic_area_cm2"=>analytic_area, "analytic_closed_volume_cm3"=>expected_volume,
        "regular"=>regular, "degenerate_triangles"=>degenerate,
        "boundary_edges"=>boundary,"nonmanifold_edges"=>nonmanifold,"orientation_conflicts"=>conflicts,
        "side_expected_orientation"=>side_ok,"cap_expected_orientation"=>cap_ok)
    return Dict("key"=>collect(G.key(row)),"owner_id"=>Int(MTG.node_id(node)),
        "vertices"=>vertices,"faces"=>faces,"areas"=>areas,"normals"=>normals,
        "base"=>base,"tip"=>tip,"metrics"=>metrics)
end

function capture(snapshot, rows, capped, fixed)
    by_id = Dict(Int(MTG.node_id(node))=>node for node in MTG.traverse(snapshot.scene,identity))
    return [mesh_record(by_id[Int(row["julia_node_id"])],row,capped,fixed) for row in rows]
end

function compare_meshes(actual, baseline)
    check(length(actual)==length(baseline), "owner coverage differs")
    for (a,b) in zip(actual,baseline)
        check(a["key"]==b["key"] && a["owner_id"]==b["owner_id"], "anatomical ownership differs")
        check(isequal(a["vertices"],b["vertices"]) && isequal(a["areas"],b["areas"]), "vertices or per-triangle areas changed")
        check(a["faces"]==[(f[1],f[3],f[2]) for f in b["faces"]], "faces are not exactly reversed")
        check(all(x==-y for (x,y) in zip(a["normals"],b["normals"])), "geometric normals did not reverse")
        check(isapprox(a["metrics"]["signed_volume_cm3"],-b["metrics"]["signed_volume_cm3"];atol=ATOL,rtol=RTOL), "signed volume did not reverse")
    end
    return true
end

function run(output; baseline=nothing)
    output = abspath(output)
    check(!ispath(output), "output must be a fresh external directory")
    check(!startswith(output, realpath(pkgdir(AMAPSim))*"/"), "raw mesh archive must stay outside the package")
    fixed = baseline !== nothing
    old = fixed ? deserialize(isdir(baseline) ? joinpath(baseline,"archive.bin") : baseline) : nothing
    fixed && check(old["schema_version"]==1 && old["fixed"]===false, "candidate requires an uncorrected baseline archive")
    guards = sources(); mkpath(output)
    archive = Dict{String,Any}("schema_version"=>1,"fixed"=>fixed,"profiles"=>Dict{String,Any}())
    summary = Dict{String,Any}("schema_version"=>1,"fixed"=>fixed,
        "julia_version"=>string(VERSION),"plantgeom_version"=>string(pkgversion(PlantGeom)),
        "plantgeom_path"=>pkgdir(PlantGeom),"source_hashes"=>guards,
        "area_volume_atol"=>ATOL,"area_volume_rtol"=>RTOL,
        "degenerate_twice_area_cm2"=>DEGENERATE_TWICE_AREA,"profiles"=>Dict{String,Any}(),
        "global_native_parity_claim"=>false,
        "scope"=>"per-owner two-ring affine tubes; organ-volume sum is not plant union volume; open signed volumes are diagnostics")
    fixed && (summary["baseline_archive_sha256"] = sha(isdir(baseline) ? joinpath(baseline,"archive.bin") : baseline))
    for (profile,uniforms,owners) in ((:rauh,414,195),(:merisier,229,105))
        @info "tube winding replay" profile fixed
        snapshot = G.replay_snapshot(profile)
        before = physical(snapshot.scene)
        versions = Dict("before"=>Int(PlantGeom.scene_version(snapshot.scene)))
        reference = joinpath(pkgdir(AMAPSim),"test","fixtures","geometry_profiles_replay",string(profile),"reference.toml")
        comparison = G.qualify_profile(reference,joinpath(output,string(profile));snapshot)
        versions["after_open"] = Int(PlantGeom.scene_version(snapshot.scene))
        check(versions["after_open"]==versions["before"]+1, "open geometry scene version must increment once")
        check_physical(physical(snapshot.scene),before,"open geometry changed physical MTG")
        replay = plain(comparison["architecture_replay"])
        check(replay["requested_stage_completed"] === true && replay["consumed_uniform_count"]==uniforms, "architecture replay incomplete")
        check(replay["final_state"]["status"]=="final_mtg_shared_state_matched", "native physical MTG replay not qualified")
        rows = comparison["actual_organs"]
        check(length(rows)==owners && comparison["coverage"]["complete"], "unexpected profile organ coverage")
        check(comparison["architecture_rng_observation"]["unchanged"] && comparison["geometry_random_contract"]["julia_fallback_rng_unchanged"], "open reconstruction consumed RNG")
        open_meshes = capture(snapshot,rows,false,fixed)
        rng = Xoshiro(0); rng_before = bytes(rng); arch_before = bytes(snapshot.architecture_rng[])
        AMAPSim.build_geometry!(snapshot.scene;parameters=snapshot.parameters,rng,internode_sides=8,cap_ends=true)
        check(rng_before==bytes(rng) && arch_before==bytes(snapshot.architecture_rng[]), "closed reconstruction consumed complete RNG state")
        versions["after_closed"] = Int(PlantGeom.scene_version(snapshot.scene))
        check(versions["after_closed"]==versions["after_open"]+1, "closed geometry scene version must increment once")
        check_physical(physical(snapshot.scene),before,"capped geometry changed physical MTG")
        closed_meshes = capture(snapshot,rows,true,fixed)
        rng_receipt = Dict("open_architecture"=>Dict(k=>v for (k,v) in comparison["architecture_rng_observation"] if !endswith(k,"_hex")),
            "open_fallback_unchanged"=>true,
            "open_fallback_sha256"=>sha(hex2bytes(comparison["geometry_random_contract"]["julia_fallback_rng_before_hex"])),
            "closed_fallback_unchanged"=>true,
            "closed_architecture_unchanged"=>true,"closed_architecture_sha256"=>sha(arch_before),
            "closed_fallback_sha256"=>sha(rng_before))
        record = Dict("physical_mtg"=>before,"replay"=>replay,"open"=>open_meshes,"closed"=>closed_meshes,
            "rng"=>rng_receipt,"scene_versions"=>versions,"input_sha256"=>snapshot.input_sha256,
            "uniforms_sha256"=>snapshot.architecture_uniforms_sha256,"observations"=>plain(rows))
        if fixed
            prior = old["profiles"][string(profile)]
            check_physical(record["physical_mtg"],prior["physical_mtg"],"before/after $profile physical MTG differs")
            for key in ("replay","input_sha256","uniforms_sha256","observations","scene_versions")
                check(isequal(record[key],prior[key]), "before/after $profile $key differs")
            end
            compare_meshes(open_meshes,prior["open"])
            compare_meshes(closed_meshes,prior["closed"])
        end
        archive["profiles"][string(profile)] = record
        summary["profiles"][string(profile)] = Dict("uniforms"=>uniforms,"owners"=>owners,
            "physical_mtg_unchanged"=>true,"shared_replay_unchanged"=>true,"rng"=>rng_receipt,"scene_versions"=>versions,
            "input_sha256"=>snapshot.input_sha256,"uniforms_sha256"=>snapshot.architecture_uniforms_sha256,
            "open"=>Dict("area_cm2"=>sum(m["metrics"]["area_cm2"] for m in open_meshes),"degenerate_triangles"=>sum(m["metrics"]["degenerate_triangles"] for m in open_meshes)),
            "closed"=>Dict("area_cm2"=>sum(m["metrics"]["area_cm2"] for m in closed_meshes),"signed_organ_volume_sum_cm3"=>sum(m["metrics"]["signed_volume_cm3"] for m in closed_meshes),"regular_owners"=>count(m->m["metrics"]["regular"],closed_meshes)),
            "strict_baseline_comparison"=>fixed)
    end
    check(guards==sources(), "validation sources changed while running")
    serialize(joinpath(output,"archive.bin"),archive)
    summary["archive_sha256"] = sha(joinpath(output,"archive.bin"))
    summary["source_guards_unchanged"] = true
    open(joinpath(output,"summary.toml"),"w") do io
        TOML.print(io,summary;sorted=true)
    end
    return summary
end

end # module
