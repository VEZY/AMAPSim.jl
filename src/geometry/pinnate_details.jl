# Included inside PinnateGeometry. All distances use metres.
# Allometries and tapered snags adapted from PalmStudio/XPalm.jl (MIT),
# src/vpalm at 101d03b. The optional ground constraint is independent.

function narrow_apex!(radii, opened, a)
    isempty(radii) && return
    # A circumference measured over cut bases can include a removable layer.
    shaft = 1-min(0.6,a.excluded_diameter_m/(2first(radii)))
    radii[1] *= shaft
    for i in 1:length(radii)-1
        rank = max(0,opened-i+1)
        radii[i+1] *= shaft*max(a.min_apex_ratio,-expm1(-a.apex_rate*rank))
    end
end

function junction(f,a)
    w = a.junction_intercept_m*f.growth+f.rachis*a.junction_slope
    return w,w*a.junction_aspect
end

# The optional proximal run spans one edge regardless of its physical length.
# Taper and roll use normalised arc length, including that edge.
function petiole_positions(f,n)
    get(f,:enclosed,0.)>0 || return range(0.,1.;length=n)
    return [0.; range(f.enclosed/f.petiole,1.;length=n-1)]
end

function tapered_petiole(f,a,base,sides)
    width,thickness = junction(f,a)
    u = petiole_positions(f,length(base))
    # Limit the adult base for juvenile or expanding cohorts.
    scale = min(f.growth,2hypot(f.origin[1],f.origin[2])/a.base_width_m)
    w = max(width,scale*a.base_width_m)
    # The adult sheath would engulf the collar on the earliest nodes.
    # Bound its depth by the available height even before ground support.
    h = min(max(thickness,scale*a.base_thickness_m),2f.origin[3])
    widths = w .+ (width-w).*u.^0.17
    heights = h .+ (thickness-h).*sqrt.(u)
    return tube(:Petiole,f.id,base,widths./2,sides; depths=heights./2)
end

function snag!(mesh,f,a)
    l,w,h = a.snag_dimensions_m
    # First two segments taper gently, the last ends in a single vertex.
    rad = radial(get(f,:insertion_azimuth,f.azimuth))
    lat = cross(UP,rad)
    d = direction(rad,deg2rad(55.))
    normal = cross(d,lat)
    scale = min(1.,2hypot(f.origin[1],f.origin[2])/w,2f.origin[3]/h)
    scale>0 || return
    start = length(mesh.points)
    for (x,y,z) in ((0.,1.,1.),(5/13,13/30,0.9),(10/13,11/30,0.7))
        for k in 0:5
            v = w*y*cospi(k/3)*lat + h*z*sinpi(k/3)*normal
            push!(mesh.points,Point(f.origin+scale*(l*x*d+0.5v)))
        end
    end
    push!(mesh.points,Point(f.origin+scale*l*d))
    for k in 0:5
        i,j = start+k+1,start+mod(k+1,6)+1
        for offset in (0,6)
            a1,b1 = i+offset,j+offset
            push!(mesh.faces,Face(a1,b1,b1+6),Face(a1,b1+6,a1+6))
        end
        push!(mesh.faces,Face(i+12,j+12,start+19))
    end
    for k in 2:5
        push!(mesh.faces,Face(start+1,start+k+1,start+k))
    end
end

# VPalm beta outline with the same 100-step reference integral, resampled
# on the requested mesh grid. Keep the integrated width at any resolution.
function beta_profile(pinna,x,n)
    mix(v) = v[1]+x*(v[2]-v[1])
    xm,ym = mix(pinna.peak_positions),mix(pinna.beta_scales)
    b = ((1-xm)*log(ym*xm*(1-xm))+(2xm-1)*log(xm))/(xm*log(xm)+(1-xm)*log1p(-xm))
    a = (1-2xm+b*xm)/(1-xm)
    (a>1 && b>1 && isfinite(a+b)) || throw(ArgumentError("Invalid beta profile"))
    shape(t) = t<=0 || t>=1 ? 0. : t^(a-1)*(1-t)^(b-1)/ym
    area = sum(i -> shape(i/100),1:100)/100
    k = clamp(round(Int,xm*n),1,n-1)
    t = [j<=k ? xm*j/k : xm+(1-xm)*(j-k)/(n-k) for j in 0:n]
    w = shape.(t)
    # Avoid collapsed end triangles at the base and tip.
    w[1] = shape(.01)
    w[end] = 1e-5
    scale = area/sum((w[j+1]+w[j])*(t[j+1]-t[j])/2 for j in 1:n)
    w .*= scale
    return (;t,w,area)
end

# Solve h + x sin(θ) + z cos(θ) >= 0 for each vertex relative to the
# insertion in the frond's radial plane. Rotate all parts by one angle.
# This is a geometric stop, not an elastic contact or a clipping operation.
function support_frond(parts,f,floor)
    a = radial(f.azimuth)
    h = f.origin[3]-floor
    h>=0 || throw(ArgumentError("The insertion is below the support plane"))
    lift = 0.
    for g in parts, p in GB.coordinates(g.ref_mesh.mesh)
        p[3]>=floor && continue
        v = p-f.origin
        x = v[1]*a[1]+v[2]*a[2]
        lift = max(lift,-asin(clamp(h/hypot(x,v[3]),0.,1.))-atan(v[3],x))
    end
    lift==0 && return parts,0.
    lift<=pi/2 || throw(ArgumentError("Cannot support this frond with a radial rotation of up to 90 degrees"))
    lift += 8eps(Float64)
    s,c = sincos(lift)
    function rotate(p)
        v = p-f.origin
        x = v[1]*a[1]+v[2]*a[2]
        q = Point(p+((c-1)*x-s*v[3])*a + (s*x+(c-1)*v[3])*UP)
        q[3]>=floor-1e-10 || throw(ArgumentError("Infeasible frond contact at site $(f.site)"))
        return q
    end
    out = map(parts) do g
        ref = g.ref_mesh
        m = GB.Mesh(rotate.(GB.coordinates(ref.mesh)),GB.faces(ref.mesh))
        PlantGeom.Geometry(ref_mesh=PlantGeom.RefMesh(ref.name,m,ref.material))
    end
    return out,rad2deg(lift)
end

# Site amplitudes follow a frond throughout its lifetime. Rank and opening
# scale those values without drawing new signs during scene generation.
function roll_angles(model,f)
    scale(v) = v[clamp(f.rank,1,length(v))]*f.opening
    site(v) = deg2rad(v[length(v)==1 ? 1 : f.site])
    c = site(model.base_roll_deg)*scale(model.base_roll_fractions)
    a = site(model.tip_roll_deg)*scale(model.tip_roll_fractions)
    return (;base=c,tip=a,power=model.roll_exponent)
end

roll_at(angles,x) = angles.base + (angles.tip-angles.base)*x^angles.power

function rolled_sides(points,lat,angle; positions=nothing)
    n = length(points)
    map(1:n) do k
        d = unit(points[min(k+1,n)]-points[max(k-1,1)])
        s,c = sincos(angle(isnothing(positions) ? (k-1)/(n-1) : positions[k]))
        c*lat+s*cross(d,lat)
    end
end
