# Reviewed FPA contents, independent of file names and paths. Symbol numbers
# are local to a drawing table. Never infer them from Nature or age alone.
const _DRAWING_PROFILES = Dict(
    "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56" => :rauh,
    "c372abd7775c0cf6471e4c83b4b3a174faee3d6ccd896d471109107f1c67f754" => :rauh,
    "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a" => :merisier,
    "052ed21866f4ee31e3126cf26c2db99d8d0d87fd75e9a190d14c9f05bf3591ce" => :merisier,
    # ParameterFiles.Plant/CheryTree.dta repeats the merisier drawing table.
    "a44c497b2b84ced42db67d0b5472cee98c72359b930d8302b516cf78831eba96" => :merisier,
    "a059ff09f41e0af3ca00d3ea6b6382c20a235ae32eff9dde0334cb6a0a2f62bd" => :coco,
    "c6d259f2cbf9713ee25c7a73bd97f21eb999813d4e2573e48601e6783ecffe56" => :fagus,
    # pinmar.dta and pinoir.dta both declare aigu101 as symbol 11.
    "d84fdbc0939b651bd7509c31f6d52321907e7c63fe31123b49226dab9de17d9c" => :pine,
    "094f6dfba69893bfdb9eee604e9316a528c34e8a66d54bc7c82bbee063adc708" => :pine,
)

# ParameterFiles.archi/mod_Rauh.dta and ParameterFiles.Plant/merisier.dta.
# Stems use PlantGeom's procedural internode. The drawing is independent of
# the developmental product and of the scales selected by physiology models.
const _RAUH_DRAWINGS = (
    5 => (kind=:flower, name="fleu101"),
    6 => (kind=:leaf, name="feulit2"),
)
const _MERISIER_DRAWINGS = (
    2 => (kind=:leaf, name="feumeri"),
    3 => (kind=:leaf, name="feumeri1"),
    4 => (kind=:leaf, name="feumeri2"),
    5 => (kind=:flower, name="fleumeri"),
    6 => (kind=:flower, name="fleumeri1"),
    7 => (kind=:flower, name="fleumeri2"),
    8 => (kind=:flower, name="fleumeri3"),
    9 => (kind=:fruit, name="frumeri"),
    10 => (kind=:fruit, name="frumeri1"),
    11 => (kind=:bud, name="apexpisum"),
)
# Coco.dta describes the left and right leaflet sections separately.
const _COCO_DRAWINGS = (
    2 => (kind=:internode, name="rachcoco"),
    3 => (kind=:leaf, name="debfcocog"),
    4 => (kind=:leaf, name="milfcocog"),
    5 => (kind=:leaf, name="finfcocog"),
    6 => (kind=:leaf, name="debfcocod"),
    7 => (kind=:leaf, name="milfcocod"),
    8 => (kind=:leaf, name="finfcocod"),
    9 => (kind=:fruit, name="coconut"),
    10 => (kind=:fruit, name="coconut"),
    11 => (kind=:leaf, name="mifg003"),
)
const _DRAWINGS = (
    rauh=_RAUH_DRAWINGS, merisier=_MERISIER_DRAWINGS, coco=_COCO_DRAWINGS,
    fagus=(2 => (kind=:leaf, name="feuipopulus"),),
    pine=(11 => (kind=:leaf, name="aigu101"),),
)
_drawing_symbols(profile) = isnothing(profile) ? () : get(_DRAWINGS, profile, ())
_drawing_profile(parameters) = get(_DRAWING_PROFILES, parameters.source.sha256, nothing)
_drawing_references(profile) = Dict{Int,PlantGeom.RefMesh}(
    id => PlantGeom.reference_mesh(spec.name) for (id, spec) in _drawing_symbols(profile)
)

function _drawing_width(profile)
    ref = PlantGeom.reference_mesh(first(s.name for (_,s) in _drawing_symbols(profile) if s.kind === :leaf))
    lo, hi = extrema(p -> Float64(p[2]), PlantGeom.GeometryBasics.coordinates(ref.mesh))
    return hi - lo
end

function _drawing_at_age(parameters, age, profile=_drawing_profile(parameters))
    isnothing(profile) && return nothing
    id = trunc(Int, valueat(parameters.axis.topology.symbol_number, age))
    for (number, drawing) in _drawing_symbols(profile)
        id == number && return drawing
    end
    return nothing
end

# AMAP LineTree stores the normal before the secondary axis. PlantGeom uses
# the opposite order. Reflect the winding as well, once per reference shape.
function _linetree_reference(ref)
    gb = PlantGeom.GeometryBasics
    points = [gb.Point3d(x, z, y) for (x,y,z) in gb.coordinates(ref.mesh)]
    faces = [gb.GLTriangleFace(f[1], f[3], f[2]) for f in gb.faces(ref.mesh)]
    return PlantGeom.RefMesh(ref.name, gb.Mesh(points, faces), ref.material)
end

# Historical drawings encode both transverse coordinates in multiples of the
# full local diameter. The tips of some flowers extend past X=1 by design.
function _drawing_taper(params, node)
    ratio = Float64(node[:BaseDiameterRatio])
    return function (point)
        x, y, z = point
        scale = ratio + x * (1 - ratio)
        return (x, scale*y, scale*z)
    end
end

function _drawing_prototype(name)
    ref = _linetree_reference(PlantGeom.reference_mesh(name))
    return PlantGeom.PointMapPrototype(ref; normalize=false, warn=false,
        intrinsic_shape=_drawing_taper)
end

const _DRAWING_NAMES = Dict(Symbol(s.name) => s for table in _DRAWINGS for (_,s) in table)
const _PRODUCT_KINDS = (
    Internode=:wood, Leaf=:leaf, Flower=:flower, Inflorescence=:inflorescence, Fruit=:fruit,
)
const _DRAWABLE_PRODUCTS = keys(_PRODUCT_KINDS)
const _SHAPE_KEYS = (internode=:Internode, leaf=:Leaf, flower=:Flower, fruit=:Fruit, bud=:Bud)
const _DEFAULT_SHAPES = (Leaf=:broadleaf, Flower=:blossom, Fruit=:berry)

# An inflorescence can use a single floral drawing (e.g. fleu101). Its
# botanical identity and its own prototype override remain distinct.
_drawing_role(product::Symbol) = product === :Inflorescence ? :Flower : product

function _product_drawing(parameters, unit)
    symbol(unit) === :GrowthUnit || return nothing
    if isnothing(parameters)
        # Reconstruct a topology without the parameter set, e.g. plantviz(topology).
        name = get(MultiScaleTreeGraph.node_attributes(unit), :DrawingName, nothing)
        return name isa Union{Symbol,AbstractString} ? get(_DRAWING_NAMES, Symbol(name), nothing) : nothing
    end
    profile = _drawing_profile(parameters)
    isnothing(profile) && return nothing
    age = unit[:PhysiologicalAge]
    age isa Real || return nothing
    return _drawing_at_age(parameters, age - 1, profile)
end
