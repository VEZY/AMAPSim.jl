module PathShape
using LinearAlgebra
export path_shape

"""
    path_shape(points; span, up=(0,0,1))

Measure a base-to-tip polyline in 3D, on observed support only. Use consistent
length units for XYZ and span. End inclinations use chords of equal curvilinear
span (interpolated endpoints). Positive elevation is above the horizontal.
A positive drop is a tip turning down relative to the proximal chord.
The remainder in vertical rise includes all departures from a straight
extrapolation of that chord. It is not a measurement of resting curvature.
The orientation and length of a fragment are not whole-organ traits.
"""
function path_shape(points; span::Real,up=(0,0,1))
    v(x)=Float64.(collect(x))
    p=v.(collect(points))
    u=v(up)
    length(u)==3 && all(isfinite,u) && norm(u)>0 || throw(ArgumentError("invalid vertical"))
    u=normalize(u)
    length(p)>=3 && all(x->length(x)==3 && all(isfinite,x),p) ||
        throw(ArgumentError("expected at least three finite 3D points"))
    ds=norm.(diff(p))
    minimum(ds)>0 || throw(ArgumentError("duplicate consecutive points"))
    s=cumsum([0.;ds])
    L=last(s)
    isfinite(span) && 0<span<=L/2 || throw(ArgumentError("overlapping or invalid end spans"))
    function at(t)
        i=clamp(searchsortedlast(s,t),1,length(ds))
        p[i]+(p[i+1]-p[i])*((t-s[i])/ds[i])
    end
    a=at(span)-first(p)
    b=last(p)-at(L-span)
    d=last(p)-first(p)
    min(norm(a),norm(b),norm(d))>0 || throw(ArgumentError("undefined chord direction"))
    elev(x)=atand(dot(x,u),norm(cross(x,u)))
    initial=elev(a)
    terminal=elev(b)
    dz=dot(d,u)
    linear=L*sind(initial)
    (;arc=L,chord=norm(d),rise=dz,inclination=elev(d),initial,terminal,
      drop=initial-terminal,turn=atand(norm(cross(a,b)),dot(a,b)),
      straight_rise=linear,remainder=dz-linear)
end
end
