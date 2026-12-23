"""
    read_legacy_plant(path; format=nothing) -> Node

Read an aerial AMAPsim C++ FORM-A MTG or embedded OPF 2.0 for inspection.
Infer `:mtg` or `:opf` from the extension, or set `format` explicitly. The
returned MultiScaleTreeGraph root retains the historical hierarchy, feature
names and centimetre units. OPF includes PlantGeom geometry. MTG retains the
exported endpoints and diameters without inventing meshes or omitted levels.

The root records `:LegacySource` (filename), `:LegacySHA256`, `:LegacyFormat`,
`:LegacyLengthUnit` and available header metadata. For older OPFs whose
topology lacks IDs and scales, `:LegacySyntheticTopology` flags generated
IDs and inferred scales. Geometry indices are separate from topology IDs.
Use [`read_plant`](@ref) for native files. An archived tree cannot resume
growth because the exports omit private bud state, pending events and RNG.
"""
function read_legacy_plant(path::AbstractString; format=nothing)
    kind = _plant_io_format(path, format)
    tree = kind === :mtg ? _read_legacy_mtg(path) : _read_legacy_opf(path)
    tree[:LegacySource] = basename(path)
    tree[:LegacySHA256] = bytes2hex(open(sha256, path))
    tree[:LegacyFormat] = kind
    tree[:LegacyLengthUnit] = :cm
    return tree
end

function _read_legacy_mtg(path)
    # read_mtg skips comments, including the three AMAPsim provenance fields.
    metadata = Dict{Symbol,Any}()
    tree = mktemp() do temporary, output
        open(path) do io
            form_a = false
            for line in eachline(io)
                startswith(line, "#file ") && (metadata[:LegacyParameterFile] = String(strip(line[7:end])))
                startswith(line, "#age ") && (metadata[:LegacyAge] = parse(Int, line[6:end]))
                startswith(line, "#seed ") && (metadata[:LegacySeed] = parse(Int, line[7:end]))
                # The C++ writer inserts a blank line after NAME/TYPE.
                # read_mtg would treat this as an empty FEATURES table and
                # silently discard every node attribute. Preserve the body.
                isempty(strip(line)) && continue
                println(output, line)
                occursin(r"^CODE\s*:\s*FORM-A\s*$", line) && (form_a = true)
                startswith(line, "ENTITY-CODE") || continue
                features = split(line)
                form_a && all(in(features), ("XX", "YY", "ZZ", "Dia", "STEP", "DEATH")) ||
                    throw(ArgumentError("expected an AMAPsim FORM-A MTG with XX, YY, ZZ, Dia, STEP and DEATH columns"))
                write(output, io)
                return
            end
            throw(ArgumentError("missing ENTITY-CODE in historical MTG: $path"))
        end
        close(output)
        MultiScaleTreeGraph.read_mtg(temporary)
    end
    symbol(tree) === :P && all(in(tree[:symbols]), ("P", "B", "E")) ||
        throw(ArgumentError("expected a historical MTG rooted at P with B and E classes"))
    for (name, value) in metadata
        tree[name] = value
    end
    return tree
end

# The early BDDref writer stored geometry IDs only. Use the subsequent
# OutputGlds scale convention, even where an intermediate scale was omitted.
function _legacy_opf_scale(tag, class)
    tag == "topology" && return 1
    tag == "branch" && return 2
    class == "GU" && return 3
    class == "Cycle" && return 4
    startswith(class, "symbol_") && return 7
    throw(ArgumentError("cannot infer historical OPF scale for class $(repr(class))"))
end

function _prepare_legacy_opf_node!(element, synthetic, ids)
    tag = element.name
    haskey(element, "class") || throw(ArgumentError("missing class on historical OPF $tag"))
    class = strip(element["class"])
    isempty(class) && throw(ArgumentError("empty historical OPF class"))
    element["class"] = class
    for key in ("id", "scale")
        haskey(element, key) == synthetic &&
            throw(ArgumentError("inconsistent topology IDs or scales in historical OPF"))
    end
    if synthetic
        element["id"] = string(length(ids) + 1)
        element["scale"] = string(_legacy_opf_scale(tag, class))
    end
    id = parse(Int, element["id"])
    id in ids && throw(ArgumentError("duplicate historical OPF topology ID $id"))
    push!(ids, id)
    has_geometry = false
    for child in EzXML.eachelement(element)
        if child.name in ("branch", "decomp", "follow")
            _prepare_legacy_opf_node!(child, synthetic, ids)
        elseif child.name == "index" && !haskey(element, "index")
            # Later exports record zero-based local ranks as child elements.
            element["index"] = strip(child.content)
        elseif child.name == "geometry"
            # PlantGeom retains the mesh and transform. Preserve the writer's
            # two independent lookup keys as scalar attributes on the owner.
            has_geometry && throw(ArgumentError("multiple geometries on historical OPF node $id"))
            has_geometry = true
            shape = findfirst("shapeIndex", child)
            isnothing(shape) && throw(ArgumentError("missing shapeIndex on OPF node $id"))
            EzXML.addelement!(element, "LegacyShapeIndex", strip(shape.content))
            key = haskey(child, "index") ? "index" : "id"
            haskey(child, key) && EzXML.addelement!(element, "LegacyGeometryIndex", child[key])
        elseif child.name == "substructure"
            throw(ArgumentError("historical OPF shared substructures are unsupported"))
        end
    end
    return nothing
end

function _read_legacy_opf(path)
    document = EzXML.readxml(path)
    opf = EzXML.root(document)
    opf.name == "opf" && haskey(opf, "version") && opf["version"] == "2.0" &&
        haskey(opf, "src") && lowercase(opf["src"]) == "amapsim" ||
        throw(ArgumentError("expected an AMAPsim OPF 2.0 document"))
    roots = findall("topology", opf)
    length(roots) == 1 && haskey(only(roots), "class") && strip(only(roots)["class"]) == "plant" ||
        throw(ArgumentError("expected one historical aerial plant topology"))
    libraries = Set(lowercase(child.name) for child in EzXML.eachelement(opf))
    all(in(libraries), ("meshbdd", "shapebdd")) ||
        throw(ArgumentError("historical OPF requires embedded meshBDD and shapeBDD libraries"))
    topology = only(roots)
    synthetic = !haskey(topology, "id")
    _prepare_legacy_opf_node!(topology, synthetic, Set{Int}())
    # The public PlantGeom reader expects a filename. Give it a normalized
    # copy and leave the historical document untouched, including on failure.
    tree = mktemp() do temporary, io
        print(io, document)
        close(io)
        PlantGeom.read_opf(temporary; coordinate_scale=1.0, read_id=false,
            attribute_types=Dict(:LegacyShapeIndex => Int, :LegacyGeometryIndex => Int,
                :birthTime => Float64, :phyAge => Float64))
    end
    tree[:LegacySyntheticTopology] = synthetic
    if haskey(topology, "parameter_file")
        tree[:LegacyParameterFile] = String(strip(topology["parameter_file"]))
    end
    if haskey(topology, "nb_axes")
        tree[:LegacyAxisCount] = parse(Int, topology["nb_axes"])
    end
    return tree
end
