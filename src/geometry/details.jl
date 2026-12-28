# Small, shared mesh builders for profile views. Coordinates are expressed in
# the parent scene's unit. These never create botanical events.
module DetailGeometry
import MultiScaleTreeGraph as MTG
import PlantGeom, PlantSimEngine
using LinearAlgebra: cross, norm, dot
const GB = PlantGeom.GeometryBasics
const V = GB.Vec{3,Float64}
const Point = GB.Point{3,Float64}
const Face = GB.TriangleFace{Int}
const UP = V(0,0,1)
const EAST = V(1,0,0)
unit(v) = V(v) / norm(v)
radial(a) = V(cos(a),sin(a),0)
dir(a,b) = cos(b)*radial(a) + sin(b)*UP
smooth(t) = (u=clamp(t,0.,1.); u^2*(3-2u))
time(p) = PlantSimEngine.model_status(p.result.model,p.result.topology.plant).development_time

struct Mesh
    points::Vector{Point}
    faces::Vector{Face}
end
Mesh() = Mesh(Point[],Face[])

# Join successive rings without duplicating their seam.
function _ring!(m,p,x,y,r,sides,first)
    at = length(m.points)
    for i in 0:sides-1
        push!(m.points,Point(p + r*(cospi(2i/sides)*x + sinpi(2i/sides)*y)))
        first && continue
        a, b = at+i+1, at+mod(i+1,sides)+1
        push!(m.faces,Face(a-sides,b-sides,a),Face(a,b-sides,b))
    end
end

function tube!(m,centers,radii; sides=7)
    length(centers)==length(radii) || throw(DimensionMismatch("Missing tube radii"))
    sides>=3 || throw(ArgumentError("A tube requires at least three sides"))
    length(centers)<2 && return m
    x = V(0,0,0)
    first = true
    for i in eachindex(centers)
        p = V(centers[i])
        delta = V(centers[min(i+1,end)]) - V(centers[max(1,i-1)])
        norm(delta)>1e-12 || continue
        d = unit(delta)
        x -= dot(x,d)*d
        norm(x)<1e-8 && (x=cross(d,abs(d[3])<0.92 ? UP : EAST))
        x = unit(x)
        _ring!(m,p,x,cross(d,x),radii[i],sides,first)
        first = false
    end
    return m
end
rod!(m,a,b,r1,r2; sides=7) = tube!(m,(a,b),(r1,r2); sides)

function ellipsoid!(m,center,axis,len,radius; sides=10,rings=8)
    d = unit(axis)
    x = unit(cross(d,abs(d[3])<0.92 ? UP : EAST))
    y = cross(d,x)
    start = length(m.points)
    for i in 1:rings-1
        _ring!(m,center-d*(len/2*cospi(i/rings)),x,y,radius*sinpi(i/rings),sides,i==1)
    end
    last = length(m.points)
    push!(m.points,Point(center-d*len/2),Point(center+d*len/2))
    for k in 0:sides-1
        a,b = k+1,mod(k+1,sides)+1
        push!(m.faces,Face(last+1,start+b,start+a),Face(last+2,last-sides+a,last-sides+b))
    end
    return m
end

function _outline(form,t)
    if form===:grass
        return (0.44+0.56sinpi(min(1.,t*1.6)*0.86))*(1-t^5)^0.85
    elseif form===:elliptic
        return sinpi(t)^1.11*(1.09-0.25t)
    elseif form===:point
        return sinpi(t)^0.54*(1.30-0.79t)
    elseif form===:oval
        return sinpi(t)^0.75*(1.09-0.25t)
    end
    throw(ArgumentError("Unsupported lamina outline $form"))
end

# Rebuild a dorsiventral insertion frame from world up. Integrate the midrib
# by arc length. Lateral sweep, declination and roll are independent angles.
function blade!(m,base,azimuth,elevation,len,width; form=:oval,drop=1.,roll=0.,
                sweep=0.,phase=0.,camber=-0.15,wave=0.05,steps=24,across=4)
    rib = sizehint!(V[],steps+1)
    p = V(base)
    chord = 2across+1
    normwidth = maximum(_outline(form,j/steps) for j in 0:steps)
    for j in 0:steps
        t = j/steps
        a = azimuth + sweep*sinpi(t/2)
        b = elevation - drop*t^1.19
        if j>0
            u = (j-0.5)/steps
            p += (len/steps)*dir(azimuth+sweep*sinpi(u/2),elevation-drop*u^1.19)
        end
        push!(rib,p)
        angle = roll*t + wave*sin(6t+phase)
        side,upper = radial(a+pi/2),dir(a,b+pi/2)
        x = cos(angle)*side+sin(angle)*upper
        y = cos(angle)*upper-sin(angle)*side
        half = width*0.5*max(0.005,_outline(form,t)/normwidth)
        for k in -across:across
            f = k/across
            bend = camber*(form===:grass ? 1-t : 1.)
            z = bend*abs(f)^1.5 + wave*sin(24t+phase+f)*abs(f)^3
            push!(m.points,Point(p+half*(f*x+z*y)))
            (j==0 || k == -across) && continue
            i = length(m.points)
            push!(m.faces,Face(i-chord-1,i-1,i-chord),Face(i-chord,i-1,i))
        end
    end
    return rib
end

# Diffuse display colors for Makie. Renderers can use :Material independently.
const palette = Dict(
    :stem=>(0.38,0.25,0.14), :twig=>(0.36,0.47,0.17), :petiole=>(0.46,0.56,0.18),
    :blade=>(0.20,0.42,0.12), :old=>(0.17,0.32,0.10), :young=>(0.53,0.68,0.20),
    :dry=>(0.74,0.58,0.31), :midrib=>(0.55,0.65,0.23), :node=>(0.38,0.47,0.16),
    :ear=>(0.64,0.70,0.21), :husk=>(0.51,0.65,0.16), :silk=>(0.93,0.79,0.44),
    :panicle=>(0.70,0.62,0.27), :spikelet=>(0.78,0.60,0.23), :anther=>(0.80,0.40,0.09),
    :finger=>(0.57,0.70,0.12), :bract=>(0.57,0.09,0.24), :tip=>(0.24,0.14,0.08),
    :shoot=>(0.72,0.33,0.17), :fiber=>(0.44,0.29,0.16), :fruit=>(0.61,0.20,0.06))
function attach!(node,m,material::Symbol; source=MTG.node_id(node))
    isempty(m.faces) && return nothing
    col = get(palette,material,palette[:blade])
    ref = PlantGeom.RefMesh(string(material,"_",MTG.node_id(node)), GB.Mesh(m.points,m.faces),
                           PlantGeom.RGB(col...))
    node[:geometry] = PlantGeom.Geometry(ref_mesh=ref)
    node[:SourceID] = source
    node[:Material] = material
    return node
end
function part!(node,symbol::Symbol,m,material::Symbol; source=MTG.node_id(node))
    isempty(m.faces) && return nothing
    part = MTG.Node(node,MTG.NodeMTG(:/,symbol,1,MTG.scale(node)+1),
                    Dict{Symbol,Any}(:VisualPart=>true))
    return attach!(part,m,material;source)
end
end

const DG = DetailGeometry
