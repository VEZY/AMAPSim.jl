# In a separate environment with the experimental RayMakie backend.
# Only deserialize trusted local meshes generated with meshes.jl.
using Makie, RayMakie, Hikari, GeometryBasics, FileIO
using Serialization, LinearAlgebra
import Mantle
const CACHE = get(ENV, "PROFILE_MESH_DIR", joinpath(pwd(),"profile-meshes"))
const DISTANCE = 28f0
const FIELD = 6.4f0
# Azimuth from -Y and elevation above the floor, in degrees.
const VIEWS = (maize=(-16,15), coffee=(34,16), cacao=(-63,10),
              oil=(34,23), pb121=(-124,14))

function material_for(name, part)
    diffuse(c) = Hikari.Diffuse(color=Float32.(c))
    if name === :banana
        part === :finger && return diffuse((0.245,0.372,0.034))
        part === :bract && return diffuse((0.245,0.009,0.047))
        part === :tip && return diffuse((0.055,0.023,0.012))
        part === :petiole && return diffuse((0.205,0.287,0.039))
        part === :midrib && return diffuse((0.324,0.395,0.066))
        part === :stem && return diffuse((0.245,0.283,0.051))
    elseif name === :wheat
        part === :stem && return diffuse((0.215,0.302,0.074))
        part === :twig && return diffuse((0.088,0.156,0.021))
        part === :spikelet && return diffuse((0.64,0.385,0.085))
        part === :panicle && return diffuse((0.47,0.247,0.050))
        part === :silk && return diffuse((0.82,0.534,0.164))
        part === :dry && return diffuse((0.351,0.192,0.055))
    end
    if part === :stem
        return diffuse(name === :maize ? (0.21,0.28,0.058) :
                      name in (:pb121,:oil) ? (0.20,0.12,0.062) : (0.116,0.057,0.024))
    end
    part === :petiole && return diffuse(name in (:pb121,:oil) ? (0.35,0.32,0.074) : (0.15,0.22,0.044))
    part === :rachis && return diffuse((0.31,0.37,0.087))
    part === :fiber && return diffuse((0.32,0.20,0.094))
    part === :twig && return diffuse((0.133,0.195,0.036))
    part === :midrib && return diffuse((0.26,0.33,0.072))
    part === :node && return diffuse((0.085,0.14,0.019))
    part === :ear && return diffuse((0.245,0.306,0.034))
    part === :husk && return diffuse((0.245,0.35,0.061))
    part === :silk && return diffuse((0.68,0.46,0.145))
    part === :panicle && return diffuse((0.34,0.21,0.05))
    part === :spikelet && return diffuse((0.46,0.29,0.064))
    part === :anther && return diffuse((0.70,0.33,0.049))
    part === :fruit && return diffuse((0.38,0.063,0.016))
    part === :petal && return diffuse((0.89,0.85,0.73))
    part === :redfruit && return diffuse((0.55,0.009,0.005))
    part === :goldfruit && return diffuse((0.66,0.215,0.009))
    part === :unripe && return diffuse((0.093,0.178,0.016))
    base = name === :maize ? (0.067,0.152,0.024) :
           name === :banana ? (0.028,0.110,0.018) :
           name === :wheat ? (0.068,0.173,0.048) :
           name === :coffee ? (0.036,0.096,0.023) :
           name === :cacao ? (0.032,0.097,0.016) : (0.058,0.126,0.017)
    r = if part === :young
        name in (:coffee,:cacao) ? (0.088,0.149,0.019) : (0.112,0.20,0.038)
    elseif part === :old
        base .* (0.85,0.78,0.76)
    elseif part === :shoot
        (0.26,0.055,0.026)
    elseif part === :dry
        name in (:pb121,:oil) ? (0.25,0.145,0.052) : (0.38,0.194,0.056)
    else
        base
    end
    Hikari.DiffuseTransmission(reflectance=Float32.(r),
        transmittance=Float32.(r .* (0.47,0.54,0.33)))
end

function framing(name, meshes, view)
    az_def, el_def = view
    az = deg2rad(parse(Float32,get(ENV,"AZ",string(az_def))))
    el = deg2rad(parse(Float32,get(ENV,"EL",string(el_def))))
    isfinite(az) && 0 < el < Float32(π/2) ||
        error("Use a finite azimuth and an elevation strictly between 0 and 90 degrees.")
    # Preserve the ground at z=0. Only translate horizontally and rescale uniformly.
    rotate_point(p) = Vec3f(cos(az)*p[1]+sin(az)*p[2], cos(az)*p[2]-sin(az)*p[1], p[3])
    d = Vec3f(0,-cos(el),sin(el))
    v = Vec3f(0,sin(el),cos(el))
    points = [rotate_point(p) for g in values(meshes) for p in g.points if p[3]>=-1f-6]
    isempty(points) && error("No vertices above the ground for $name")
    hidden = sum(length(g.points) for g in values(meshes)) - length(points)
    if hidden > 0
        z_min_m = minimum(p[3] for g in values(meshes) for p in g.points)
        @info "The floor hides some vertices" name hidden z_min_m
    end
    xmin,xmax = extrema(p->p[1],points)
    ymin,ymax = extrema(p->dot(p,d),points)
    zmin,zmax = extrema(p->dot(p,v),points)
    c = (Vec3f(xmin+xmax,0,0) + (ymin+ymax)*d + (zmin+zmax)*v)*0.5f0
    # Fit the perspective frustum including the nearest fronds.
    half = 0.428f0*FIELD
    scale = inv(maximum(points) do p
        w = p-c
        max(abs(w[1]),abs(dot(w,v)))/half+dot(w,d)/DISTANCE
    end)
    transform_point(p) = Point3f(scale*(rotate_point(p)-Vec3f(c[1],c[2],0)))
    return transform_point, Vec3f(0,0,scale*c[3]), d, v
end

function studio!(scene)
    # An opaque cyclorama receives shadows. Preserve any geometry below the floor.
    section = [(-18.,0.),(5.5,0.)]
    for a in range(0,pi/2; length=33)
        push!(section,(6.0+4sin(a),4-4cos(a)))
    end
    push!(section,(10.,4.5),(10.,18.))
    points = [Point3f(x,y,z) for (y,z) in section for x in (-18,18)]
    faces = GLTriangleFace[]
    for i in 1:2:length(points)-2
        push!(faces,GLTriangleFace(i,i+1,i+2),GLTriangleFace(i+2,i+1,i+3))
    end
    floor_mesh = GeometryBasics.normal_mesh(GeometryBasics.Mesh(points,faces))
    mesh!(scene,floor_mesh;material=Hikari.Diffuse(color=(0.671f0,0.64f0,0.59f0)))
    # Area lights outside the frame soften the cast shadows.
    function panel(center,width,height,color,power)
        normal = normalize(Vec3f(0,0,2)-center)
        u = 0.5f0*width*normalize(cross(Vec3f(0,0,1),normal))
        v = 0.5f0*height*cross(normal,normalize(u))
        pts = [Point3f(center+x*u+y*v) for (x,y) in ((-1,-1),(1,-1),(1,1),(-1,1))]
        panel_mesh = GeometryBasics.Mesh(pts,GLTriangleFace[(1,2,3),(1,3,4)])
        mesh!(scene,GeometryBasics.normal_mesh(panel_mesh);
              material=Hikari.Emission(color=color,strength=power))
    end
    panel(Vec3f(-3.55,-4.6,14.7),1.27f0,1.27f0,(1f0,0.95f0,0.86f0),367f0)
    panel(Vec3f(6,-5,4.5),4f0,4f0,(0.78f0,0.88f0,1f0),8.0f0)
    panel(Vec3f(0.7,6,11),2.7f0,2.7f0,(1f0,0.98f0,0.85f0),31f0)
end

function portrait(name, backend, res, spp; view=VIEWS[name], style=name, camera=nothing,
                  focus=nothing, magnification=1)
    res > 0 && spp > 0 || error("RES and SPP must be positive.")
    isfinite(magnification) && magnification > 0 || error("Expected a positive magnification")
    destdir = get(ENV,"DESTDIR",CACHE)
    mkpath(destdir)
    dest = joinpath(destdir,"$name.png")
    meshes = deserialize(joinpath(CACHE,"$name.bin"))
    transform_point, target, d, v = isnothing(camera) ? framing(name,meshes,view) : camera
    # A close-up keeps all meshes in the same lit studio. Focus is in metres
    # before the studio transform, in the unrotated plant coordinate system.
    isnothing(focus) || (target = Vec3f(transform_point(focus)))
    scene = Scene(;size=(res,res),lights=Makie.AbstractLight[Makie.AmbientLight(RGBf(0.31,0.36,0.43))])
    cam3d!(scene)
    studio!(scene)
    for k in sort!(collect(keys(meshes)))
        part = meshes[k]
        mesh_data = GeometryBasics.Mesh(transform_point.(part.points),
                                       GeometryBasics.TriangleFace{Int}.(part.faces))
        mesh!(scene,GeometryBasics.normal_mesh(mesh_data);material=material_for(style,k))
    end
    cam = cameracontrols(scene)
    cam.eyeposition[] = target+DISTANCE*d
    cam.lookat[] = target
    cam.upvector[] = v
    cam.fov[] = rad2deg(2atan(FIELD/(2DISTANCE*Float32(magnification))))
    update_cam!(scene,cam)
    # Hardware traversal on Metal for high triangle counts.
    screen = RayMakie.Screen(scene;device=backend,hw_accel=true,samples=8,max_depth=4,
        exposure=1f0,tonemap=:aces,gamma=2.2f0,denoise=true,
        denoise_config=Hikari.DenoiseConfig(iterations=style===:wheat ? 1 : 2))
    try
        image = Makie.colorbuffer(screen; clear=true,samples=spp)
        @assert size(image) == (res,res)
        FileIO.save(dest,image)
    finally
        close(screen)
    end
    println(dest)
    flush(stdout)
end
function render_profiles(names=isempty(ARGS) ? (:maize,:oil,:cacao,:coffee) : Symbol.(ARGS); views=VIEWS, styles=Dict())
    res = parse(Int,get(ENV,"RES","960"))
    spp = parse(Int,get(ENV,"SPP","160"))
    backend = Mantle.defaultbackend()
    println("RayMakie / Hikari • ", Mantle.devicename(Mantle.todevice(backend)),
            " • ",res," px, ",spp," samples per pixel")
    flush(stdout)
    for name in names
        @time portrait(name,backend,res,spp; view=views[name], style=get(styles,name,name))
    end
end
abspath(PROGRAM_FILE) == (@__FILE__) && render_profiles()
