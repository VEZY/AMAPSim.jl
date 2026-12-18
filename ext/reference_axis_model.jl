struct CFGColumn
    title::String
    production::Int
    zone::Int
    laws::Vector{Symbol}
    axis::Int
    automatic::Bool
    qt_record::String
end
CFGColumn(t,p,z,l,a,auto) = CFGColumn(t,p,z,l,a,auto,"")
CFGColumn(t,p,z,l,a) = CFGColumn(t,p,z,l,a,false)

struct CFGTable
    columns::Vector{CFGColumn}
    disabled_zones::Set{Tuple{Int,Int}}
    header::Vector{Int}
end
CFGTable(columns,zones) = CFGTable(columns,zones,ones(Int,16))
CFGTable(columns) = CFGTable(columns, Set{Tuple{Int,Int}}())

"""An FPA document and its workshop annotations and display settings."""
struct AxisDraft{P}
    bytes::Vector{UInt8}
    filename::String
    parameters::P
    labels::Dict{Int,String}
    product_symbols::Dict{Int,Symbol}
    drawing::WorkshopDrawing
    reference_columns::Union{Nothing,Vector{Int},CFGTable}
    metamorphosis_mode::Symbol
    # Verbatim FPA residence and transition records while the simple form is active.
    semi_markov_backup::Union{Nothing,String}
    disabled_branch_sections::Set{Symbol}
    disabled_zones::Set{Tuple{Int,Int}}
    disabled_mechanisms::Set{Tuple{Int,Symbol}}
    branch_states::Dict{Tuple{Int,Symbol},Int}
    simple_productions::Set{Int}
end

AxisDraft(bytes, filename, parameters, labels, roles, drawing, columns, mode, backup) =
    AxisDraft(bytes, filename, parameters, labels, roles, drawing, columns, mode, backup, Set{Symbol}(), Set{Tuple{Int,Int}}(), Set{Tuple{Int,Symbol}}(), Dict{Tuple{Int,Symbol},Int}(), Set{Int}())

AxisDraft(bytes, filename, parameters, labels, roles, drawing, columns) =
    AxisDraft(bytes, filename, parameters, labels, roles, drawing, columns,
        _simple_metamorphosis_records(parameters) ? :simple : :semi_markov, nothing)

AxisDraft(bytes, filename, parameters, labels, roles, drawing) =
    AxisDraft(bytes, filename, parameters, labels, roles, drawing, nothing)
AxisDraft(bytes, filename, parameters, labels, roles) = AxisDraft(bytes, filename, parameters, labels,
    roles, WorkshopDrawing(get(DEMO_SYMBOLS, parameters.source.sha256, nothing)))
AxisDraft(bytes, filename, parameters, labels) = AxisDraft(bytes, filename, parameters, labels, Dict{Int,Symbol}())

function AxisDraft(bytes::Vector{UInt8}, filename::String)
    owned = copy(bytes)
    parameters = AMAPSim.read_parameters(IOBuffer(owned); source=filename)
    return AxisDraft(owned, filename, parameters, Dict{Int,String}())
end

function _axis_curve(draft, index)
    any(s -> s.index == index && s.kind == :curve, AMAPSim.LEGACY_AXIS_SPECS) ||
        throw(ArgumentError("Index $index does not identify a reference-axis curve."))
    return AMAPSim.parameter_by_legacy_index(draft.parameters, index)
end

# Parser provenance supplies the physical starting line and the exact numerical
# tokens. Locate those tokens in the original bytes so wrapped records, blank
# lines, CRLF and non-UTF-8 botanical names survive an edit.
function _axis_token_ranges(bytes, curve)
    offset = 1
    for _ in 2:curve.provenance.line
        offset = something(findnext(==(0x0a), bytes, offset)) + 1
    end
    source = String(copy(bytes))
    ranges = UnitRange{Int}[]
    for token in split(curve.provenance.raw_line)
        span = something(findnext(token, source, offset))
        push!(ranges, span)
        offset = last(span) + 1
    end
    return ranges
end

const _AXIS_WEIGHTS = (100, 102, 104, 106, 108)

function _axis_check_transitions(parameters)
    counts = parameters.legacy[99]
    weights = map(i -> parameters.legacy[i], _AXIS_WEIGHTS)
    # Fractional ages can be reached by an increment or absolute destination.
    # Within each interval between knots/count crossings, the active set is
    # fixed and weights are nonnegative affine functions. Its total is either
    # positive throughout the open interval or zero there.
    positions = Set{Float64}([0.0])
    for curve in (counts, weights...)
        union!(positions, curve.positions)
    end
    all(v -> 1 <= v < 6, counts.values) ||
        throw(ArgumentError("The number of semi-Markov destinations after truncation must be 1–5."))
    if counts.interpolation != AMAPSim.PreviousStep
        for i in 2:length(counts.values)
            p, q = counts.positions[i-1], counts.positions[i]
            a, b = counts.values[i-1], counts.values[i]
            for k in 2:5
                if min(a, b) < k < max(a, b)
                    push!(positions, p + (q-p) * ((k-a)/(b-a)))
                end
            end
        end
    end
    boundaries = sort!(collect(positions))
    midpoints = ((a+b)/2 for (a,b) in zip(boundaries, Iterators.drop(boundaries,1)))
    for age in Iterators.flatten((boundaries, midpoints))
        age < 0 && continue
        n = trunc(Int, AMAPSim.valueat(counts, age))
        mass = sum(AMAPSim.valueat(weights[i], age) for i in 1:n)
        isfinite(mass) && mass > 0 || throw(ArgumentError(
            "At physiological age $(age+1), the active semi-Markov destinations need a positive total weight."))
    end
end

function _axis_edit(draft, index, edits; filename=draft.filename)
    io = IOBuffer()
    offset = 1
    for (span, replacement) in edits
        write(io, @view(draft.bytes[offset:first(span)-1]), replacement)
        offset = last(span) + 1
    end
    write(io, @view draft.bytes[offset:end])
    bytes = take!(io)
    parameters = AMAPSim.read_parameters(IOBuffer(bytes); source=filename)
    if index == 99 || index in _AXIS_WEIGHTS
        _axis_check_transitions(parameters)
    elseif index in 40:42
        _growth_check_cycle_distribution(parameters)
    end
    next = AxisDraft(bytes, filename, parameters, copy(draft.labels), copy(draft.product_symbols),
        draft.drawing, draft.reference_columns, draft.metamorphosis_mode, draft.semi_markov_backup, draft.disabled_branch_sections, draft.disabled_zones, draft.disabled_mechanisms, draft.branch_states, draft.simple_productions)
    if draft.metamorphosis_mode === :simple && index in (19,124)
        return _mirror_simple_curve(next, index)
    end
    return next
end

function _axis_control(curve, age)
    age >= 1 || throw(ArgumentError("FPA editing coordinates start at 1."))
    indices = searchsorted(curve.positions, age - 1)
    length(indices) <= 1 || throw(ArgumentError(
        "Multiple source points map to FPA coordinate $age. This cell is ambiguous."))
    return indices
end

function _axis_set_point(draft::AxisDraft, index::Int, age::Int, value::Real)
    _branch_validate_point(index, value)
    if index == 124 && draft.metamorphosis_mode === :simple && !(0 <= value <= 1000)
        throw(ArgumentError("Enter a physiological age increment between 0 and 1000."))
    end
    if index == 14 && !(isinteger(value) && 1 <= value <= 10000)
        throw(ArgumentError("Enter a drawing symbol ID from 1 to 10000."))
    end
    curve = _axis_curve(draft, index)
    index == 99 && !(isinteger(value) && 1 <= value <= 5) &&
        throw(ArgumentError("Choose between 1 and 5 semi-Markov destinations."))
    if draft.metamorphosis_mode === :simple && 97 <= index <= 110
        hits = _axis_control(curve, age)
        if isempty(hits) || curve.source_values[only(hits)] != value
            return _axis_set_point(_set_metamorphosis_mode(draft, :semi_markov), index, age, value)
        end
    end
    return _set_curve_point(draft, index, curve, _axis_token_ranges(draft.bytes, curve), age, value)
end

# The flat FPA encoding of a positional curve within a surface starts with
# exactly the same mode, count and point pairs as a standalone age curve.
function _set_curve_point(draft, index, curve, spans, age, value)
    edits = _curve_point_edits(curve, spans, age, value)
    return isempty(edits) ? draft : _axis_edit(draft, index, edits)
end

function _curve_point_edits(curve, spans, age, value)
    points = _axis_control(curve, age)
    raw_value = Float64(value)
    isfinite(raw_value) || throw(ArgumentError("A control point must have a finite value."))
    j = first(points)
    if !isempty(points)
        raw_value == curve.source_values[j] && return ()
        return (spans[2*j+2] => string(raw_value),)
    end
    count = length(curve.positions)
    if j <= count
        offset = first(spans[2*j+1])
        newpoint = "$age $raw_value "
    else
        offset = last(last(spans)) + 1
        newpoint = " $age $raw_value"
    end
    return (spans[2] => string(count+1), (offset:offset-1) => newpoint)
end

function _axis_drop_point(draft::AxisDraft, index::Int, age::Int)
    if draft.metamorphosis_mode === :simple && 97 <= index <= 110
        draft = _set_metamorphosis_mode(draft, :semi_markov)
    end
    curve = _axis_curve(draft, index)
    return _drop_curve_point(draft, index, curve, _axis_token_ranges(draft.bytes, curve), age)
end

function _drop_curve_point(draft, index, curve, spans, age)
    points = _axis_control(curve, age)
    isempty(points) && throw(ArgumentError("There is no control point at FPA coordinate $age."))
    count = length(curve.positions)
    count > 1 || throw(ArgumentError("A curve needs at least one control point."))
    j = only(points)
    # Include the separator leading to a deleted pair. If it occupies the
    # final continuation line, leaving a blank line there would turn it into
    # an empty production name when that name is the next FPA record.
    removed = (last(spans[2*j])+1):last(spans[2*j+2])
    return _axis_edit(draft, index, (spans[2] => string(count-1), removed => ""))
end

function _axis_set_interpolation(draft::AxisDraft, index::Int, mode::Int)
    mode in 0:2 || throw(ArgumentError("Choose FPA interpolation 0, 1 or 2."))
    curve = _axis_curve(draft, index)
    Int(curve.interpolation) == mode && return draft
    if draft.metamorphosis_mode === :simple && 97 <= index <= 110
        next = _set_metamorphosis_mode(draft, :semi_markov)
        return _axis_set_interpolation(next, index, mode)
    end
    spans = _axis_token_ranges(draft.bytes, curve)
    return _axis_edit(draft, index, (first(spans) => string(mode),))
end

function _axis_set_label(draft::AxisDraft, age::Int, label::AbstractString)
    age >= 1 || throw(ArgumentError("Physiological ages start at 1."))
    any(c -> c == '\n' || c == '\r', label) && throw(ArgumentError("Age labels occupy one line."))
    labels = copy(draft.labels)
    name = strip(label)
    if isempty(name)
        delete!(labels, age)
    else
        labels[age] = name
    end
    return AxisDraft(draft.bytes, draft.filename, draft.parameters, labels, copy(draft.product_symbols), draft.drawing, draft.reference_columns, draft.metamorphosis_mode, draft.semi_markov_backup, draft.disabled_branch_sections, draft.disabled_zones, draft.disabled_mechanisms, draft.branch_states, draft.simple_productions)
end

function _axis_set_role(draft::AxisDraft, production::Int, role::Union{Nothing,Symbol})
    checkbounds(Bool, draft.parameters.lateral_productions, production) ||
        throw(ArgumentError("Select a lateral production."))
    roles = copy(draft.product_symbols)
    if isnothing(role)
        delete!(roles, production)
    else
        roles[production] = AMAPSim._workshop_role(string(role))
    end
    return AxisDraft(draft.bytes, draft.filename, draft.parameters, copy(draft.labels), roles, draft.drawing, draft.reference_columns, draft.metamorphosis_mode, draft.semi_markov_backup, draft.disabled_branch_sections, draft.disabled_zones, draft.disabled_mechanisms, draft.branch_states, draft.simple_productions)
end

function _axis_set_columns(draft::AxisDraft, indices)
    columns = AMAPSim._workshop_reference_columns(indices)
    return AxisDraft(draft.bytes, draft.filename, draft.parameters, draft.labels,
        draft.product_symbols, draft.drawing, columns, draft.metamorphosis_mode, draft.semi_markov_backup, draft.disabled_branch_sections, draft.disabled_zones, draft.disabled_mechanisms, draft.branch_states, draft.simple_productions)
end

function _axis_project(draft::AxisDraft)
    data = Dict("format" => "AMAPSim.reference-axis", "version" => 2,
        "filename" => draft.filename, "fpa_hex" => bytes2hex(draft.bytes),
        "labels" => Dict(string(k) => v for (k,v) in draft.labels))
    data["disabled_production_zones"] = [[p,z] for (p,z) in sort!(collect(draft.disabled_zones))]
    data["simple_productions"] = sort!(collect(draft.simple_productions))
    data["branch_states"] = [Dict("production"=>p,"mechanism"=>String(f),"states"=>n) for ((p,f),n) in sort!(collect(draft.branch_states);by=first)]
    data["disabled_mechanisms"] = [Dict("production"=>p,"mechanism"=>String(f)) for (p,f) in sort!(collect(draft.disabled_mechanisms))]
    if !isempty(draft.disabled_branch_sections) || !isempty(draft.disabled_zones) || !isempty(draft.disabled_mechanisms) || !isempty(draft.branch_states) || !isempty(draft.simple_productions)
        data["disabled_branch_sections"] = sort!(string.(collect(draft.disabled_branch_sections)))
        data["calibration_fpa_hex"] = data["fpa_hex"]
        data["fpa_hex"] = bytes2hex(_effective_branch_draft(draft).bytes)
    end
    data["product_symbols"] = Dict(string(i) => string(role) for (i, role) in draft.product_symbols)
    if draft.reference_columns isa CFGTable
        data["cfg_header"] = draft.reference_columns.header
        data["disabled_cfg_zones"] = [[p,z] for (p,z) in sort!(collect(draft.reference_columns.disabled_zones))]
        data["calibration_columns"] = [Dict("title"=>c.title, "production"=>c.production,
            "zone"=>c.zone, "laws"=>string.(c.laws), "axis"=>c.axis, "automatic"=>c.automatic,"qt_record"=>c.qt_record) for c in draft.reference_columns.columns]
    elseif !isnothing(draft.reference_columns)
        data["reference_columns"] = draft.reference_columns
    end
    data["metamorphosis_mode"] = string(draft.metamorphosis_mode)
    isnothing(draft.semi_markov_backup) || (data["semi_markov_backup"] = draft.semi_markov_backup)
    drawing = draft.drawing
    isnothing(drawing.profile) || (data["drawing_profile"] = string(drawing.profile))
    if !isempty(drawing.appearances)
        data["organ_appearances"] = Dict(string(i) => Dict(string(k) => v for (k,v) in pairs(a))
            for (i,a) in drawing.appearances)
    end
    if !isnothing(drawing.header)
        data["drawing_header"] = drawing.header
        data["drawing_name"] = drawing.name
    end
    return sprint(io -> TOML.print(io, data; sorted=true))
end

function _axis_read_project(text::AbstractString)
    r = AMAPSim._read_reference_axis_project(IOBuffer(text))
    profile = if isnothing(r.drawing_profile)
        get(DEMO_SYMBOLS, r.parameters.source.sha256, nothing)
    elseif r.drawing_profile in string.(keys(AMAPSim._DRAWINGS))
        Symbol(r.drawing_profile)
    else
        throw(ArgumentError("Unrecognised drawing profile in workshop project."))
    end
    (isnothing(r.drawing_header) || r.drawing_header isa String) && r.drawing_name isa String ||
        throw(ArgumentError("Invalid drawing library in workshop project."))
    drawing = WorkshopDrawing(profile; header=r.drawing_header, name=r.drawing_name)
    r.organ_appearances isa AbstractDict || throw(ArgumentError("Invalid organ appearance table."))
    for (key, a) in r.organ_appearances
        id = AMAPSim._workshop_index(key)
        id <= 10000 && a isa AbstractDict && all(k -> haskey(a,k), ("length_scale", "width_scale", "bend", "color")) ||
            throw(ArgumentError("Invalid organ appearance entry."))
        drawing.appearances[id] = _organ_appearance(a["length_scale"], a["width_scale"], a["bend"], a["color"])
    end
    bytes = isnothing(r.calibration_fpa_hex) ? r.bytes : hex2bytes(r.calibration_fpa_hex)
    parameters = bytes === r.bytes ? r.parameters : AMAPSim.read_parameters(IOBuffer(bytes); source=r.filename)
    d = AxisDraft(bytes, r.filename, parameters, r.age_labels, r.product_symbols, drawing, r.reference_columns)
    if !isnothing(r.calibration_columns)
        columns = CFGColumn[]
        for c in r.calibration_columns
            get(c, "automatic", nothing) isa Bool && get(c, "qt_record", nothing) isa String ||
                throw(ArgumentError("Each calibration column requires automatic and qt_record."))
            push!(columns, CFGColumn(c["title"], c["production"], c["zone"], Symbol.(c["laws"]),
                c["axis"], c["automatic"], c["qt_record"]))
        end
        table = CFGTable(columns, Set{Tuple{Int,Int}}((p,z) for (p,z) in r.disabled_cfg_zones), Int.(r.cfg_header))
        d = AxisDraft(d.bytes, d.filename, d.parameters, d.labels, d.product_symbols, drawing, table)
    end
    d = _with_production_zones(d, Set{Tuple{Int,Int}}((p,z) for (p,z) in r.disabled_production_zones))
    d = _with_branch_states(d, Dict{Tuple{Int,Symbol},Int}((v["production"],Symbol(v["mechanism"]))=>v["states"] for v in r.branch_states))
    d = _with_simple_productions(d, Set{Int}(r.simple_productions))
    d = _with_mechanisms(d, Set{Tuple{Int,Symbol}}((entry["production"], Symbol(entry["mechanism"])) for entry in r.disabled_mechanisms))
    d = _with_branch_sections(d, Set{Symbol}(Symbol.(r.disabled_branch_sections)))
    isnothing(r.metamorphosis_mode) && return d
    return _restore_metamorphosis_project(d, r.metamorphosis_mode, r.semi_markov_backup)
end

function _axis_trial_parameters(draft::AxisDraft, initial_age::Int)
    initial_age >= 1 || throw(ArgumentError("Initial physiological age must be at least 1."))
    start = AMAPSim.parameter_by_legacy_index(draft.parameters, 5)
    start.source_value == initial_age && return draft.parameters
    span = only(_axis_token_ranges(draft.bytes, start))
    return _axis_edit(draft, 5, (span => string(initial_age),)).parameters
end

# AmapSimEdit v1Conf/v2Conf share this preamble: 13 botanical flags, 3 shoot
# flags, the number of enabled productions, 15 flags per production, then
# progressive pruning, semi-Markov selection and the number of destinations.
function _axis_cfg_settings(bytes::Vector{UInt8}, laterals=())
    io = IOBuffer(AMAPSim._decode_legacy_text(bytes))
    match(r"^#Parameter configuration file Version [12]$", strip(readline(io))) !== nothing ||
        throw(ArgumentError("Expected an AmapSimEdit Version 1 or 2 CFG file."))
    body = read(io, String)
    tokens = Iterators.Stateful(eachmatch(r"\S+", body))
    function next_integer()
        isempty(tokens) && throw(ArgumentError("Incomplete CFG header."))
        token = popfirst!(tokens)
        n = tryparse(Int, token.match)
        isnothing(n) && throw(ArgumentError("Unexpected text in the CFG header."))
        return n, token.offset + ncodeunits(token.match)
    end
    header = [first(next_integer()) for _ in 1:16]
    productions, _ = next_integer()
    0 <= productions <= ncodeunits(body) ÷ 15 || throw(ArgumentError("Invalid CFG production count."))
    columns = CFGColumn[]
    disabled_zones = Set{Tuple{Int,Int}}()
    states = Dict{Tuple{Int,Symbol},Int}()
    simple = Set{Int}()
    mechanisms = Set{Tuple{Int,Symbol}}()
    for p in 1:productions
        flags = [first(next_integer()) for _ in 1:15]
        flags[11] in (0,1) || throw(ArgumentError("Invalid CFG Advanced flag."))
        flags[11] == 0 && push!(simple, p)
        for (i,f) in enumerate((:delayed,:immediate,:cycle_delayed,:traumatic))
            code = flags[6+i]
            0 <= code <= (f == :delayed ? 2 : 1) || throw(ArgumentError("Invalid CFG branching mode."))
            states[(p,f)] = code+1
            flags[i] in (0,1) || throw(ArgumentError("Invalid CFG mechanism flag."))
            flags[i] == 0 && push!(mechanisms,(p,f))
        end
        for z in 1:2
            flags[4+z] == 0 && push!(disabled_zones,(p,z))
        end
        name = p in eachindex(laterals) ? laterals[p].name : "LP$p"
        append!(columns, _production_columns(p,name,disabled_zones,mechanisms,states))
    end
    pruning, _ = next_integer()
    switches = [header[1:2]; header[5:10]; pruning]
    all(v -> v in (0,1), switches) || throw(ArgumentError("Invalid CFG branch switch."))
    disabled = Set(s.key for (s,v) in zip(_BRANCH_SWITCHES, switches) if v == 0)
    semi, _ = next_integer()
    semi in (0,1) || throw(ArgumentError("Invalid CFG metamorphosis mode."))
    _, offset = next_integer()
    records = Iterators.Stateful(eachline(IOBuffer(strip(SubString(body, offset)))))
    result = Dict{Int,String}()
    isempty(records) && return (result, semi == 1, CFGTable(columns, disabled_zones, header), disabled, mechanisms, states, simple)  # Qt also accepts files preceding the age-name table.
    count = tryparse(Int, strip(popfirst!(records)))
    !isnothing(count) && count >= 0 || throw(ArgumentError("Invalid CFG age-label count."))
    for _ in 1:count
        isempty(records) && throw(ArgumentError("Incomplete CFG age-label table."))
        fields = split(strip(popfirst!(records)); limit=2)
        isempty(fields) && throw(ArgumentError("Missing physiological age in CFG."))
        age = tryparse(Int, fields[1])
        !isnothing(age) && age >= 1 && !haskey(result, age) ||
            throw(ArgumentError("Invalid or duplicated physiological age in CFG."))
        if length(fields) == 2
            result[age] = strip(fields[2])
        end
    end
    if !isempty(records)
        n = tryparse(Int, strip(popfirst!(records)))
        !isnothing(n) && n >= 0 || throw(ArgumentError("Invalid CFG column count."))
        for _ in 1:n
            isempty(records) && throw(ArgumentError("Incomplete CFG column table."))
            fields = split(strip(popfirst!(records)); limit=5)
            length(fields) >= 4 || throw(ArgumentError("Incomplete CFG column."))
            z, p, shoot = parse.(Int, fields[1:3])
            widget = fields[4]
            title = length(fields) == 5 ? fields[5] : widget
            axis = get(_CFG_AXIS_WIDGETS, widget, 0)
            if shoot in 0:2 && haskey(_CFG_SHOOT_WIDGETS, widget)
                axis = _CFG_SHOOT_WIDGETS[widget][shoot+1]
            end
            law = get(_CFG_ZONE_WIDGETS, widget, nothing)
            if haskey(_CFG_GLOBAL_WIDGETS, widget)
                law = _CFG_GLOBAL_WIDGETS[widget]
                z = -1
            elseif !isnothing(law) && !(z in 0:1)
                throw(ArgumentError("Invalid bearer zone for CFG column $title."))
            end
            push!(columns, CFGColumn(title, isnothing(law) ? 0 : p+1, z+1,
                isnothing(law) ? Symbol[] : [law], axis, false, join(fields[1:4]," ")))
        end
    end
    return result, semi == 1, CFGTable(columns, disabled_zones, header), disabled, mechanisms, states, simple
end

_axis_cfg_labels(bytes::Vector{UInt8}) = first(_axis_cfg_settings(bytes))

function _axis_import_cfg(draft::AxisDraft, bytes::Vector{UInt8})
    imported, semi, table, disabled, mechanisms, states, simple = _axis_cfg_settings(bytes, draft.parameters.lateral_productions)
    labels = merge(draft.labels, imported)
    # A companion CFG can disambiguate identical numerical parameterizations.
    # An import changes no FPA bytes and never discards an archived calibration.
    mode = isnothing(draft.semi_markov_backup) && _simple_metamorphosis_records(draft.parameters) ?
        (semi ? :semi_markov : :simple) : draft.metamorphosis_mode
    return AxisDraft(draft.bytes, draft.filename, draft.parameters, labels, copy(draft.product_symbols),
        draft.drawing, table, mode, draft.semi_markov_backup, disabled, copy(table.disabled_zones), mechanisms, states, simple)
end
