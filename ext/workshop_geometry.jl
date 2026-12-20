# Coordinates in a LineTree shape are (longitudinal, normal, secondary).
# Store only the organ measurements here. The selected stage is tessellated
# on demand and a single indexed mesh carries its per-vertex organ ownership.
import PlantGeom
const _ShapeGB = Makie.GeometryBasics

struct OrganPlacement
    bottom::Float32
    top::Float32
    secondary::Makie.Vec3f
    normal::Makie.Vec3f
    symbol_id::Int
end

function _organ_placement(parameters, node, row, symbol_age)
    tr = node[:geometry].transformation
    # PlantGeom's local axes are main, secondary, normal. The pose includes
    # the realized bending/phyllotaxy even where no frame attributes exist.
    origin = PlantGeom.apply_transformation_to_point(tr, (0.0, 0.0, 0.0))
    direction = ntuple(2) do j
        basis = j == 1 ? (0.0, 1.0, 0.0) : (0.0, 0.0, 1.0)
        endpoint = PlantGeom.apply_transformation_to_point(tr, basis)
        axis = Makie.Vec3f(endpoint .- origin)
        m = sqrt(sum(abs2, axis))
        iszero(m) ? zero(axis) : axis / m
    end
    id = trunc(Int, AMAPSim.valueat(parameters.axis.topology.symbol_number, symbol_age - 1))
    return OrganPlacement(row.base_width, row.top_width, direction..., id)
end

# Build the generic templates once. The organ's two transverse measurements
# supply the taper during placement, just as for historical drawing symbols.
const _WORKSHOP_STEM = PlantGeom.extrude_tube_mesh([(0., 0., 0.), (1., 0., 0.)];
    n_sides=10, torsion=false, cap_ends=true)
const _WORKSHOP_GENERIC = (
    # Generic PlantGeom blades use Y for the secondary axis. Convert once
    # to the drawing table convention before applying the common placement.
    leaf=AMAPSim._linetree_reference(
        PlantGeom.reference_mesh(:broadleaf; length=1.0, width=1.0)).mesh,
    flower=PlantGeom.reference_mesh(:blossom).mesh,
    fruit=PlantGeom.reference_mesh(:berry).mesh,
)

const _WORKSHOP_COLORS = (leaf="#228b22", flower="#f5c6cb", fruit="#ae2735",
    bud="#82953a", internode="#a0522d")
const _WORKSHOP_MATERIALS = map(Makie.to_color, _WORKSHOP_COLORS)

function _place_shape!(points, faces, owners, prototype, origin, tip, data, organ)
    offset = length(points)
    along = tip - origin
    for (x,y,z) in _ShapeGB.coordinates(prototype)
        diameter = data.bottom + x * (data.top - data.bottom)
        push!(points, origin + x * along + diameter * (y * data.normal + z * data.secondary))
        push!(owners, organ)
    end
    # Swapping the two transverse axes reverses handedness. Restore the
    # authored face orientation when placing the LineTree mesh in world space.
    for face in _ShapeGB.faces(prototype)
        a = offset + Base.to_index(face[1])
        for j in 2:length(face)-1
            push!(faces, (a, offset + Base.to_index(face[j+1]), offset + Base.to_index(face[j])))
        end
    end
end

_appearances(library) = get(library, :appearances, nothing)

function _edited_organ_shape(shape, appearance)
    appearance.length_scale == 1 && appearance.width_scale == 1 && iszero(appearance.bend) && return shape
    points = [Makie.Point3f(x * appearance.length_scale, y * appearance.width_scale,
        z + appearance.bend * x^2) for (x,y,z) in _ShapeGB.coordinates(shape)]
    return _ShapeGB.Mesh(points, _ShapeGB.faces(shape))
end

function _workshop_kind(library, roles, frame, i)
    id = frame.placements[i].symbol_id
    role = get(roles, frame.production[i], frame.sources[i].symbol)
    kind = get(AMAPSim._PRODUCT_KINDS, AMAPSim._drawing_role(role), :wood)
    # As in reconstruction, an explicit botanical role can override the
    # default drawing. A library supplied with the project stays authoritative.
    !library.complete && kind !== :wood && return kind
    return get(library.kinds, id, kind === :wood ? :internode : kind)
end

function _organ_shape(library, roles, frame, i, edited=nothing)
    id = frame.placements[i].symbol_id
    kind = _workshop_kind(library, roles, frame, i)
    shape = if library.complete || get(library.kinds, id, nothing) === kind
        get(library.meshes, id, nothing)
    elseif kind === :internode && id in library.stem_ids
        _WORKSHOP_STEM
    else
        get(_WORKSHOP_GENERIC, kind, nothing)
    end
    if !isnothing(shape) && !isnothing(edited) && !isnothing(_appearances(library)) &&
            haskey(library.appearances, id)
        shape = get!(edited, (id, shape)) do
            _edited_organ_shape(shape, library.appearances[id])
        end
    end
    return shape, kind
end

# Fit every requested stage once. The envelope of a tapered local bounding box
# reaches its extrema at its eight corners (the map is affine in each coordinate).
# This includes broad blades and fruit symbols extending beyond the tip.
function _organ_view_bounds(batches)
    lower, upper = Makie.Vec3f(Inf), Makie.Vec3f(-Inf)
    bounds = IdDict{_ShapeGB.Mesh,NTuple{3,Tuple{Float32,Float32}}}()
    for (frames, draft) in batches
        lib = _workshop_shape_library(draft)
        edited = Dict{Tuple{Int,_ShapeGB.Mesh},_ShapeGB.Mesh}()
        for frame in frames, (i,p) in pairs(frame.placements)
            a, b = frame.points[2i-1], frame.points[2i]
            lower, upper = min.(lower, a, b), max.(upper, a, b)
            shape, _ = _organ_shape(lib, draft.product_symbols, frame, i, edited)
            isnothing(shape) && continue
            box = get!(bounds, shape) do
                ntuple(k -> extrema(v -> Float32(v[k]), _ShapeGB.coordinates(shape)), 3)
            end
            for x in box[1], y in box[2], z in box[3]
                width = p.bottom + x * (p.top - p.bottom)
                point = a + x * (b-a) + width * (y * p.normal + z * p.secondary)
                lower, upper = min.(lower, point), max.(upper, point)
            end
        end
    end
    return lower, upper
end

function _organ_surfaces(frame, library, roles; show_leaves=true, preview=nothing)
    points, faces = Makie.Point3f[], _ShapeGB.GLTriangleFace[]
    owners = Int[]
    lines = falses(length(frame.production))
    leaves = falses(length(frame.production))
    missing_ids = Set{Int}()
    schematic = 0
    edited = Dict{Tuple{Int,_ShapeGB.Mesh},_ShapeGB.Mesh}()
    base_colors = fill(_WORKSHOP_MATERIALS.internode, length(frame.production))
    for (i, p) in pairs(frame.placements)
        shape, kind = _organ_shape(library, roles, frame, i, edited)
        leaves[i] = kind === :leaf
        appearance = isnothing(_appearances(library)) ? DEFAULT_ORGAN_APPEARANCE :
            get(library.appearances, p.symbol_id, DEFAULT_ORGAN_APPEARANCE)
        if !isnothing(preview) && preview.index == i
            appearance = preview.appearance
            prototype, _ = _organ_shape(library, roles, frame, i)
            isnothing(prototype) || (shape = _edited_organ_shape(prototype, appearance))
        end
        base_colors[i] = isempty(appearance.color) ? _WORKSHOP_MATERIALS[kind] :
            Makie.to_color(appearance.color)
        !show_leaves && leaves[i] && continue
        if isnothing(shape)
            push!(missing_ids, p.symbol_id)
            lines[i] = true
            continue
        end
        if iszero(max(p.bottom, p.top)) || iszero(p.secondary) || iszero(p.normal)
            lines[i] = true
            continue
        end
        schematic += !library.complete && kind !== :internode && get(library.kinds, p.symbol_id, nothing) !== kind
        _place_shape!(points, faces, owners, shape, frame.points[2i-1], frame.points[2i], p, i)
    end
    return (; mesh=_ShapeGB.Mesh(points, faces), owners, lines, leaves, missing_ids, schematic, base_colors)
end

function _surface_colors(surface, groups, picked)
    colors = copy(surface.base_colors)
    colors[groups[2]] .= Makie.to_color(:darkorange2)
    colors[groups[3]] .= Makie.to_color(:purple3)
    isnothing(picked) || (colors[picked] = Makie.to_color(:dodgerblue))
    return colors[surface.owners]
end

function _surface_view(axis)
    empty_mesh = _ShapeGB.Mesh(Makie.Point3f[], _ShapeGB.GLTriangleFace[])
    plot = Makie.mesh!(axis, empty_mesh; color=Makie.RGBAf[], visible=false)
    cached = Ref{Union{Nothing,StageSkeleton}}(nothing)
    cached_draft = Ref{Union{Nothing,AxisDraft}}(nothing)
    cached_preview = Ref{Any}(nothing)
    cached_leaves = Ref(true)
    empty_surface = (; mesh=empty_mesh, owners=Int[], lines=BitVector(), leaves=BitVector(),
        missing_ids=Set{Int}(), schematic=0, base_colors=Makie.RGBAf[])
    surface = Ref(empty_surface)
    library_label = Ref("")
    notice = Observable("")
    function render!(frame, draft, groups, picked, enabled, show_leaves, preview=nothing)
        plot.visible[] = enabled
        if !enabled
            notice[] = ""
            return groups
        end
        color_groups = isnothing(preview) ? groups : map(g -> filter(!=(preview.index), g), groups)
        isnothing(preview) || (picked = nothing)
        if frame !== cached[] || draft !== cached_draft[] || show_leaves != cached_leaves[] || preview != cached_preview[]
            lib = _workshop_shape_library(draft)
            surface[] = _organ_surfaces(frame, lib, draft.product_symbols; show_leaves, preview)
            cached_preview[] = preview
            cached[] = frame
            cached_draft[] = draft
            cached_leaves[] = show_leaves
            library_label[] = lib.label
            Makie.update!(plot; arg1=surface[].mesh, color=_surface_colors(surface[], color_groups, picked))
        else
            plot.color[] = _surface_colors(surface[], color_groups, picked)
        end
        missing = sort!(collect(surface[].missing_ids))
        parts = [library_label[]]
        isempty(missing) || push!(parts, "Unbound symbol IDs shown as lines: " * join(missing, ", "))
        surface[].schematic == 0 || push!(parts, "Generic PlantGeom organs: $(surface[].schematic)")
        if !show_leaves
            n = count(surface[].leaves)
            push!(parts, n == 1 ? "1 leaf segment hidden in the view. Counts include it." :
                "$n leaf segments hidden in the view. Counts include them.")
        end
        notice[] = join(parts, " · ")
        return map(g -> filter(i -> surface[].lines[i], g), groups)
    end
    function recolor!(groups, picked)
        plot.visible[] && (plot.color[] = _surface_colors(surface[], groups, picked))
    end
    function pick_vertex(idx)
        return checkbounds(Bool, surface[].owners, idx) ? surface[].owners[idx] : nothing
    end
    function reset!()
        cached[] = nothing
        cached_draft[] = nothing
        surface[] = empty_surface
        notice[] = ""
        Makie.update!(plot; arg1=empty_mesh, color=Makie.RGBAf[], visible=false)
    end
    leaf(i) = surface[].leaves[i]
    return (; plot, render!, recolor!, pick_vertex, reset!, notice, leaf)
end
