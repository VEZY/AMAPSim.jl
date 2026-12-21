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
_drawing_symbols(profile::_DrawingTable) = profile.symbols
function _drawing_profile(parameters)
    source = parameters.source
    isnothing(source.drawings) || return source.drawings
    return get(_DRAWING_PROFILES, source.sha256, nothing)
end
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
    profile isa _DrawingTable && return get(profile.symbols, id, nothing)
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

# The DTA label is unreliable (even flowers are called "entre-noeud").
# Use the catalogue's shape class for replacement by role. Keep the exact
# alias, since aliases may differ in geometry. Never infer an MTG symbol here.
const _DRAWING_NAMES = let names = Dict{Symbol,_DrawingSpec}()
    for row in PlantGeom.mesh_catalogue()
        row.source === :amapsim || continue
        kind = if row.organ in (:leaf, :leaflet, :needle)
            :leaf
        elseif row.organ in (:flower, :inflorescence)
            :flower
        elseif row.organ in (:fruit, :bud)
            row.organ
        else
            :internode
        end
        for name in (row.name, row.aliases...)
            names[Symbol(name)] = (; kind, name)
        end
    end
    names
end

function _read_drawing_table(path, symbol_numbers)
    isfile(path) || throw(ArgumentError("drawing table does not exist: $path"))
    bytes = read(path)
    lines = split(_decode_legacy_text(bytes), '\n')
    header = match(r"^\s*(\d+)\s+symbole(?:\(s\)|s)?\s*$"i, first(lines))
    isnothing(header) && throw(ArgumentError("$path:1: expected a DTA symbol count"))
    count = tryparse(Int, header[1])
    (isnothing(count) || count >= length(lines)) &&
        throw(ArgumentError("$path:1: incomplete DTA symbol table"))
    symbols = Dict{Int,_DrawingSpec}()
    procedural = Int[]
    unresolved = Dict{Int,String}()
    declared = Set{Int}()
    for i in 2:count+1
        fields = split(lines[i])
        length(fields) >= 3 || throw(ArgumentError("$path:$i: incomplete DTA symbol"))
        id = tryparse(Int, fields[2])
        (isnothing(id) || id < 1) && throw(ArgumentError("$path:$i: invalid DTA symbol ID"))
        id in declared && throw(ArgumentError("$path:$i: duplicate DTA symbol $id"))
        push!(declared, id)
        # A historical path can come from another machine. Only match the
        # basename against PlantGeom, never open a file named in the table.
        name = replace(basename(replace(fields[3], '\\' => '/')), r"\.smb$"i => "")
        if occursin(r"^[nf]?entn\d+$"i, name)
            push!(procedural, id)
        elseif occursin(r"^[A-Za-z0-9._-]{1,255}$", name) && haskey(_DRAWING_NAMES, Symbol(name))
            symbols[id] = _DRAWING_NAMES[Symbol(name)]
        else
            unresolved[id] = name
        end
    end
    undeclared = sort!(setdiff(trunc.(Int, symbol_numbers), declared))
    if !isempty(unresolved) || !isempty(undeclared)
        @warn "Missing DTA drawings, using default organ geometry" path unresolved undeclared
    end
    return _DrawingTable(path, bytes2hex(SHA.sha256(bytes)), symbols, procedural,
                         unresolved, undeclared)
end

function _companion_drawing_table(path, symbol_numbers)
    stem, ext = splitext(path)
    lowercase(ext) == ".fpa" || return nothing
    lower, upper = stem * ".dta", stem * ".DTA"
    if isfile(lower) && isfile(upper) && !samefile(lower, upper)
        @warn "Ambiguous DTA files, select one with the drawings keyword" lower upper
        return nothing
    end
    file = isfile(lower) ? lower : upper
    isfile(file) || return nothing
    try
        return _read_drawing_table(file, symbol_numbers)
    catch error
        error isa Union{ArgumentError,SystemError,Base.IOError} || rethrow()
        @warn "Ignoring unreadable DTA companion" file reason=sprint(showerror, error)
        return nothing
    end
end

function _with_drawings(parameters, drawings)
    isnothing(drawings) && return parameters
    source = parameters.source
    numbers = parameters.axis.topology.symbol_number.values
    table = if drawings === :auto
        _companion_drawing_table(source.path, numbers)
    elseif drawings isa AbstractString
        _read_drawing_table(abspath(drawings), numbers)
    else
        throw(ArgumentError("drawings must be a DTA path, :auto or nothing"))
    end
    isnothing(table) && return parameters
    metadata = ParameterSource(source.path, source.sha256, source.format, source.version,
                               source.plant_name, table)
    return AMAPSimParameters(metadata, parameters.initialization, parameters.axis,
                             parameters.lateral_productions, parameters.legacy)
end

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
