"""Scale-free comparisons in the image plane. See references/photometry.md."""
module PhotoComparison

function span(x, r)
    isfinite(r) && r >= 0 && isfinite(x) && x > 2r ||
        throw(ArgumentError("Unresolved span or invalid pointing radius"))
    return x
end

"""Measure horizontal and vertical extents from four extrema, in image coordinates."""
function extent(left, right, top, bottom; radius=0)
    w = span(right[1]-left[1], radius)
    h = span(bottom[2]-top[2], radius)
    ratio(a,b) = (value=a/b, lower=(a-2radius)/(b+2radius), upper=(a+2radius)/(b-2radius))
    return (width=w, height=h, wh=ratio(w,h), hw=ratio(h,w))
end

"""Unsigned change of direction through q. Straight continuation gives zero degrees."""
function turn(p, q, tip; radius=0)
    u, v = q .- p, tip .- q
    a = span(hypot(u...),radius)
    b = span(hypot(v...),radius)
    value = atand(abs(u[1]*v[2]-u[2]*v[1]), u[1]*v[1]+u[2]*v[2])
    e = asind(2radius/a) + asind(2radius/b)
    return (;value, lower=max(0.,value-e), upper=min(180.,value+e))
end

"""Orthographic view. Azimuth rotates the screen x axis about z. Image y points down."""
function camera(azimuth, elevation=0)
    sa,ca = sincosd(azimuth)
    se,ce = sincosd(elevation)
    return p -> (ca*p[1]+sa*p[2], sa*se*p[1]-ca*se*p[2]-ce*p[3])
end

function projected(points, view)
    xmin,ymin,xmax,ymax = Inf,Inf,-Inf,-Inf
    for p in points
        x,y = view(p)
        xmin,ymin = min(x,xmin),min(y,ymin)
        xmax,ymax = max(x,xmax),max(y,ymax)
    end
    return extent((xmin,0),(xmax,0),(0,ymin),(0,ymax))
end

"""Signed projected inclination of a bearer from the upward image vertical."""
function inclination(p, q; radius=0)
    span(hypot(q[1]-p[1],q[2]-p[2]),radius)
    return atand(q[1]-p[1], p[2]-q[2])
end

"""
Choose an orthographic azimuth using only the signed inclinations of visible
bearers. Each 3D pair runs base to apex. Supply the observed slopes in degrees.
Use ordered=false only when matching unlabelled bearers by slope is justified.
The best residual measures agreement of the support, not confidence in pose.
"""
function register(bearers,observed; ordered=true, candidates=0:359, elevation=0)
    length(bearers)==length(observed)>0 || throw(ArgumentError("Unmatched bearers"))
    all(isfinite,observed) && !isempty(candidates) || throw(ArgumentError("Invalid pose grid or observation"))
    target=ordered ? observed : sort(collect(observed))
    best=nothing
    for angle in candidates
        view=camera(angle,elevation)
        xy=[view.(pair) for pair in bearers]
        any(t->t[1]==t[2],xy) && continue
        slopes=[inclination(t...) for t in xy]
        perm=ordered ? collect(eachindex(slopes)) : sortperm(slopes)
        loss=sum(abs2(mod(a-b+180,360)-180) for (a,b) in zip(slopes[perm],target))/length(target)
        if isnothing(best) || loss<best.loss
            best=(;angle,perm,loss)
        end
    end
    isnothing(best) && throw(ArgumentError("All projected bearers have zero length"))
    best
end

"""Block repeated observations together. Records have a group and a role."""
function check_split(rows)
    groups=Dict()
    for r in rows
        r.role in ("fit","check","context") || throw(ArgumentError("Invalid role"))
        r.role=="context" && continue
        isempty(r.group) && throw(ArgumentError("Missing group"))
        get!(groups,r.group,r.role)==r.role || throw(ArgumentError("Group leakage: $(r.group)"))
    end
    "fit" in values(groups) || throw(ArgumentError("Missing fit group"))
    return count(==("check"), values(groups))
end
end
