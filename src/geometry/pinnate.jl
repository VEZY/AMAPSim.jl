# Detached pinnate crown. Only the emitted organs and the current development
# time come from the simulation. All coordinates in this visual MTG are metres.
module PinnateGeometry

import ..AMAPSim: ExpansionLaw, expansion_fraction, snapshot_table, DG
import MultiScaleTreeGraph as MTG
import PlantGeom, PlantSimEngine
using LinearAlgebra: cross, norm

const GB = PlantGeom.GeometryBasics
const V = GB.Vec{3,Float64}
const Point = GB.Point{3,Float64}
const Face = GB.TriangleFace{Int}
const UP = V(0,0,1)
# Keep the earlier surface and moment arms for unparameterised profiles.
const LEGACY_TAPER = (end_length_ratio=0.374006, end_width_ratio=0.374006)

function crown_parameters(models)
    c = get(models, :cohort, nothing)
    uniform = !isnothing(c) && haskey(c, :end_length_ratio)
    return uniform ? (nothing, c) : (c, LEGACY_TAPER)
end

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
    c, taper = crown_parameters(plant.profile.models)
    spinose = haskey(taper,:spine_pairs)
    function height(i)
        i==0 && return 0.
        isnothing(c) && return s.stem_height_m*i/s.sites
        i<=s.sites || throw(ArgumentError("Stem growth table ends at site $(s.sites)"))
        return c.height_profile[i]*s.stem_height_m
    end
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
    # Increasing the retained count by at most one per opening avoids
    # restoring a discarded leaf as a juvenile crown gains capacity.
    retained = spinose ? clamp(round(Int,latest*taper.retention_rate),2,s.crown_size) : s.crown_size
    mature = spinose ? taper.mature_site : 0.65*s.sites
    fronds = map(leaves) do f
        site = Int(f.attr_BearerAxisInternodeIndex)
        rank = max(0, latest-site+1)
        u = clamp((rank-1)/(retained-1),0.,1.)
        age = max(0.,time-start(f))
        growth = expansion_fraction(elongation,age)
        opening = expansion_fraction(unfolding,age)
        # Size and juvenile posture belong to the cohort, not its current rank.
        # A steep juvenile rise followed by saturation is used for crowns
        # with persistent petiole bases and cohort-dependent retention.
        scale = 0.08+0.92*(spinose ? sqrt(min(1.,site/mature)) : smooth(site/mature))
        posture = 0.68+0.32*smooth(site/(0.30*s.sites))
        angle = 9+s.declination_deg*u^0.78
        base_angle, tip_angle = deg2rad(0.8angle)*posture, deg2rad(angle)*posture
        cohort = 0
        extra_load = 0.
        pairs = s.leaflets_per_side
        relative = 1.
        if !isnothing(c)
            # The oldest measured cohort also sets the juvenile asymptote.
            first = s.sites - length(c.rachis_profile) + 1
            cohort = clamp(site-first+1,1,length(c.rachis_profile))
            scale = site>=first ? 1. : 0.06+0.94*smooth(site/first)
            relative = c.rachis_profile[cohort]
            pairs = max(1,round(Int,pairs*c.density_profile[cohort]*scale))
            i = clamp(rank,1,length(c.join_profile))
            base_angle = deg2rad(s.declination_deg*c.inclination_profile[i])
            tip_angle = max(base_angle,deg2rad(s.declination_deg*c.join_profile[i]))
            extra_load = 9.80665*c.fresh_masses_kg[cohort]/(relative*s.rachis_length_m)
        end
        azimuth = Float64(f.attr_Phyllotaxy)+pi/2
        bearer = f.attr_BearerInternodeID
        h = z[bases[bearer]+1]
        origin = h*UP+stem_radius(s,length(wood),h,last(z))*radial(azimuth)
        (; id=f.node_id,bearer,site,rank,u,growth,opening,scale,origin,azimuth,
           opening_time=start(f)+e.opening_delay,
           base_angle,tip_angle,cohort,pairs,extra_load,
           petiole=growth*(s.petiole_length_m*scale)*relative,
           rachis=growth*(s.rachis_length_m*scale)*relative)
    end
    return (; time,z,fronds,retained,source=MTG.node_id(result.topology.plant))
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
    q = (r.load_n_m+f.extra_load)*f.scale^2*f.growth^2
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
function spatial(f, s, r, mode, taper=LEGACY_TAPER)
    u = [1e-7, 0.336231351023383, 0.672462702046766, 0.836231351023383, 1.]
    stem = [0.,0.648524097435024,0.277401814695433,0.0601164171693578,0.0139576707001849]
    side = [0.,0.0658151279405379,0.201957451540734,0.105263443497354,0.0475385258600695]
    d = V(sin(f.tip_angle),0,cos(f.tip_angle))
    points = [x*f.rachis*d for x in u]
    q = (r.load_n_m+f.extra_load)*f.scale^2*f.growth^2
    mass = (q*f.rachis/9.80665)/(sum(stem)+2sum(side))
    x = 0.6636
    ratio(t) = t < x ? 0.522+t*(1.5789-0.522)/x : 1.5789+(1.0053-1.5789)*(t-x)/(1-x)
    height = (0.014*f.rachis*0.522).*(1 .+ r.taper.*u.^3)
    mid = 0.5.*(u.+[0.;u[1:4]])
    k = taper.end_length_ratio
    arm = 0.1*s.leaflet_length_m*f.scale*f.growth.*(k .+ (1-k).*sinpi.(mid))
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

function _relative(x,profile,exponent)
    left,right,peak = profile
    edge,span = x<peak ? (left,peak) : (right,1-peak)
    return 1 - (1-edge)*(abs(x-peak)/span)^exponent
end

function frond(s, r, f, mode; sections=36, leaflet_segments=7, cohort=nothing, taper=LEGACY_TAPER)
    a = radial(f.azimuth)
    lat = cross(UP,a)
    world(v) = v[1]*a+v[2]*lat+v[3]*UP
    base = path(f.origin,a,range(f.base_angle,f.tip_angle; length=9),f.petiole)
    if mode in (:vpalm, :balanced)
        q = spatial(f,s,r,mode,taper)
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
    count = f.pairs
    points = sizehint!(Point[],6*(leaflet_segments+1)*count)
    faces = sizehint!(Face[],8*leaflet_segments*count)
    for j in 1:count
        x = (j-0.5)/count
        if isnothing(cohort)
            # Normalise at the largest *sampled* leaflet, also for even counts.
            denom = isodd(count) ? 1. : cospi(0.5/count)
            aₗ, aᵥ = taper.end_length_ratio, taper.end_width_ratio
            len = s.leaflet_length_m*(aₗ+(1-aₗ)*sinpi(x)/denom)*f.scale*f.growth
            width = s.leaflet_width_m*(aᵥ+(1-aᵥ)*sinpi(x)/denom)*f.scale*f.growth
        else
            c = cohort
            x += (1-mod(j-1,3))*c.group_offset/count
            x = (1+c.spacing_shape)*x^2/(1+c.spacing_shape*x^2)
            len = s.leaflet_length_m*c.length_profile[f.cohort]*_relative(x,c.pinna_length,2)*f.scale*f.growth
            width = s.leaflet_width_m*c.width_profile[f.cohort]*_relative(x,c.pinna_width,1)*f.scale*f.growth
        end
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
            if haskey(taper,:spine_pairs)
                drop = deg2rad(taper.pinna_drop_deg*(1+0.12cos(0.52j+phase))*f.opening)
            end
            if !isnothing(cohort)
                c = cohort
                bins = length(c.upper_frequency)
                bin = min(bins,1+floor(Int,bins*x))
                z = mod(0.61803398875j+0.317f.site+0.137side,1.)
                plane = z < c.upper_frequency[bin] ? 1 : z>1-c.lower_frequency[bin] ? -1 : 0
                C,A = c.axial_base_deg,c.axial_tip_deg
                B = 2*c.axial_slope*C
                axial = sqrt(max(0.,C^2+B*x+(A^2-C^2-B)*x^3))
                alpha = deg2rad((axial+2.6sin(2.31j+phase))*f.opening)
                beta = deg2rad(4+plane*(15+18sinpi(x))+5.1sin(2.03j-phase))
                drop = deg2rad((c.pinna_drop_deg+11sin(1.7j+f.site+side)+6cos(0.52j+phase))*f.opening)
            end
            dir = cos(alpha)*d+sin(alpha)*(cos(beta)*(side*across)+sin(beta)*up)
            blade!(points,faces,p,dir,len,width,deg2rad(s.fold_deg),drop,
                   leaflet_segments,s.leaflet_exponent)
        end
    end
    return petiole, rachis, geometry(:Leaflets,f.id,points,faces,(0.25,0.49,0.12))
end

function _spines!(owner, f, taper)
    a = radial(f.azimuth)
    lat = cross(UP,a)
    base = path(f.origin,a,range(f.base_angle,f.tip_angle; length=9),f.petiole)
    spines = DG.Mesh()
    for j in 1:taper.spine_pairs
        x = (j-0.5)/taper.spine_pairs
        t = 0.08+0.9x
        k = 1+floor(Int,8t)
        p = base[k]+(8t-k+1)*(base[k+1]-base[k])
        axis = unit(base[k+1]-base[k])
        len = ((1-x)*taper.basal_spine_m+x*taper.distal_spine_m)*f.growth*f.scale
        for side in (-1,1)
            d = unit(axis+side*(0.6+x)*lat+0.25cross(axis,lat))
            DG.rod!(spines,p,p+len*d,0.044len,0.001len; sides=4)
        end
    end
    n = DG.part!(owner,:Spines,spines,:petiole; source=f.id)
    n[:SpinePairs] = taper.spine_pairs
end

# These are display parts of the subtending internode. The rank clock
# starts at the actual opening of the corresponding younger leaf.
function _pendant!(owner, f, e, b)
    f.site >= b.first_site && mod(f.site-b.first_site,b.bunch_interval)==0 || return
    index = searchsortedfirst(e.fronds,(site=f.site+b.first_rank-1,); by=x->x.site)
    index <= length(e.fronds) || return
    onset = e.fronds[index].opening_time
    u = smooth((e.time-onset)/b.bunch_duration)
    u>1e-6 || return
    stems,fruit = DG.Mesh(),DG.Mesh()
    spread = f.scale*sqrt(u)
    reach = b.stalk_reach_m*spread
    axis = radial(f.azimuth+0.38)
    path = [f.origin+reach*(t*axis+(1.05t-1.10t^2)*UP) for t in 0.:0.125:1.]
    DG.tube!(stems,path,range(0.04reach,0.022reach;length=9))
    root = last(path)
    size = f.scale*u
    # Keep dense clusters lightweight. Spend more of the mesh budget on
    # individual fruit surfaces in clusters with only a few large fruits.
    sides,rings = b.strands*b.fruits_per_strand<=24 ? (20,14) : (8,6)
    for i in 1:b.strands
        az = 2.39996323i+f.azimuth
        v = radial(az)
        radius = b.cluster_radius_m*sqrt((i-0.5)/b.strands)
        drop = b.strand_drop_m*(0.9+0.1sin(2.7i))
        point(t) = root+spread*(radius*(1-(1-t)^4)*v-drop*t*UP)
        arm = [point(t) for t in 0:0.125:1]
        DG.tube!(stems,arm,spread*min(0.008,0.12b.fruit_radius_m);sides=5)
        for j in 1:b.fruits_per_strand
            t = 1-0.65*(b.fruits_per_strand-j)/b.fruits_per_strand
            k = min(8,1+floor(Int,8t))
            p = arm[k]+(8t-k+1)*(arm[k+1]-arm[k])
            d = unit((isodd(j) ? 0.4 : -0.4)*v-UP)
            len = size*b.fruit_length_m
            DG.ellipsoid!(fruit,p+0.5len*d,d,len,size*b.fruit_radius_m;sides,rings)
        end
    end
    cluster = DG.part!(owner,:Infructescence,stems,:fiber;source=f.bearer)
    cluster[:VisibleFrom] = onset
    cluster[:Expansion] = u
    mat = u<0.7 ? :young : b.fruit_material
    n = DG.part!(cluster,:Fruit,fruit,mat;source=f.bearer)
    n[:FruitCount] = b.strands*b.fruits_per_strand
end

function _cluster!(owner, f, e, bunch, s)
    bunch.first_rank<=f.rank<=bunch.last_rank || return
    haskey(bunch,:strands) && return _pendant!(owner,f,e,bunch)
    mod(f.site-1,bunch.bunch_interval)==0 || return
    u = smooth((e.time-bunch.bunch_onset)/bunch.bunch_duration)*
        smooth((f.rank-bunch.first_rank+1)/max(1,0.12s.crown_size))*f.scale
    u>1e-6 || return
    radius = u*bunch.cluster_radius_m
    center = f.origin + radius*(1.25radial(f.azimuth+0.37) + 0.54UP)
    stalk,fruits = DG.Mesh(),DG.Mesh()
    DG.rod!(stalk,f.origin,center,0.30radius,0.24radius)
    DG.ellipsoid!(stalk,center,UP,2.1radius,0.94radius)
    for j in 1:bunch.fruits_per_cluster
        h = 2*(j-0.5)/bunch.fruits_per_cluster-1
        axis = radial(j*2.39996323)*sqrt(1-h^2)+UP*h
        DG.ellipsoid!(fruits,center+radius*(axis+0.12h*UP),axis,
            u*bunch.fruit_length_m,u*bunch.fruit_radius_m;sides=6,rings=5)
    end
    cluster = DG.part!(owner,:Infructescence,stalk,:fiber;source=f.bearer)
    DG.part!(cluster,:Fruit,fruits,:fruit;source=f.bearer)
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
        f.rank <= e.retained || continue
        owners[f.id] = MTG.Node(root,MTG.NodeMTG(:+,:Leaf,i,2),
            Dict{Symbol,Any}(:SourceID=>f.id, :BearerID=>f.bearer, :Rank=>f.rank,
                :Expansion=>f.growth, :Opening=>f.opening, :Insertion=>f.site))
    end
    radii = [stem_radius(s,length(e.z)-1,h,last(e.z)) for h in e.z]
    stem = tube(:Stem,0,[h*UP for h in e.z],radii,fill(V(1,0,0),length(e.z)); resolution=16)
    trunk = MTG.Node(root,MTG.NodeMTG(:/,:Stem,1,2),Dict{Symbol,Any}(:geometry=>stem,:SourceID=>e.source))
    cohort, taper = crown_parameters(plant.profile.models)
    bunch = get(plant.profile.models,:bunch,nothing)
    stub_ratio = !isnothing(cohort) ? cohort.stub_ratio : get(taper,:stub_ratio,0.)
    stubs = DG.Mesh()
    for f in e.fronds
        if stub_ratio>0 && f.rank>e.retained
            a = radial(f.azimuth)
            radius = stem_radius(s,length(e.z)-1,f.origin[3],last(e.z))
            DG.rod!(stubs,f.origin-0.24radius*a,
                f.origin+stub_ratio*radius*(a+0.75UP),0.38radius,0.26radius;sides=6)
        end
        haskey(owners,f.id) || continue
        parts = frond(s,r,f,mode; sections,leaflet_segments,cohort,taper)
        owners[f.id][:LeafletPairs] = f.pairs
        haskey(taper,:spine_pairs) && _spines!(owners[f.id],f,taper)
        isnothing(bunch) || _cluster!(owners[f.id],f,e,bunch,s)
        for (name,geom) in zip((:Petiole,:Rachis,:Leaflets),parts)
            MTG.Node(owners[f.id],MTG.NodeMTG(:/,name,1,3),
                     Dict{Symbol,Any}(:geometry=>geom,:SourceID=>f.id))
        end
    end
    DG.part!(trunk,:PetioleBase,stubs,:fiber;source=e.source)
    return root
end

end # module PinnateGeometry

function profile_geometry(::ProfileModel{:shape,:pinnate}, plant::ProfiledPlant; bending=nothing, kwargs...)
    return PinnateGeometry.build(plant; bending, kwargs...)
end
