# Detached pinnate crown. Only the emitted organs and the current development
# time come from the simulation. All coordinates in this visual MTG are metres.
module PinnateGeometry

import ..AMAPSim: ExpansionLaw, expansion_fraction, snapshot_table
import MultiScaleTreeGraph as MTG
import PlantGeom, PlantSimEngine
using LinearAlgebra: cross, norm

const GB = PlantGeom.GeometryBasics
const V = GB.Vec{3,Float64}
const Point = GB.Point{3,Float64}
const Face = GB.TriangleFace{Int}
const UP = V(0,0,1)
const END_RATIO = 0.374006  # Relative size of the first and last leaflets.

unit(v) = v / norm(v)
radial(a) = V(cos(a),sin(a),0)
direction(a,b) = sin(b)*a + cos(b)*UP
function smooth(x)
    u = clamp(x,0.,1.)
    return u*u*(3-2u)
end

function stem_radius(s, n, z, height)
    r = 0.5*s.stem_diameter_m*(0.12+0.88*smooth(n/(s.sites*0.45)))
    return r*(1+0.26*exp(-z/(r*2.7))-0.12*smooth((z/height-0.85)/0.15))
end

function state(plant)
    result = plant.result
    s, e = plant.profile.models.shape, plant.profile.models.expansion
    time = PlantSimEngine.model_status(result.model, result.topology.plant).development_time
    rows = snapshot_table(result; attributes=(:RuntimeScaffold, :EmissionTime,
        :BearerInternodeID, :BearerAxisInternodeIndex, :Phyllotaxy))
    wood = filter(x -> x.symbol === :Internode && x.attr_RuntimeScaffold !== true, rows)
    leaves = filter(x -> x.symbol === :Leaf, rows)
    sort!(wood; by=x -> x.attr_EmissionTime)
    sort!(leaves; by=x -> x.attr_BearerAxisInternodeIndex)
    elongation = ExpansionLaw(duration=e.duration, initial=e.initial)
    unfolding = ExpansionLaw(duration=e.opening_duration, initial=e.opening_initial,
                             delay=e.opening_delay)
    stem = ExpansionLaw(duration=0.30*10/(s.sites+0.35), initial=0.08)
    height(i) = s.stem_height_m*i/s.sites
    z = zeros(length(wood)+1)
    for (i,w) in enumerate(wood)
        age = max(0., time-w.attr_EmissionTime)
        z[i+1] = z[i]+(height(i)-height(i-1))*expansion_fraction(stem,age)
    end
    bases = Dict(w.node_id => i for (i,w) in enumerate(wood))
    # A retrospective lateral can have an earlier clock than its bearer.
    start(f) = max(wood[bases[f.attr_BearerInternodeID]].attr_EmissionTime, f.attr_EmissionTime)
    latest = maximum((Int(f.attr_BearerAxisInternodeIndex) for f in leaves
        if start(f)+e.opening_delay <= time); init=0)
    fronds = map(leaves) do f
        site = Int(f.attr_BearerAxisInternodeIndex)
        rank = max(0, latest-site+1)
        u = clamp((rank-1)/(s.crown_size-1),0.,1.)
        age = max(0.,time-start(f))
        growth = expansion_fraction(elongation,age)
        opening = expansion_fraction(unfolding,age)
        # Size and juvenile posture belong to the cohort, not its current rank.
        scale = 0.08+0.92*smooth(site/(0.65*s.sites))
        posture = 0.68+0.32*smooth(site/(0.30*s.sites))
        angle = 9+s.declination_deg*u^0.78
        azimuth = Float64(f.attr_Phyllotaxy)+pi/2
        bearer = f.attr_BearerInternodeID
        h = z[bases[bearer]+1]
        origin = h*UP+stem_radius(s,length(wood),h,last(z))*radial(azimuth)
        (; id=f.node_id,bearer,site,rank,u,growth,opening,scale,origin,azimuth,
           base_angle=deg2rad(0.8angle)*posture, tip_angle=deg2rad(angle)*posture,
           petiole=growth*(s.petiole_length_m*scale), rachis=growth*(s.rachis_length_m*scale))
    end
    return (; time,z,fronds,source=MTG.node_id(result.topology.plant))
end

function path(origin,a,angles,len)
    n = length(angles)-1
    points = V[origin]
    for j in 1:n
        push!(points,last(points)+direction(a,(angles[j]+angles[j+1])/2)*(len/n))
    end
    return points
end

# Inextensible planar beam with uniform vertical load. Accumulate distal
# moments from the tip and integrate curvature back from the clamped end.
function planar(f, r, n)
    ds = f.rachis/n
    q = r.load_n_m*f.scale^2*f.growth^2
    angles = fill(f.tip_angle,n+1)
    moments = zeros(n+1)
    for _ in 1:80
        weight = 0.
        for j in n:-1:1
            dx = ds*sin((angles[j]+angles[j+1])/2)
            moments[j] = moments[j+1]+dx*(weight+0.5*q*ds)
            weight += q*ds
        end
        a = f.tip_angle
        residual = 0.
        for j in 1:n
            a += ds*(moments[j]+moments[j+1])/(2*r.rigidity_nm2)
            delta = a-angles[j+1]
            residual = max(residual,abs(delta))
            angles[j+1] += 0.55*delta
        end
        residual < 1e-8 && return angles
    end
    error("Planar bending did not converge. Check rigidity_nm2 and load_n_m.")
end

# Five stations and mass fractions from PalmStudio/XPalm.jl 101d03b (MIT),
# src/vpalm/architecture/compute_properties_rachis.jl. Material properties
# and total load are supplied by the active profile in Pa and N/m.
function spatial(f, s, r, mode)
    u = [1e-7, 0.336231351023383, 0.672462702046766, 0.836231351023383, 1.]
    stem = [0.,0.648524097435024,0.277401814695433,0.0601164171693578,0.0139576707001849]
    side = [0.,0.0658151279405379,0.201957451540734,0.105263443497354,0.0475385258600695]
    d = V(sin(f.tip_angle),0,cos(f.tip_angle))
    points = [x*f.rachis*d for x in u]
    q = r.load_n_m*f.scale^2*f.growth^2
    mass = (q*f.rachis/9.80665)/(sum(stem)+2sum(side))
    x = 0.6636
    ratio(t) = t < x ? 0.522+t*(1.5789-0.522)/x : 1.5789+(1.0053-1.5789)*(t-x)/(1-x)
    height = (0.014*f.rachis*0.522).*(1 .+ r.taper.*u.^3)
    mid = 0.5.*(u.+[0.;u[1:4]])
    arm = 0.1*s.leaflet_length_m*f.scale*f.growth.*(END_RATIO .+ (1-END_RATIO).*sinpi.(mid))
    f.rank < 3 && fill!(arm,1e-8)
    return PlantGeom.bend_axis(points; sections=1:5,width=height./ratio.(u),height,
        mass=mass.*stem,mass_right=mass.*side,mass_left=mass.*side,lever_arm=arm,
        initial_twist=deg2rad(r.twist_deg*f.opening).*u, elastic_modulus=r.elastic_modulus_pa,
        shear_modulus=r.shear_modulus_pa, gravity=9.80665, npoints=100, steps=15,
        section_grid=100, angle_limit=deg2rad(21.), mode)
end

function geometry(name,id,points,faces,color)
    ref = PlantGeom.RefMesh(string(name,"_",id),GB.Mesh(points,faces),PlantGeom.RGB(color...))
    return PlantGeom.Geometry(ref_mesh=ref)
end

function tube(name,id,centres,radii,sides; resolution=8)
    points, faces = Point[], Face[]
    for (j,p) in enumerate(centres)
        d = unit(centres[min(j+1,end)]-centres[max(1,j-1)])
        up = unit(cross(d,sides[j]))
        side = cross(up,d)
        offset = length(points)
        for k in 0:resolution-1
            point = p+radii[j]*(side*cospi(2k/resolution)+up*sinpi(2k/resolution))
            push!(points,Point(point))
            j == 1 && continue
            a, b = offset+k+1, offset+mod(k+1,resolution)+1
            push!(faces,Face(a-resolution,b-resolution,a),Face(a,b-resolution,b))
        end
    end
    color = name === :Stem ? (0.45,0.30,0.18) : (0.52,0.54,0.21)
    return geometry(name,id,points,faces,color)
end

# Two folded half blades follow an arc-length midrib. Keep the point of
# maximum width at 38% of the length when changing the mesh resolution.
function blade!(points,faces,p,d,len,width,fold,droop,n,exponent)
    side = cross(UP,d)
    side = norm(side)>1e-10 ? unit(side) : V(1,0,0)
    a = cross(side,UP)
    start = acos(clamp(d[3],-1.,1.))
    peak = clamp(round(Int,0.38n),1,n-1)
    previous = 0.
    for j in 0:n
        t = j<=peak ? 0.38*j/peak : 0.38+0.62*(j-peak)/(n-peak)
        if j>0
            angle = start+droop*((previous+t)/2)^1.25
            p += direction(a,angle)*(len*(t-previous))
        end
        previous = t
        up = cross(direction(a,start+droop*t^1.25),side)
        edge, span = t<0.38 ? (0.22,0.38) : (0.008,0.62)
        w = width*0.5*(1-(1-edge)*(abs(t-0.38)/span)^exponent)
        across, rise = w*cos(fold)*side, w*sin(fold)*up
        k = length(points)
        push!(points,Point(p+rise-across),Point(p),Point(p+rise+across))
        j == 0 && continue
        push!(faces,Face(k-2,k+1,k-1),Face(k-1,k+1,k+2),Face(k-1,k+2,k),Face(k,k+2,k+3))
    end
end

function frond(s, r, f, mode; sections=36, leaflet_segments=7)
    a = radial(f.azimuth)
    lat = cross(UP,a)
    world(v) = v[1]*a+v[2]*lat+v[3]*UP
    base = path(f.origin,a,range(f.base_angle,f.tip_angle; length=9),f.petiole)
    if mode in (:vpalm, :balanced)
        q = spatial(f,s,r,mode)
        n = length(q.points)-1
        axis = [last(base)+world(point) for point in q.points]
        sides = [world(frame[:,2]) for frame in q.frames]
    else
        n = sections
        if mode === :planar
            angles = planar(f,r,n)
        else
            drop = deg2rad(s.droop_deg)*f.opening*(0.30+0.70*sinpi(0.82*f.u)^0.65)
            angles = [f.tip_angle+drop*(j/n)^1.2 for j in 0:n]
        end
        axis = path(last(base),a,angles,f.rachis)
        sides = fill(lat,n+1)
    end
    radius = f.rachis*0.007
    petiole = tube(:Petiole,f.id,base,range(2radius,radius; length=9),fill(lat,9))
    rachis = tube(:Rachis,f.id,axis,range(radius,0.055radius; length=n+1),sides)
    count = s.leaflets_per_side
    points = sizehint!(Point[],6*(leaflet_segments+1)*count)
    faces = sizehint!(Face[],8*leaflet_segments*count)
    for j in 1:count
        x = (j-0.5)/count
        factor = END_RATIO+(1-END_RATIO)*sinpi(x)/(isodd(count) ? 1. : cospi(0.5/count))
        len = s.leaflet_length_m*factor*f.scale*f.growth
        width = s.leaflet_width_m*factor*f.scale*f.growth
        k = min(n,1+floor(Int,x*n))
        t = x*n-(k-1)
        p = (1-t)*axis[k]+t*axis[k+1]
        if mode in (:vpalm, :balanced)
            # Spatial frames already contain the twist.
            frame = (1-t)*q.frames[k]+t*q.frames[k+1]
            d = unit(world(frame[:,1]))
            up = unit(cross(d,world(frame[:,2])))
            across = cross(up,d)
        else
            d = direction(a,(1-t)*angles[k]+t*angles[k+1])
            up = cross(d,lat)
            angle = deg2rad(r.twist_deg*x*f.opening)
            across = cos(angle)*lat+sin(angle)*up
            up = cos(angle)*up-sin(angle)*lat
        end
        # Illustrative deviations stay attached to the site across snapshots.
        for side in (-1,1)
            phase = 1.7231*f.site+0.81*side
            alpha = deg2rad((71-15x-26x^5+2.6sin(2.31j+phase))*f.opening)
            beta = deg2rad(12-13x+5.1sin(2.03j-phase))
            drop = deg2rad((88-27x+6cos(0.52j+phase))*f.opening)
            dir = cos(alpha)*d+sin(alpha)*(cos(beta)*(side*across)+sin(beta)*up)
            blade!(points,faces,p,dir,len,width,deg2rad(s.fold_deg),drop,
                   leaflet_segments,s.leaflet_exponent)
        end
    end
    return petiole, rachis, geometry(:Leaflets,f.id,points,faces,(0.25,0.49,0.12))
end

function build(plant; bending=nothing, sections=36, leaflet_segments=7)
    s, r = plant.profile.models.shape, plant.profile.models.rachis
    mode = something(bending,r.mode)
    mode in (:prescribed,:planar,:vpalm,:balanced) || throw(ArgumentError(
        "Unknown bending mode $mode. Choose :prescribed, :planar, :vpalm or :balanced."))
    if mode in (:vpalm,:balanced) && !isdefined(PlantGeom,:bend_axis)
        throw(ArgumentError("Bending mode $mode requires PlantGeom.bend_axis (PlantGeom.jl PR #193). " *
                            "Use :prescribed or :planar with this version of PlantGeom."))
    end
    all(n -> n isa Integer && n >= 2, (sections,leaflet_segments)) ||
        throw(ArgumentError("sections and leaflet_segments must be integers of at least two"))
    e = state(plant)
    root = MTG.Node(MTG.NodeMTG(:/,:Plant,1,1),Dict{Symbol,Any}(:Time=>e.time))
    length(e.z) == 1 && return root
    owners = Dict{Int,typeof(root)}()
    for (i,f) in enumerate(e.fronds)
        f.rank <= s.crown_size || continue
        owners[f.id] = MTG.Node(root,MTG.NodeMTG(:+,:Leaf,i,2),
            Dict{Symbol,Any}(:SourceID=>f.id, :BearerID=>f.bearer, :Rank=>f.rank,
                :Expansion=>f.growth, :Opening=>f.opening, :Insertion=>f.site))
    end
    radii = [stem_radius(s,length(e.z)-1,h,last(e.z)) for h in e.z]
    stem = tube(:Stem,0,[h*UP for h in e.z],radii,fill(V(1,0,0),length(e.z)); resolution=16)
    MTG.Node(root,MTG.NodeMTG(:/,:Stem,1,2),Dict{Symbol,Any}(:geometry=>stem,:SourceID=>e.source))
    for f in e.fronds
        haskey(owners,f.id) || continue
        parts = frond(s,r,f,mode; sections,leaflet_segments)
        for (name,geom) in zip((:Petiole,:Rachis,:Leaflets),parts)
            MTG.Node(owners[f.id],MTG.NodeMTG(:/,name,1,3),
                     Dict{Symbol,Any}(:geometry=>geom,:SourceID=>f.id))
        end
    end
    return root
end

end # module PinnateGeometry

function profile_geometry(::LeafModel{:shape,:pinnate}, plant::ProfiledPlant; bending=nothing, kwargs...)
    return PinnateGeometry.build(plant; bending, kwargs...)
end
