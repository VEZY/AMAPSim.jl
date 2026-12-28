# PlantGeom adapters for assembled profile views. Coordinates are expressed in
# the parent scene's unit. These never create botanical events.
module DetailGeometry
import MultiScaleTreeGraph as MTG
import PlantGeom, PlantSimEngine
using LinearAlgebra: norm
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

# Keep ordinary AMAPSim applications usable with earlier PlantGeom releases.
# Only profiles requesting these assembled surfaces need the new builder.
if isdefined(PlantGeom, :OrganMeshBuilder)
    const Mesh = PlantGeom.OrganMeshBuilder
    const tube! = PlantGeom.add_tube!
    const rod! = PlantGeom.add_tube!
    const ellipsoid! = PlantGeom.add_ellipsoid!
    const blade! = PlantGeom.add_lamina!
else
    Mesh() = throw(ArgumentError(
        "This profile requires PlantGeom.OrganMeshBuilder. Activate the profile's " *
        "Julia project with its matching PlantGeom checkout and restart Julia."))
end

# Diffuse display colors for Makie. Renderers can use :Material independently.
const palette = Dict(
    :petal=>(1.,0.965,0.84), :redfruit=>(0.78,0.045,0.025), :goldfruit=>(0.91,0.48,0.055),
    :unripe=>(0.38,0.56,0.11),
    :ray=>(1.,0.74,0.06), :floret=>(0.33,0.14,0.03), :pollen=>(0.89,0.44,0.06),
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
