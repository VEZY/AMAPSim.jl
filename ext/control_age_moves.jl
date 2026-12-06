# Parameter::ChangeStep / ChangeRangeStep operate on the Qt calibration widgets.
# The global order limits, dormancy flags and geometry direction have no moving widget.
const _FIXED_AXIS_RECORDS = (11,12,13,43,53,63,82,99)

function _move_control_record(law, lo, hi, offset, move_values)
    surface = law isa AMAPSim.ParameterSurface
    ages = surface ? law.source_physiological_ages : law.source_positions
    selected = findall(a -> lo <= a <= hi, ages)
    isempty(selected) && !move_values && return nothing
    tokens = String.(split(law.provenance.raw_line))
    rows = Dict(a => (surface ? tokens[_surface_level_tokens(law,i)] : tokens[2i+1:2i+2])
                for (i,a) in pairs(ages))
    changed = !isempty(selected)
    for i in (offset > 0 ? reverse(selected) : selected)
        age = ages[i]
        row = pop!(rows, age)
        target = age + offset
        row[1] = isinteger(target) ? string(Int(target)) : string(target)
        if surface
            # Nape adds source control positions to the destination Axe. A new
            # Axe starts in step mode; an existing one keeps its interpolation.
            dest = get(rows, target, [row[1],"0","0","0"])
            points = Dict(parse(Float64,dest[k]) => dest[k:k+1] for k in 5:2:length(dest))
            for k in 5:2:length(row)
                points[parse(Float64,row[k])] = row[k:k+1]
            end
            row = dest[1:4]
            row[4] = string(length(points))
            for pos in sort!(collect(keys(points)))
                append!(row, points[pos])
            end
        end
        rows[target] = row
    end
    if move_values
        for row in values(rows), k in 6:2:length(row)
            value = parse(Float64,row[k])
            if lo <= value <= hi
                row[k] = string(value + offset)
                changed = true
            end
        end
    end
    changed || return nothing
    records = [join(rows[a], " ") for a in sort!(collect(keys(rows)))]
    interpolation = length(rows) == 1 ? "0" : tokens[1]
    return interpolation * " " * string(length(rows)) * " " * join(records, surface ? "\n" : " ")
end

function _shift_age_draft(d, lo, hi, offset)
    edits = Pair{UnitRange{Int},String}[]
    function move(law; values=false)
        record = _move_control_record(law, lo, hi, offset, values)
        isnothing(record) || push!(edits, _metamorphosis_record_span(d,law.provenance.legacy_index) => record)
    end
    for spec in AMAPSim.LEGACY_AXIS_SPECS
        spec.index in _FIXED_AXIS_RECORDS && continue
        if d.metamorphosis_mode === :simple && spec.index in _METAMORPHOSIS_RECORD_ORDER && !(spec.index in (98,101))
            continue
        end
        move(d.parameters.legacy[spec.index])
    end
    for lp in d.parameters.lateral_productions
        for spec in AMAPSim.LEGACY_LATERAL_GLOBAL_SPECS
            spec.index == 10 || move(lp.global_parameters[spec.name])
        end
        for zone in lp.zones, spec in AMAPSim.LEGACY_ZONE_SPECS
            spec.index in (12,13,16,17,20,21) && continue # delayed residence widgets are omitted by Qt
            # Qt's single-age command omits the traumatic jump value. Both
            # commands move the control age of that surface.
            adjust = spec.index in (1,5,23,34) || (spec.index == 52 && lo != hi)
            move(zone.branching[spec.name]; values=adjust)
        end
    end
    isempty(edits) && return d
    return _axis_edit(d, 0, sort!(edits; by=e -> first(first(e))))
end

function _move_control_ages(d, lo::Int, hi::Int, offset::Int)
    1 <= lo <= hi <= 9999 && 1-lo <= offset <= 9999-hi ||
        throw(ArgumentError("Source and destination ages must lie between 1 and 9999."))
    offset == 0 && return d
    moved = _shift_age_draft(d, lo, hi, offset)
    if !isnothing(d.semi_markov_backup)
        archived = _shift_age_draft(_set_metamorphosis_mode(d,:semi_markov), lo, hi, offset)
        backup = String(archived.bytes[_metamorphosis_block(archived)])
        moved = _with_metamorphosis(moved, d.metamorphosis_mode, backup)
    end
    return moved
end

function _age_move_panel(session, draft, error, age)
    number(label,v; min=1) = NumberInput(Float64(v); min, max=9999, step=1, ariaLabel=label)
    from = number("Source age",1)
    to = number("Destination age",2)
    lo = number("First age",2)
    hi = number("Last age",3)
    delta = number("Age offset",1; min=-9998)
    notice = Observable("")
    function apply_move(f,t,s)
        draft[] = _move_control_ages(draft[], f,t,s)
        f <= age.value[] <= t && (age.value[] += s)
        notice[] = "Control ages updated."
    end
    single = _button(session,"Move age") do _
        _guard(error) do
            f,t = Int(from.value[]),Int(to.value[])
            apply_move(f,f,t-f)
        end
    end
    range = _button(session,"Shift age range") do _
        _guard(error) do
            f,t = Int(lo.value[]),Int(hi.value[])
            t > f || throw(ArgumentError("Last age must exceed first age."))
            apply_move(f,t,Int(delta.value[]))
        end
    end
    DOM.details(DOM.summary("Move control ages"),
        DOM.p("At an occupied destination, the moved value wins. For age-by-position laws, other destination positions are kept."),
        DOM.div(_field("Source age",from),_field("Destination age",to),single; class="ra-tools"),
        DOM.div(_field("First age",lo),_field("Last age",hi),_field("Age offset",delta),range; class="ra-tools"),
        DOM.div(notice; role="status"))
end
