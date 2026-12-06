# AmapSimEdit's Version 2 writer stores both the simple growth laws and the
# residence/transition records consumed by the differentiation engine.
const _METAMORPHOSIS_RECORD_ORDER = (97, 98, 110, (99:109)...)

_metamorphosis_mode(d::AxisDraft) = d.metamorphosis_mode

_same_metamorphosis_controls(a, b) = a.interpolation == b.interpolation &&
    a.source_positions == b.source_positions && a.source_values == b.source_values

function _same_metamorphosis_curve(a, b)
    _same_metamorphosis_controls(a, b) && return true
    v = first(a.source_values)
    return all(==(v), a.source_values) && all(==(v), b.source_values)
end

function _simple_metamorphosis_records(p)
    law(i) = p.legacy[i]
    all(>=(0), law(124).source_values) || return false
    _same_metamorphosis_curve(law(19), law(98)) &&
        _same_metamorphosis_curve(law(124), law(101)) || return false
    for i in _METAMORPHOSIS_RECORD_ORDER
        i in (98,101) && continue
        v = i == 97 ? -1 : i in (99,100) ? 1 : 0
        all(==(v), law(i).source_values) || return false
    end
    return true
end

function _metamorphosis_record_span(d, index)
    spans = _axis_token_ranges(d.bytes, d.parameters.legacy[index])
    return first(first(spans)):last(last(spans))
end

_metamorphosis_record(d, i) = String(d.bytes[_metamorphosis_record_span(d,i)])

function _metamorphosis_block(d)
    return first(_metamorphosis_record_span(d, 97)):last(_metamorphosis_record_span(d, 109))
end

_with_metamorphosis(d, mode, backup) = AxisDraft(d.bytes, d.filename, d.parameters,
    d.labels, d.product_symbols, d.drawing, d.reference_columns, mode, backup, d.disabled_branch_sections, d.disabled_zones, d.disabled_mechanisms, d.branch_states, d.simple_productions)

function _mirror_simple_curves(d, primary_indices)
    edits = Pair{UnitRange{Int},String}[]
    for i in primary_indices
        target = i == 19 ? 98 : 101
        current = d.parameters.legacy[target]
        source = d.parameters.legacy[i]
        _same_metamorphosis_controls(current, source) && continue
        push!(edits, _metamorphosis_record_span(d,target) => _metamorphosis_record(d,i))
    end
    return isempty(edits) ? d : _axis_edit(d, 0, edits)
end

_mirror_simple_curve(d, i) = _mirror_simple_curves(d, (i,))

function _set_metamorphosis_mode(d::AxisDraft, mode::Symbol)
    mode in (:simple, :semi_markov) || throw(ArgumentError("Choose Simple or Semi-Markov metamorphosis."))
    mode === d.metamorphosis_mode && return d
    if mode === :semi_markov
        if !isnothing(d.semi_markov_backup)
            d = _axis_edit(d, 0, (_metamorphosis_block(d) => d.semi_markov_backup,))
        end
        return _with_metamorphosis(d, mode, nothing)
    end
    all(>=(0), d.parameters.legacy[124].source_values) ||
        throw(ArgumentError("The simple age increment curve contains a negative increment. Edit the increment curve before switching."))
    backup = String(d.bytes[_metamorphosis_block(d)])
    edits = Pair{UnitRange{Int},String}[]
    for i in _METAMORPHOSIS_RECORD_ORDER
        law = d.parameters.legacy[i]
        record = if i in (98,101)
            primary = i == 98 ? 19 : 124
            _same_metamorphosis_controls(law, d.parameters.legacy[primary]) && continue
            _metamorphosis_record(d, primary)
        else
            v = i == 97 ? -1 : i in (99,100) ? 1 : 0
            # Qt writes a single constant record, including the eight inactive
            # destination weights and jumps. The project keeps the original block.
            law.interpolation == AMAPSim.PreviousStep && law.source_positions == [1] &&
                law.source_values == [v] && continue
            "0 1 1 $v"
        end
        push!(edits, _metamorphosis_record_span(d,i) => record)
    end
    next = isempty(edits) ? d : _axis_edit(d, 0, edits)
    return _with_metamorphosis(next, mode, backup)
end

function _restore_metamorphosis_project(d, mode, backup)
    if mode == "simple"
        _simple_metamorphosis_records(d.parameters) ||
            throw(ArgumentError("The stored simple metamorphosis mode is inconsistent with the active FPA."))
        if !isnothing(backup)
            reader = AMAPSim.LegacyLineReader(backup, "archived semi-Markov calibration")
            for i in _METAMORPHOSIS_RECORD_ORDER
                spec = only(s for s in AMAPSim.LEGACY_AXIS_SPECS if s.index == i)
                AMAPSim._read_curve!(reader, spec)
            end
            all(isempty ∘ strip, @view(reader.lines[reader.next_line:end])) ||
                throw(ArgumentError("Unexpected data after the archived semi-Markov calibration."))
        end
    end
    return _with_metamorphosis(d, Symbol(mode), backup)
end

function _metamorphosis_age(age)
    age isa Real && !(age isa Bool) && isinteger(age) && 1 <= age < typemax(Int) ||
        throw(ArgumentError("Enter a positive whole-number FPA age."))
    return Int(age)
end

_metamorphosis_number(x) = x isa Real && !(x isa Bool) && isfinite(x)

function _metamorphosis_points!(edits, d, i, age, v)
    curve = d.parameters.legacy[i]
    # The form shows interpolated values too. Saving another field must not add
    # a knot to this curve or flatten part of its interpolation.
    AMAPSim.valueat(curve, age - 1) == v && return
    append!(edits, _curve_point_edits(curve, _axis_token_ranges(d.bytes,curve), age, v))
end

function _set_simple_metamorphosis(d::AxisDraft, age, probability, increment)
    _metamorphosis_mode(d) === :simple || throw(ArgumentError("Select simple metamorphosis before saving."))
    a = _metamorphosis_age(age)
    _metamorphosis_number(probability) && 0 <= probability <= 1 ||
        throw(ArgumentError("Enter a metamorphosis probability between 0 and 1."))
    _metamorphosis_number(increment) && 0 <= increment <= 1000 ||
        throw(ArgumentError("Enter a physiological age increment between 0 and 1000."))
    edits = Pair{UnitRange{Int},String}[]
    _metamorphosis_points!(edits,d,19,a,probability)
    _metamorphosis_points!(edits,d,124,a,increment)
    isempty(edits) && return d
    return _mirror_simple_curves(_axis_edit(d, 0, edits), (19,124))
end

function _set_semi_markov_metamorphosis(d::AxisDraft, age, trials, probability, shift, weights, jumps)
    _metamorphosis_mode(d) === :semi_markov || throw(ArgumentError("Select semi-Markov metamorphosis before saving."))
    a = _metamorphosis_age(age)
    _metamorphosis_number(trials) && -999 <= trials <= 999 ||
        throw(ArgumentError("Enter a residence trial count from −999 to 999."))
    _metamorphosis_number(probability) && 0 <= probability <= 1 ||
        throw(ArgumentError("Enter a residence probability between 0 and 1."))
    _metamorphosis_number(shift) && -9999 <= shift <= 9999 ||
        throw(ArgumentError("Enter a residence shift from −9999 to 9999."))
    length(weights) == length(jumps) && 1 <= length(weights) <= 5 ||
        throw(ArgumentError("Set a weight and a destination for one to five transitions."))
    all(x -> _metamorphosis_number(x) && x >= 0, weights) && any(>(0), weights) ||
        throw(ArgumentError("Transition weights must be nonnegative and have positive total weight."))
    all(x -> _metamorphosis_number(x) && abs(x) <= 9999, jumps) ||
        throw(ArgumentError("Each transition destination must be finite and at most 9999 in magnitude."))
    edits = Pair{UnitRange{Int},String}[]
    for (i,v) in ((97,trials),(98,probability),(110,shift))
        _metamorphosis_points!(edits,d,i,a,v)
    end
    n = length(weights)
    if n != trunc(Int, AMAPSim.valueat(d.parameters.legacy[99], a-1))
        # The Qt radio group selects the number of destinations for the
        # whole reference axis. Preserve imported variable counts on other edits.
        push!(edits, _metamorphosis_record_span(d,99) => "0 1 1 $n")
    end
    for i in eachindex(weights)
        _metamorphosis_points!(edits,d,98+2i,a,weights[i])
        _metamorphosis_points!(edits,d,99+2i,a,jumps[i])
    end
    isempty(edits) && return d
    sort!(edits; by=edit -> first(first(edit)))
    return _axis_edit(d, 99, edits)
end
