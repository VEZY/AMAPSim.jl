# Detached pinnate crown. Only the emitted organs and the current development
# time come from the simulation. All coordinates in this visual MTG are metres.
module PinnateGeometry

import ..AMAPSim: ExpansionLaw, expansion_fraction, snapshot_table, DG, _juvenile_cohort, _check_curvature
import MultiScaleTreeGraph as MTG
import PlantGeom, PlantSimEngine
using LinearAlgebra: cross, norm, dot

const GB = PlantGeom.GeometryBasics
const V = GB.Vec{3,Float64}
const Point = GB.Point{3,Float64}
const Face = GB.TriangleFace{Int}
const UP = V(0,0,1)
# Keep the earlier surface and moment arms for unparameterised profiles.
const LEGACY_TAPER = (end_length_ratio=0.374006, end_width_ratio=0.374006)

function crown_parameters(models)
    c = get(models, :cohort, nothing)
    if haskey(models, :allometry)
        c = _juvenile_cohort(c, models.shape, models.allometry)
    end
    if haskey(models, :curvature)
        c = merge(c, (;opening_curvature=models.curvature, opening_initial=models.expansion.opening_initial))
    end
    if haskey(models, :rest_shape)
        rest = models.rest_shape
        c = merge(c, (;rest_drop_deg=rest.rest_drop_deg))
        if haskey(rest,:initial_drop_deg)
            c = merge(c, (;initial_drop_deg=rest.initial_drop_deg, rest_exponent=rest.rest_exponent,
                           opening_initial=models.expansion.opening_initial))
        end
    end
    uniform = !isnothing(c) && haskey(c, :end_length_ratio)
    taper = uniform ? c : LEGACY_TAPER
    if haskey(models, :deployment)
        taper = merge(taper, (;deployment=models.deployment))
    end
    if haskey(models, :pinna_profile)
        taper = merge(taper, (;pinna_profile=models.pinna_profile))
    end
    return (uniform ? nothing : c, taper)
end

unit(v) = v / norm(v)
radial(a) = V(cos(a),sin(a),0)
direction(a,b) = sin(b)*a + cos(b)*UP
function smooth(x)
    u = clamp(x,0.,1.)
    return u*u*(3-2u)
end

include("pinnate_details.jl")

function stem_radius(s, n, z, height)
    r = 0.5*s.stem_diameter_m*(0.12+0.88*smooth(n/(s.sites*0.45)))
    return r*(1+0.26*exp(-z/(r*2.7))-0.12*smooth((z/height-0.85)/0.15))
end

# The establishment table describes the bare base, including flare.
function establishment_radius(s, model, opened, z, height)
    0<=opened<=s.sites || throw(ArgumentError("Stem establishment ends at site $(s.sites)"))
    r = 0.5*s.stem_diameter_m*model.basal_diameter_ratios[opened+1]/(1+model.basal_flare)
    return r*(1+model.basal_flare*exp(-z/(r*2.7))-0.12*smooth((z/height-0.85)/0.15))
end

# Recompute the most distal cut from the opening clock. A later, lighter
# intervention cannot restore a discarded leaf, even when skipping stages.
function retained_ranks(limit, pruning, latest)
    removed = 0
    for (at,keep) in zip(pruning.prune_at, pruning.keep_open)
        at>latest && break
        removed = max(removed,at-keep)
    end
    return removed==0 ? limit : min(limit,latest-removed)
end

# Integrate the shared environment over this frond's own exposure.
# Intervals are left closed. The final rate continues beyond the table.
function green_age(m, start, time)
    time <= start && return 0.
    age = 0.
    for i in eachindex(m.ageing_times)
        t = m.ageing_times[i]
        t >= time && break
        stop = i == length(m.ageing_times) ? time : min(time,m.ageing_times[i+1])
        age += max(0.,stop-max(t,start))*m.ageing_rates[i]
    end
    return age
end

# Normalise each opening channel independently of the field rank.
function opening_progress(opening, initial)
    (opening >= 1 || initial >= 1) && return 1.
    return clamp((opening-initial)/(1-initial), 0., 1.)
end

function curvature_shape(c, opening)
    final = c.curvature_shape
    haskey(c, :opening_curvature) || return final
    m = c.opening_curvature
    p = opening_progress(opening, c.opening_initial)
    (p == 1 || m.initial_shape == final) && return final
    w = p^m.curvature_exponent
    return (1-w)*m.initial_shape + w*final
end

# Fraction of the angular change along relative arc length, not curvature
# in radians per metre. The end tangents do not depend on k.
turn_fraction(u, k) = (1+k)*u^2/(1+k*u^2)

function rest_drop(c, opening)
    haskey(c,:initial_drop_deg) || return c.rest_drop_deg * opening
    progress = opening_progress(opening, c.opening_initial)
    progress == 1 && return c.rest_drop_deg
    return c.initial_drop_deg + (c.rest_drop_deg-c.initial_drop_deg)*progress^c.rest_exponent
end

function rest_profile(c, opening, shift=0.)
    drop = deg2rad(rest_drop(c, opening) + shift)
    k = curvature_shape(c, opening)
    return u -> -drop * turn_fraction(u, k)
end

# Interpolate the petiole's two zenith angles. The rachis mechanics
# receives the changing junction direction as its boundary condition.
function inclination_fraction(m, opening, initial)
    progress = opening_progress(opening, initial)
    progress == 1 && return 1.
    return m.initial_fraction + (1-m.initial_fraction)*progress^m.inclination_exponent
end

# Use the exact legacy clock at unit span, including endpoint rounding.
function posture_clock(e, age, opening, span)
    span == 1 && return opening
    law = ExpansionLaw(duration=e.opening_duration*span, initial=e.opening_initial,
                       delay=e.opening_delay)
    return expansion_fraction(law,age)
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
    # Field ranks may count fully unfolded leaves only. Earlier spears keep
    # their insertion and their expansion clock while they have rank zero.
    full = get(something(c,taper),:rank_at_full_opening,false)
    rank_time(f) = start(f)+e.opening_delay+(full ? e.opening_duration : 0.)
    latest = maximum((Int(f.attr_BearerAxisInternodeIndex) for f in leaves
        if rank_time(f) <= time); init=0)
    # Increasing the retained count by at most one per opening avoids
    # restoring a discarded leaf as a juvenile crown gains capacity.
    retained = spinose ? clamp(round(Int,latest*taper.retention_rate),2,s.crown_size) : s.crown_size
    models = plant.profile.models
    haskey(models,:pruning) && (retained = retained_ranks(retained,models.pruning,latest))
    if haskey(models,:frond_longevity)
        longevity = models.frond_longevity
        # Older fronds have at least the exposure of younger ones. Taking
        # the last expired site also handles a direct jump across seasons.
        expired = maximum((Int(f.attr_BearerAxisInternodeIndex) for f in leaves
            if green_age(longevity,rank_time(f),time) >= longevity.green_duration); init=0)
        expired > 0 && (retained = min(retained,latest-expired))
    end
    radius(h) = haskey(models,:establishment) ?
        establishment_radius(s,models.establishment,latest,h,last(z)) :
        stem_radius(s,length(wood),h,last(z))
    radii = isempty(wood) ? Float64[] : radius.(z)
    haskey(models,:attachment) && narrow_apex!(radii,latest,models.attachment)
    mature = spinose ? taper.mature_site : 0.65*s.sites
    fronds = map(leaves) do f
        site = Int(f.attr_BearerAxisInternodeIndex)
        rank = max(0, latest-site+1)
        u = clamp((rank-1)/max(1,retained-1),0.,1.)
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
        tilt_opening = rest_opening = opening
        rest_shift = 0.
        if haskey(models,:frond_posture)
            m = models.frond_posture
            w = m.posture_weights[clamp(rank,1,length(m.posture_weights))]
            tilt_opening = posture_clock(e,age,opening,m.inclination_span)
            rest_opening = posture_clock(e,age,opening,m.rest_span)
            tip_angle = clamp(tip_angle + deg2rad(w*m.junction_shift_deg),base_angle,pi)
            if !iszero(m.rest_shift_deg)
                prog = opening_progress(rest_opening,e.opening_initial)
                rest_shift = w*m.rest_shift_deg*prog^models.rest_shape.rest_exponent
            end
        end
        if haskey(models, :inclination)
            k = inclination_fraction(models.inclination, tilt_opening, e.opening_initial)
            base_angle *= k
            tip_angle *= k
        end
        azimuth = Float64(f.attr_Phyllotaxy)+pi/2
        bearer = f.attr_BearerInternodeID
        h = z[bases[bearer]+1]
        origin = h*UP+radii[bases[bearer]+1]*radial(azimuth)
        # A site stays with the same leaf as its rank changes. Keep the
        # botanical insertion fixed when changing the free axis bearing.
        atsite(xs) = xs[length(xs)==1 ? 1 : site]
        insertion_azimuth = azimuth
        lateral_peak = 0.
        if haskey(models,:departure)
            azimuth += deg2rad(atsite(models.departure.bearing_offsets_deg))
            lateral_peak = deg2rad(atsite(models.departure.lateral_peaks_deg))
        end
        potential = growth*(s.petiole_length_m*scale)*relative
        rachis = growth*(s.rachis_length_m*scale)*relative
        if haskey(models,:axial_lengths)
            potential *= atsite(models.axial_lengths.petiole_factors)
            factor_L = atsite(models.axial_lengths.rachis_factors)
            rachis *= factor_L
            # Keep the cohort's tabulated tissue mass for legacy loading.
            # Volume-based loading recomputes sections and mass downstream.
            extra_load /= factor_L
        end
        petiole = potential
        enclosed = 0.
        if haskey(models,:petiole)
            m = models.petiole
            if haskey(m,:enclosed_fractions)
                j = clamp(rank,1,length(m.length_fractions))
                petiole *= m.length_fractions[j]
                enclosed = petiole*m.enclosed_fractions[j]
            else
                xs = m.exposed_fractions
                petiole *= xs[clamp(rank,1,length(xs))]
            end
        end
        factor = if haskey(models,:stiffness)
            xs = models.stiffness.elastic_factors
            xs[min(rank+1,length(xs))]
        else
            1.
        end
        (; id=f.node_id,bearer,site,rank,u,growth,opening,scale,origin,azimuth,
           opening_time=start(f)+e.opening_delay, rank_time=rank_time(f),
           base_angle,tip_angle,cohort,pairs,extra_load,tilt_opening,rest_opening,rest_shift,
           petiole, enclosed, elastic_factor=factor,
           rachis,lateral_peak,insertion_azimuth)
    end
    return (; time,z,radii,fronds,retained,source=MTG.node_id(result.topology.plant))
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
function spatial_inputs(f, s, r, taper=LEGACY_TAPER; attachment=nothing,cohort=nothing,roll=nothing,
                        mass_model=nothing, section_profile=nothing)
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
    width = height./ratio.(u)
    twist = deg2rad(r.twist_deg*f.opening).*u
    if !isnothing(attachment)
        w,h = junction(f,attachment)
        height = h.*(1 .+ r.taper.*u.^3)
        width = w.*(1 .+ r.taper.*u.^3).*0.522./ratio.(u)
        width[1] = w
        if !isnothing(cohort)
            # Fresh mass is the rachis alone. Use the same lateral fractions
            # as the standalone VPalm model. load_n_m is an extra line load.
            mass = q*f.rachis/9.80665
            if f.rank>=3
                arm = (0.1*s.leaflet_length_m*cohort.length_profile[f.cohort]*f.scale*f.growth) .*
                      [_relative(t,cohort.pinna_length,2) for t in mid]
            end
        end
        fill!(twist,f.rank<3 ? 0. : deg2rad(r.twist_deg*f.opening))
    end
    isnothing(roll) || fill!(twist,roll.base)
    if !isnothing(section_profile)
        function local_factors(values)
            j = length(values)==5 ? 0 : 5*(f.cohort-1)
            return view(values,j+1:j+5)
        end
        width .*= local_factors(section_profile.width_factors)
        height .*= local_factors(section_profile.height_factors)
    end
    axial, lateral = mass.*stem, mass.*side
    if !isnothing(mass_model)
        isdefined(PlantGeom,:axis_interval_volumes) ||
            throw(ArgumentError("RachisMass requires PlantGeom.axis_interval_volumes"))
        volumes = PlantGeom.axis_interval_volumes(points;sections=1:5,width,height,section_grid=100)
        fresh = mass_model.density_kg_m3 .* volumes
        tissue = sum(fresh)
        axial = mass_model.distribution===:volume ? fresh : (tissue/sum(stem)).*stem
        lateral = (tissue*mass_model.leaflet_mass_ratio/(2sum(side))).*side
        if haskey(taper,:pinna_profile) && taper.pinna_profile.lateral_mass===:planform
            lateral .*= pinna_load_ratios(taper.pinna_profile,f,cohort,u)
        end
        # The external load acts along the actual length. It is not
        # part of the tissue mass used to infer lateral organ masses.
        ds = diff([0.;u]) .* f.rachis
        axial .+= (r.load_n_m*f.scale^2*f.growth^2/9.80665) .* ds
    end
    return (; points,sections=1:5,width,height,
        mass=axial,mass_right=lateral,mass_left=copy(lateral),lever_arm=arm,
        initial_twist=twist, elastic_modulus=r.elastic_modulus_pa*get(f,:elastic_factor,1.),
        shear_modulus=r.shear_modulus_pa, gravity=9.80665, npoints=100, steps=15,
        section_grid=100, angle_limit=deg2rad(21.))
end

function spatial(f, s, r, mode, taper=LEGACY_TAPER; loading=nothing, mechanics=nothing,
                 pinna=nothing, cohort=nothing, leaflet_segments=7, sections=36, kwargs...)
    inputs = spatial_inputs(f,s,r,taper;cohort,kwargs...)
    options = Base.structdiff(inputs,(points=nothing,))
    rest_opening, rest_shift = get(f,:rest_opening,f.opening), get(f,:rest_shift,0.)
    if !isnothing(cohort) && haskey(cohort,:rest_drop_deg) && !iszero(rest_drop(cohort,rest_opening) + rest_shift)
        mode === :gravity || throw(ArgumentError("RachisRestShape requires gravity bending"))
        hasmethod(PlantGeom.bend_axis, Tuple{typeof(inputs.points)}, (:rest_elevation,)) ||
            throw(ArgumentError("RachisRestShape requires PlantGeom.bend_axis with rest_elevation support"))
        options = merge(options, (;rest_elevation=rest_profile(cohort,rest_opening,rest_shift)))
    end
    if mode === :gravity
        hasmethod(PlantGeom.bend_axis, Tuple{typeof(inputs.points)}, (:solver,)) ||
            throw(ArgumentError("Gravity bending requires PlantGeom.bend_axis with equilibrium support"))
        # Request equilibrium even when PlantGeom still defaults to increments.
        # Only a profile explicitly archived with the old solver opts out.
        solver = isnothing(mechanics) ? :equilibrium : get(mechanics,:solver,:equilibrium)
        options = merge(options,(;solver))
    end
    if isnothing(loading) && isnothing(mechanics)
        return PlantGeom.bend_axis(inputs.points; options...,mode)
    end
    mode === :gravity || throw(ArgumentError("LateralLoad and RachisMechanics require gravity bending"))
    expand(v) = [v[1]; length(v)==1 ? fill(v[1],4) : v]
    total = options.mass_left .+ options.mass_right
    share = isnothing(loading) ? fill(.5,length(total)) : expand(loading.left_fractions)
    left = total .* share
    arm = copy(options.lever_arm)
    shift = zeros(length(total))
    height = zeros(length(total))
    if !isnothing(mechanics) && mechanics.lever_source === :leaflets && f.rank >= 3
        bins = leaflet_centres(s,r,f,inputs.points;cohort,taper,pinna,leaflet_segments,sections)
        for i in 2:length(total)
            # Sparse juvenile crowns may lack leaflets in an interval.
            # Retain the reference arm there, with no centroid shift.
            min(bins[i,1,1],bins[i,2,1]) > 0 || continue
            l,b = bins[i,1,2],bins[i,2,2]
            arm[i] = (b-l)/2
            shift[i] = (b+l)/2
            height[i] = share[i]*bins[i,1,3]+(1-share[i])*bins[i,2,3]
        end
    end
    if !isnothing(loading)
        scale = expand(loading.lever_multipliers)
        arm .*= scale
        shift .*= scale
        height .+= arm .* expand(loading.normal_ratios)
    end
    extra = isnothing(mechanics) ? (;) : (;torsion_model=mechanics.torsion_model,lateral_offset=shift)
    return PlantGeom.bend_axis(inputs.points; options...,mode,extra...,mass_left=left,
        mass_right=total.-left,lever_arm=arm,normal_offset=height)
end

function geometry(name,id,points,faces,color)
    ref = PlantGeom.RefMesh(string(name,"_",id),GB.Mesh(points,faces),PlantGeom.RGB(color...))
    return PlantGeom.Geometry(ref_mesh=ref)
end

function tube(name,id,centres,radii,sides; resolution=8,depths=radii)
    points, faces = Point[], Face[]
    for (j,p) in enumerate(centres)
        d = unit(centres[min(j+1,end)]-centres[max(1,j-1)])
        up = unit(cross(d,sides[j]))
        side = cross(up,d)
        offset = length(points)
        for k in 0:resolution-1
            point = depths === radii ? p+radii[j]*(side*cospi(2k/resolution)+up*sinpi(2k/resolution)) :
                p+(radii[j]*cospi(2k/resolution)*side+depths[j]*sinpi(2k/resolution)*up)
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
function blade!(points,faces,p,d,len,width,fold,droop,n,exponent,beta=nothing)
    side = cross(UP,d)
    side = norm(side)>1e-10 ? unit(side) : V(1,0,0)
    a = cross(side,UP)
    start = acos(clamp(d[3],-1.,1.))
    peak = clamp(round(Int,0.38n),1,n-1)
    previous = 0.
    for j in 0:n
        t = isnothing(beta) ? (j<=peak ? 0.38*j/peak : 0.38+0.62*(j-peak)/(n-peak)) : beta.t[j+1]
        if j>0
            angle = start+droop*((previous+t)/2)^1.25
            p += direction(a,angle)*(len*(t-previous))
        end
        previous = t
        up = cross(direction(a,start+droop*t^1.25),side)
        edge, span = t<0.38 ? (0.22,0.38) : (0.008,0.62)
        w = width*0.5*(isnothing(beta) ? 1-(1-edge)*(abs(t-0.38)/span)^exponent : beta.w[j+1])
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

function prescribed_angles(s, f, c, n)
    if !isnothing(c) && haskey(c,:tip_declinations_deg)
        # A prescribed tangent field (Perez et al. 2016, eq. 8).
        i = clamp(f.rank,1,length(c.tip_declinations_deg))
        delta = (deg2rad(c.tip_declinations_deg[i])-f.tip_angle)*f.opening
        k = curvature_shape(c, f.opening)
        return [f.tip_angle + delta*turn_fraction(u,k) for u in range(0.,1.;length=n+1)]
    end
    drop = deg2rad(s.droop_deg)*f.opening*(0.30+0.70*sinpi(0.82*f.u)^0.65)
    return [f.tip_angle+drop*(j/n)^1.2 for j in 0:n]
end

# I is the anatomical insertion, O the end of the enclosed run and C the
# junction. A single connected mesh follows I–O–C. Only O–C turns toward C.
function petiole_path(f,a,n; free_only=false)
    enclosed = get(f,:enclosed,0.)
    origin = f.origin + enclosed*UP
    angles = range(f.base_angle,f.tip_angle; length=n)
    peak = get(f,:lateral_peak,0.)
    if iszero(peak)
        base = path(origin,a,angles,f.petiole-enclosed)
    else
        # Redirect unit tangents rather than translating the rachis. The
        # first and last free edges keep their unperturbed directions.
        n>=4 || throw(ArgumentError("A lateral petiole needs at least three free edges"))
        lat = cross(UP,a)
        ds = (f.petiole-enclosed)/(n-1)
        base = V[origin]
        for j in 1:n-1
            u = (j-1)/(n-2)
            v = direction(a,(angles[j]+angles[j+1])/2)
            s,c = sincos(peak*sinpi(u))
            push!(base,last(base)+ds*(c*v+s*lat))
        end
    end
    enclosed>0 && !free_only && pushfirst!(base,f.origin)
    return base
end

function frond(s, r, f, mode; sections=36, leaflet_segments=7, cohort=nothing, taper=LEGACY_TAPER, attachment=nothing, pinna=nothing, roll=nothing, loading=nothing, mechanics=nothing,
               mass_model=nothing, section_profile=nothing)
    a = radial(f.azimuth)
    lat = cross(UP,a)
    world(v) = v[1]*a+v[2]*lat+v[3]*UP
    base = petiole_path(f,a,isnothing(attachment) ? 9 : 16)
    if mode in (:vpalm, :balanced, :gravity)
        q = spatial(f,s,r,mode,taper;attachment,cohort,roll,loading,mechanics,pinna,leaflet_segments,sections,
                    mass_model,section_profile)
        angles = nothing
        n = length(q.points)-1
        axis = [last(base)+world(point) for point in q.points]
        sides = [world(frame[:,2]) for frame in q.frames]
    else
        q = nothing
        n = sections
        if mode === :planar
            angles = planar(f,r,n)
        else
            angles = prescribed_angles(s,f,cohort,n)
        end
        axis = path(last(base),a,angles,f.rachis)
        sides = isnothing(roll) ? fill(lat,n+1) : rolled_sides(axis,lat,x -> roll_at(roll,x))
    end
    petiole_sides = isnothing(roll) ? fill(lat,length(base)) : rolled_sides(base,lat,x -> roll.base*x; positions=petiole_positions(f,length(base)))
    radius = f.rachis*0.007
    if isnothing(attachment)
        radii = get(f,:enclosed,0.)>0 ? radius.*(2 .- petiole_positions(f,length(base))) :
            range(2radius,radius; length=length(base))
        petiole = tube(:Petiole,f.id,base,radii,petiole_sides)
        rachis = tube(:Rachis,f.id,axis,range(radius,0.055radius; length=n+1),sides)
    else
        petiole = tapered_petiole(f,attachment,base,petiole_sides)
        w,h = junction(f,attachment)
        radii = range(w/2,f.growth*attachment.distal_width_m/2;length=n+1)
        depths = [(h/2)*(1+r.taper*(j/n)^3) for j in 0:n]
        rachis = tube(:Rachis,f.id,axis,radii,sides; depths)
    end
    blades = leaflet_mesh(s,r,f,axis,angles,q;cohort,taper,pinna,roll,leaflet_segments)
    return petiole, rachis, blades
end

# Use the actual insertion coordinate after grouping and spacing.
# The shared clock still controls the rachis, roll and frond rank.
@inline function pinna_opening(opening, x, taper)
    haskey(taper, :deployment) || return opening
    d = taper.deployment
    u = d.direction === :tip_first ? 1 - x : x
    return clamp((opening - d.lag_fraction*u)/(1 - d.lag_fraction), 0., 1.)
end

# Normalised attachment abscissa, after grouping, shared by geometry and measurements.
function pinna_position(j,count,c)
    x = (j-0.5)/count
    isnothing(c) && return x
    x += (1-mod(j-1,3))*c.group_offset/count
    return (1+c.spacing_shape)*x^2/(1+c.spacing_shape*x^2)
end

# If A is a projected azimuth and B a transverse inclination, the
# normalised local vector is proportional to (cos(A), ±sin(A), sin(A)tan(B)).
function spatial_pinna_angle(A,B)
    abs(B)<π/2 || throw(ArgumentError("Projected pinna angles require |plane| < 90 degrees"))
    return atan(sin(A),cos(A)*cos(B))
end

function pinna_adjustment(profile,x,site)
    xs = profile.positions
    i = clamp(searchsortedlast(xs,x),1,length(xs)-1)
    t = clamp((x-xs[i])/(xs[i+1]-xs[i]),0.,1.)
    w = profile.site_weights[length(profile.site_weights)==1 ? 1 : site]
    blend(v,base=1.) = base + w*((v[i]-base) + t*(v[i+1]-v[i]))
    return (length=blend(profile.length_factors), axial=blend(profile.axial_factors),
            spread=blend(profile.plane_factors), plane=deg2rad(blend(profile.plane_offsets_deg,0.)),
            projected=profile.axial_measure===:projected ? w : 0., drop=blend(profile.drop_factors))
end

# A sensitivity assumption of unchanged fresh mass per unit L × W in each
# interval. Shape constants, pair multiplicity and growth factors cancel.
# No dependence on triangulation, inclination, visibility or bending.
function pinna_load_ratios(profile,f,c,stations)
    base = zeros(length(stations))
    change = zeros(length(stations))
    for j in 1:f.pairs
        x = pinna_position(j,f.pairs,c)
        i = max(2,searchsortedfirst(stations,x))
        weight = _relative(x,c.pinna_length,2)*_relative(x,c.pinna_width,1)
        base[i] += weight
        change[i] += weight*(pinna_adjustment(profile,x,f.site).length-1)
    end
    return [iszero(base[i]) ? 1. : 1 + change[i]/base[i] for i in eachindex(base)]
end

# Use the same leaflet assembly for the unloaded offsets and final mesh.
function leaflet_mesh(s,r,f,axis,angles,q;cohort,taper,pinna,roll,leaflet_segments,moments=nothing)
    n = length(axis)-1
    a = radial(f.azimuth)
    lat = cross(UP,a)
    world(v) = v[1]*a+v[2]*lat+v[3]*UP
    count = f.pairs
    points = sizehint!(Point[],6*(leaflet_segments+1)*count)
    faces = sizehint!(Face[],8*leaflet_segments*count)
    for j in 1:count
        x = pinna_position(j,count,cohort)
        if isnothing(cohort)
            # Normalise at the largest *sampled* leaflet, also for even counts.
            denom = isodd(count) ? 1. : cospi(0.5/count)
            aₗ, aᵥ = taper.end_length_ratio, taper.end_width_ratio
            len = s.leaflet_length_m*(aₗ+(1-aₗ)*sinpi(x)/denom)*f.scale*f.growth
            width = s.leaflet_width_m*(aᵥ+(1-aᵥ)*sinpi(x)/denom)*f.scale*f.growth
        else
            c = cohort
            len = s.leaflet_length_m*c.length_profile[f.cohort]*_relative(x,c.pinna_length,2)*f.scale*f.growth
            width = s.leaflet_width_m*c.width_profile[f.cohort]*_relative(x,c.pinna_width,1)*f.scale*f.growth
        end
        k = min(n,1+floor(Int,x*n))
        t = x*n-(k-1)
        p = (1-t)*axis[k]+t*axis[k+1]
        if !isnothing(q)
            # Spatial frames already contain the twist.
            frame = (1-t)*q.frames[k]+t*q.frames[k+1]
            d = unit(world(frame[:,1]))
            up = unit(cross(d,world(frame[:,2])))
            across = cross(up,d)
        else
            d = direction(a,(1-t)*angles[k]+t*angles[k+1])
            up = cross(d,lat)
            angle = isnothing(roll) ? deg2rad(r.twist_deg*x*f.opening) : roll_at(roll,x)
            across = cos(angle)*lat+sin(angle)*up
            up = cos(angle)*up-sin(angle)*lat
        end
        unfolded = pinna_opening(f.opening, x, taper)
        adjust = haskey(taper,:pinna_profile) ? pinna_adjustment(taper.pinna_profile,x,f.site) : nothing
        isnothing(adjust) || (len *= adjust.length)
        outline = isnothing(pinna) ? nothing : beta_profile(pinna,x,leaflet_segments)
        # Illustrative deviations stay attached to the site across snapshots.
        for side in (-1,1)
            phase = 1.7231*f.site+0.81*side
            alpha = deg2rad((71-15x-26x^5+2.6sin(2.31j+phase))*unfolded)
            beta = deg2rad(12-13x+5.1sin(2.03j-phase))
            drop = deg2rad((88-27x+6cos(0.52j+phase))*unfolded)
            if haskey(taper,:spine_pairs)
                drop = deg2rad(taper.pinna_drop_deg*(1+0.12cos(0.52j+phase))*unfolded)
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
                alpha = deg2rad((axial+2.6sin(2.31j+phase))*unfolded)
                beta = deg2rad(4+plane*(15+18sinpi(x))+5.1sin(2.03j-phase))
                drop = deg2rad((c.pinna_drop_deg+11sin(1.7j+f.site+side)+6cos(0.52j+phase))*unfolded)
            end
            if !isnothing(adjust)
                alpha *= adjust.axial
                beta = beta*adjust.spread + adjust.plane
                if adjust.projected>0 && unfolded>0
                    # Convert at full expansion before applying the opening law.
                    A = alpha/unfolded
                    alpha += adjust.projected*unfolded*(spatial_pinna_angle(A,beta)-A)
                end
                drop *= adjust.drop
                abs(alpha)<=π && abs(drop)<=π ||
                    throw(ArgumentError("PinnaProfile axial angle or blade drop exceeds 180 degrees"))
            end
            dir = cos(alpha)*d+sin(alpha)*(cos(beta)*(side*across)+sin(beta)*up)
            blade!(points,faces,p,dir,len,width,deg2rad(s.fold_deg),drop,
                   leaflet_segments,s.leaflet_exponent,outline)
            if !isnothing(moments)
                stations, sums = moments
                i = max(2,searchsortedfirst(stations,x))
                jside = side < 0 ? 1 : 2
                for index in (length(faces)-4*leaflet_segments+1):length(faces)
                    face = faces[index]
                    area = GB.area(points,face)
                    displacement = ((points[face[1]]-p)+(points[face[2]]-p)+(points[face[3]]-p))/3
                    sums[i,jside,1] += area
                    sums[i,jside,2] += area*dot(displacement,across)
                    sums[i,jside,3] += area*dot(displacement,up)
                end
            end
        end
    end
    return geometry(:Leaflets,f.id,points,faces,(0.25,0.49,0.12))
end

# First area moments in each blade's unrolled transverse frame. Offsets
# are frozen during loading. The prescribed path supplies the direction
# of gravity for drooping blades, independent of the mechanical result.
function leaflet_centres(s,r,f,stations;cohort=nothing,taper=LEGACY_TAPER,pinna=nothing,
                         leaflet_segments=7,sections=36)
    u = norm.(stations)./norm(last(stations))
    sums = zeros(length(u),2,3)
    # The mechanical shape law only changes the unloaded beam. Preserve
    # the original moment estimates, including for a zero rest drop.
    ref = !isnothing(cohort) && haskey(cohort,:opening_curvature) ?
          Base.structdiff(cohort,(opening_curvature=nothing,)) : cohort
    angles = prescribed_angles(s,f,ref,sections)
    axis = path(zero(V),radial(f.azimuth),angles,f.rachis)
    leaflet_mesh(s,r,f,axis,angles,nothing;cohort,taper,pinna,leaflet_segments,
        roll=(;base=0.,tip=0.,power=1.),moments=(u,sums))
    for k in axes(sums,1), side in 1:2
        area = sums[k,side,1]
        if area > 0
            sums[k,side,2] /= area
            sums[k,side,3] /= area
        end
    end
    return sums
end

function _spines!(owner, f, taper, attachment)
    a = radial(f.azimuth)
    lat = cross(UP,a)
    n = get(f,:enclosed,0.)>0 && !isnothing(attachment) ? 15 : 8
    base = petiole_path(f,a,n+1;free_only=true)
    spines = DG.Mesh()
    for j in 1:taper.spine_pairs
        x = (j-0.5)/taper.spine_pairs
        t = 0.08+0.9x
        k = 1+floor(Int,n*t)
        p = base[k]+(n*t-k+1)*(base[k+1]-base[k])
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
# starts at the selected rank-one event of the corresponding younger leaf.
function _pendant!(owner, f, e, b)
    f.site >= b.first_site && mod(f.site-b.first_site,b.bunch_interval)==0 || return
    index = searchsortedfirst(e.fronds,(site=f.site+b.first_rank-1,); by=x->x.site)
    index <= length(e.fronds) || return
    onset = e.fronds[index].rank_time
    u = smooth((e.time-onset)/b.bunch_duration)
    u>1e-6 || return
    stems,fruit = DG.Mesh(),DG.Mesh()
    spread = f.scale*sqrt(u)
    reach = b.stalk_reach_m*spread
    axis = radial(f.insertion_azimuth+0.38)
    path = [f.origin+reach*(t*axis+(1.05t-1.10t^2)*UP) for t in 0.:0.125:1.]
    DG.tube!(stems,path,range(0.04reach,0.022reach;length=9))
    root = last(path)
    size = f.scale*u
    # Keep dense clusters lightweight. Spend more of the mesh budget on
    # individual fruit surfaces in clusters with only a few large fruits.
    sides,rings = b.strands*b.fruits_per_strand<=24 ? (20,14) : (8,6)
    for i in 1:b.strands
        az = 2.39996323i+f.insertion_azimuth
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
    center = f.origin + radius*(1.25radial(f.insertion_azimuth+0.37) + 0.54UP)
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
    # A prescribed preview of a physical profile never invokes the beam.
    # Validation of the stored mode remains strict when reading the profile.
    preview = mode === :prescribed && r.mode === :gravity
    if !preview && !(mode === :gravity && r.mode === :prescribed)
        _check_curvature(plant.profile.models, mode)
    end
    haskey(plant.profile.models,:stiffness) && mode !== :gravity && !preview &&
        throw(ArgumentError("RachisStiffness requires gravity bending"))
    mode in (:prescribed,:planar,:vpalm,:balanced,:gravity) || throw(ArgumentError(
        "Unknown bending mode $mode. Choose :gravity for mechanics or :prescribed for a drawing."))
    if mode in (:vpalm,:balanced,:gravity) && !isdefined(PlantGeom,:bend_axis)
        throw(ArgumentError("Bending mode $mode requires PlantGeom.bend_axis (PlantGeom.jl PR #193). " *
                            "Use :prescribed for a drawing with this version of PlantGeom."))
    end
    all(n -> n isa Integer && n >= 2, (sections,leaflet_segments)) ||
        throw(ArgumentError("sections and leaflet_segments must be integers of at least two"))
    e = state(plant)
    root = MTG.Node(MTG.NodeMTG(:/,:Plant,1,1),Dict{Symbol,Any}(:Time=>e.time))
    root[:Bending] = mode
    if mode === :gravity
        root[:GravitySolver] = haskey(plant.profile.models,:mechanics) ?
            get(plant.profile.models.mechanics,:solver,:equilibrium) : :equilibrium
    end
    length(e.z) == 1 && return root
    owners = Dict{Int,typeof(root)}()
    for (i,f) in enumerate(e.fronds)
        f.rank <= e.retained || continue
        attrs = Dict{Symbol,Any}(:SourceID=>f.id, :BearerID=>f.bearer, :Rank=>f.rank,
            :Expansion=>f.growth, :Opening=>f.opening, :Insertion=>f.site)
        if haskey(plant.profile.models,:frond_longevity)
            attrs[:GreenAge] = green_age(plant.profile.models.frond_longevity,f.rank_time,e.time)
        end
        if haskey(plant.profile.models,:allometry)
            attrs[:FieldSite] = f.site - plant.profile.models.allometry.prior_sites
        end
        if haskey(plant.profile.models,:departure)
            attrs[:LateralPeakDeg] = rad2deg(f.lateral_peak)
            attrs[:BearingDeg] = mod(rad2deg(f.azimuth),360)
        end
        owners[f.id] = MTG.Node(root,MTG.NodeMTG(:+,:Leaf,i,2),attrs)
    end
    stem = tube(:Stem,0,[h*UP for h in e.z],e.radii,fill(V(1,0,0),length(e.z)); resolution=16)
    trunk = MTG.Node(root,MTG.NodeMTG(:/,:Stem,1,2),Dict{Symbol,Any}(:geometry=>stem,:SourceID=>e.source))
    cohort, taper = crown_parameters(plant.profile.models)
    bunch = get(plant.profile.models,:bunch,nothing)
    stub_ratio = !isnothing(cohort) ? cohort.stub_ratio : get(taper,:stub_ratio,0.)
    attachment = get(plant.profile.models,:attachment,nothing)
    pinna = get(plant.profile.models,:pinna,nothing)
    roll_model = get(plant.profile.models,:roll,nothing)
    loading = get(plant.profile.models,:loading,nothing)
    mechanics = get(plant.profile.models,:mechanics,nothing)
    mass_model = get(plant.profile.models,:rachis_mass,nothing)
    section_profile = get(plant.profile.models,:rachis_sections,nothing)
    if preview
        loading = mechanics = mass_model = section_profile = nothing
    end
    if mode !== :gravity && !(isnothing(mass_model) && isnothing(section_profile))
        throw(ArgumentError("RachisMass and RachisSections require gravity bending"))
    end
    if mode !== :gravity && !(isnothing(loading) && isnothing(mechanics))
        throw(ArgumentError("LateralLoad and RachisMechanics require gravity bending"))
    end
    support = get(plant.profile.models,:support,nothing)
    stubs = DG.Mesh()
    for f in e.fronds
        if !isnothing(attachment) && f.rank>e.retained
            snag!(stubs,f,attachment)
        elseif stub_ratio>0 && f.rank>e.retained
            a = radial(f.insertion_azimuth)
            radius = hypot(f.origin[1],f.origin[2])
            DG.rod!(stubs,f.origin-0.24radius*a,
                f.origin+stub_ratio*radius*(a+0.75UP),0.38radius,0.26radius;sides=6)
        end
        if !haskey(owners,f.id)
            # Loss of green foliage leaves the axillary fruit in place.
            # Preserve the internode source on the detached stem instead.
            if (haskey(plant.profile.models,:pruning) || haskey(plant.profile.models,:frond_longevity)) && !isnothing(bunch)
                _cluster!(trunk,f,e,bunch,s)
            end
            continue
        end
        roll = isnothing(roll_model) ? nothing : roll_angles(roll_model,f)
        if haskey(plant.profile.models,:frond_posture)
            owners[f.id][:InclinationProgress] = opening_progress(f.tilt_opening,plant.profile.models.expansion.opening_initial)
            owners[f.id][:RestProgress] = opening_progress(f.rest_opening,plant.profile.models.expansion.opening_initial)
        end
        if haskey(plant.profile.models,:curvature) || haskey(plant.profile.models,:rest_shape)
            owners[f.id][:CurvatureShape] = curvature_shape(cohort,f.rest_opening)
            if mode === :gravity && haskey(cohort,:rest_drop_deg)
                owners[f.id][:RestDropDeg] = rest_drop(cohort,f.rest_opening) + f.rest_shift
            end
        end
        parts = frond(s,r,f,mode; sections,leaflet_segments,cohort,taper,attachment,pinna,roll,loading,mechanics,
                      mass_model,section_profile)
        if !isnothing(roll)
            owners[f.id][:BaseRollDeg] = rad2deg(roll.base)
            mode in (:prescribed,:planar) && (owners[f.id][:TipRollDeg] = rad2deg(roll.tip))
        end
        if !isnothing(support)
            parts,lift = support_frond(parts,f,support.floor_z_m)
            owners[f.id][:SupportAngleDeg] = lift
        end
        if haskey(plant.profile.models,:petiole) && haskey(plant.profile.models.petiole,:enclosed_fractions)
            owners[f.id][:EnclosedPetioleM] = f.enclosed
            owners[f.id][:FreePetioleM] = f.petiole-f.enclosed
        end
        if mode === :gravity && haskey(plant.profile.models,:stiffness)
            owners[f.id][:ElasticModulusPa] = r.elastic_modulus_pa*f.elastic_factor
        end
        owners[f.id][:LeafletPairs] = f.pairs
        haskey(taper,:spine_pairs) && _spines!(owners[f.id],f,taper,attachment)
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
