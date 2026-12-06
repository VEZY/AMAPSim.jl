import PlantGeom
include("shared/fpa_drawing_library.jl")

const OrganAppearance = @NamedTuple{length_scale::Float64, width_scale::Float64, bend::Float64, color::String}
const DEFAULT_ORGAN_APPEARANCE = OrganAppearance((1.0, 1.0, 0.0, ""))

function _organ_appearance(length_scale, width_scale, bend, color)
    all(x -> x isa Real && !(x isa Bool) && isfinite(x) && 0.1 <= x <= 3,
        (length_scale, width_scale)) || throw(ArgumentError("Shape scales must be between 0.1 and 3."))
    bend isa Real && !(bend isa Bool) && isfinite(bend) && -1 <= bend <= 1 ||
        throw(ArgumentError("Blade bend must be between −1 and 1."))
    color isa AbstractString && (isempty(color) || occursin(r"^#[0-9a-fA-F]{6}$", color)) ||
        throw(ArgumentError("Choose a valid material color."))
    return OrganAppearance((Float64(length_scale), Float64(width_scale), Float64(bend), String(color)))
end

# Keep the drawing library with the draft as FPA bytes, names and template change.
# Only a local path explicitly opened by Julia may discover a sidecar on disk.
struct WorkshopDrawing
    profile::Union{Nothing,Symbol}
    header::Union{Nothing,String}
    name::String
    meshes::Dict{Int,PlantGeom.GeometryBasics.Mesh}
    symbol_names::Dict{Int,String}
    leaf_ids::Set{Int}
    appearances::Dict{Int,OrganAppearance}
end

function WorkshopDrawing(profile; header=nothing, name="")
    meshes = Dict{Int,PlantGeom.GeometryBasics.Mesh}()
    names = Dict{Int,String}()
    leaves = Set{Int}()
    if !isnothing(header)
        for (id, ref) in read_fpa_shapes(header)
            meshes[id] = ref.mesh
            names[id] = ref.name
            if lowercase(strip(ref.name)) in ("leaf", "leaves", "blade", "feuille", "feuilles")
                push!(leaves, id)
            end
        end
        # Rauh labels every shape as an internode, but shape 6 references its
        # feulit2 blade mesh. Bind this correction only to that reviewed catalog.
        if bytes2hex(AMAPSim.sha256(header)) == "21681dc5f83e91615092089498dc74d2dd276fbd628e36e8f17b3ed50a4c3aa1"
            push!(leaves, 6)
        end
    else
        for (id, width) in demo_leaf_widths(profile)
            meshes[id] = PlantGeom.lamina_refmesh("schematic blade"; length=1.0,
                max_width=width, n_long=8, n_half=2).mesh
            push!(leaves, id)
            names[id] = "Schematic leaf blade"
        end
    end
    return WorkshopDrawing(profile, header, name, meshes, names, leaves, Dict{Int,OrganAppearance}())
end

function _workshop_shape_library(draft)
    drawing = draft.drawing
    complete = !isnothing(drawing.header)
    label = complete ? drawing.name : isempty(drawing.meshes) ?
        "Generic organ geometry" : "Schematic leaf blades from the FPA drawing profile"
    # Rauh reuses the same stem mesh for its first four graphical symbols.
    stem_ids = !complete && drawing.profile === :rauh ? (1, 2, 3, 4) : (1,)
    return (; drawing.meshes, drawing.leaf_ids, drawing.appearances, stem_ids, label, complete)
end

_with_drawing(d, drawing) = AxisDraft(d.bytes, d.filename, d.parameters, d.labels,
    d.product_symbols, drawing, d.reference_columns, d.metamorphosis_mode, d.semi_markov_backup, d.disabled_branch_sections, d.disabled_zones, d.disabled_mechanisms, d.branch_states, d.simple_productions)

function _axis_open_local(path)
    d = _axis_open(read(path), basename(path))
    # A browser upload or a filename inside a saved project never reaches this lookup.
    lowercase(splitext(path)[2]) == ".fpa" || return d
    companion = splitext(path)[1] * ".headeropf"
    isfile(companion) || return d
    drawing = WorkshopDrawing(d.drawing.profile; header=read(companion, String), name=basename(companion))
    return _with_drawing(d, drawing)
end


function _set_organ_appearance(draft, id, appearance)
    1 <= id <= 10000 || throw(ArgumentError("Choose a valid drawing symbol ID."))
    drawing = draft.drawing
    overrides = copy(drawing.appearances)
    if appearance == DEFAULT_ORGAN_APPEARANCE
        delete!(overrides, id)
    else
        overrides[id] = appearance
    end
    return _with_drawing(draft, WorkshopDrawing(drawing.profile, drawing.header, drawing.name,
        drawing.meshes, drawing.symbol_names, drawing.leaf_ids, overrides))
end
