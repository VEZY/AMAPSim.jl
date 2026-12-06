# Each growth-cycle family contains the same shoot laws. FPA V2 places the two
# distribution shifts after the ten original records of each family.
const _GROWTH_CYCLES = ((43, 111), (53, 113), (63, 125))
const _GROWTH_CYCLE_TITLES = ("First cycle", "Second cycle", "Cycles 3–5")
const _GROWTH_RULE_NAMES = let
    names = Dict(
        32 => "Maximum trials per growth unit",
        37 => "Probability that the first growth unit is monocyclic",
        38 => "Probability of remaining monocyclic",
        39 => "Probability of remaining polycyclic",
        40 => "Probability of two cycles", 41 => "Probability of three cycles",
        42 => "Probability of four cycles",
    )
    for (cycle, (base, shift)) in pairs(_GROWTH_CYCLES)
        title = _GROWTH_CYCLE_TITLES[cycle]
        for (i, label) in enumerate(("Cycle dormancy (historical FPA field)",
            "Probability of forming two zones", "Preformation trials in a single zone",
            "Elongation probability in a single zone", "Delay before neoformation",
            "Maximum neoformation trials", "Probability of a neoformation trial",
            "Elongation probability in the neoformed zone", "Preformation trials in a two-zone cycle",
            "Elongation probability in the preformed zone (two-zone cycle)"))
            names[base + i - 1] = "$title · $label"
        end
        names[shift] = "$title · Preformation offset in a single zone"
        names[shift+1] = "$title · Preformation offset in a two-zone cycle"
    end
    names
end

# Field 37 is the initial probability of state zero (monocyclic), despite its
# legacy schema name. A fifth cycle class receives the remaining probability.
function _growth_check_cycle_distribution(parameters)
    curves = [parameters.legacy[i] for i in 40:42]
    # The sum is affine between adjacent knots. Mixed step and linear curves
    # can reach their maximum just before or after a knot (duplicate FPA ages).
    for curve in curves, position in curve.positions, age in (prevfloat(position), position, nextfloat(position))
        sum(AMAPSim.valueat(c, age) for c in curves) <= 1 + 8eps(Float64) ||
            throw(ArgumentError("The probabilities of two, three and four cycles sum to more than 1 near physiological age $(round(position+1; sigdigits=8))."))
    end
end

function _growth_set_cycle_distribution(draft::AxisDraft, age::Int, values)
    length(values) == 3 && all(v -> v isa Real && isfinite(v) && 0 <= v <= 1, values) ||
        throw(ArgumentError("Enter three probabilities between 0 and 1."))
    sum(values) <= 1 + 8eps(Float64) || throw(ArgumentError("The three probabilities must sum to at most 1."))
    edits = Pair{UnitRange{Int},String}[]
    for (i, v) in zip(40:42, values)
        curve = _axis_curve(draft, i)
        append!(edits, _curve_point_edits(curve, _axis_token_ranges(draft.bytes, curve), age, v))
    end
    return isempty(edits) ? draft : _axis_edit(draft, 40, edits)
end

function _growth_set_founder(draft::AxisDraft, age, angle, length_cm, diameter_cm)
    age isa Real && isfinite(age) && isinteger(age) && 1 <= age < typemax(Int) ||
        throw(ArgumentError("Initial physiological age must be a positive integer."))
    angle isa Real && isfinite(angle) || throw(ArgumentError("The initial angle must be finite."))
    all(x -> x isa Real && isfinite(x) && x >= 0, (length_cm, diameter_cm)) ||
        throw(ArgumentError("Length and diameter must be nonnegative."))
    edits = Pair{UnitRange{Int},String}[]
    for (i, val) in zip((5, 6, 7, 9), (Int(age), angle, length_cm, diameter_cm))
        scalar = draft.parameters.legacy[i]
        scalar.source_value == val && continue
        push!(edits, only(_axis_token_ranges(draft.bytes, scalar)) => string(val))
    end
    # AmapSimEdit::saveParameterV2 stores the founder angle both in the
    # header and on the insertion-angle curve at the selected founder age.
    # GeomBrancAMAP::computeInsertAngle reads this curve for the primary axis.
    if age != draft.parameters.legacy[5].source_value || angle != draft.parameters.legacy[6].source_value
        curve = _axis_curve(draft, 117)
        append!(edits, _curve_point_edits(curve, _axis_token_ranges(draft.bytes, curve), Int(age), angle))
    end
    return isempty(edits) ? draft : _axis_edit(draft, 5, edits)
end

_growth_value(d, index, age) = AMAPSim.valueat(d.parameters.legacy[index], age - 1) / d.parameters.legacy[index].provenance.conversion
_growth_valid_age(age) = isfinite(age) && isinteger(age) && 1 <= age < typemax(Int)

function _growth_founder_form(d, submit, revision)
    function field(i, key, label; attrs...)
        value = d.parameters.legacy[i].source_value
        return _field(label, DOM.input(; type="number", name=key, required=true, ariaLabel=label, value, attrs...))
    end
    return DOM.form(field(5, "age", "Initial age of the founding bud"; min=1, step=1),
        field(6, "angle", "Initial angle of the founding bud (°)"; step="any"),
        field(7, "length_cm", "Initial internode length (cm)"; min=0, step="any"),
        field(9, "diameter_cm", "Initial internode diameter (cm)"; min=0, step="any"),
        DOM.button("Save founding axis"; type="submit", class="ra-primary");
        class="ra-tools", onsubmit=js"""event => {
            event.preventDefault();
            const f = event.currentTarget.elements;
            $(submit).notify({revision: $revision, age: f.namedItem('age').valueAsNumber,
                angle: f.namedItem('angle').valueAsNumber, length_cm: f.namedItem('length_cm').valueAsNumber,
                diameter_cm: f.namedItem('diameter_cm').valueAsNumber});
        }""")
end

function _growth_law_table(d, age, groups, open)
    rows = []
    for (heading, indices) in groups
        push!(rows, DOM.tr(DOM.th(heading; colspan=2, scope="colgroup")))
        for i in indices
            spec = only(s for s in RULES if s.index == i)
            title = get(_GROWTH_RULE_NAMES, i) do
                rule_name(spec)
            end
            label = last(split(title, " · "; limit=2))
            curve = d.parameters.legacy[i]
            value = string(round(_growth_value(d, i, age); sigdigits=8))
            if spec.unit == :legacy_length || spec.unit == :radian
                value *= " " * rule_unit(spec)
            end
            knot = age - 1 in curve.positions
            open_button = DOM.button(label; type="button", ariaLabel="Open curve · $title",
                onclick=js"() => $(open).notify($i)")
            push!(rows, DOM.tr(DOM.td(open_button), DOM.td(value; class=knot ? "ra-knot" : "ra-derived",
                title=knot ? "Control point" : "Interpolated or extended value")))
        end
    end
    return DOM.table(DOM.tbody(rows...); class="ra-table ra-growth-laws", ariaLabel="Laws at age $(Int(age))")
end

function _growth_distribution_form(d, age, commit, revision)
    probs = [_growth_value(d, i, age) for i in 40:42]
    function probability_input(n, value)
        label = "Probability of $n cycles"
        return _field(label, DOM.input(; name="p$n", type="number", value,
            min=0, max=1, step="any", required=true, ariaLabel=label))
    end
    return DOM.form((probability_input(n, probs[n-1]) for n in 2:4)...,
        _field("Probability of 5 cycles", DOM.output(string(round(1-sum(probs); sigdigits=8)); name="fifth")),
        DOM.button("Save distribution"; type="submit", class="ra-primary"); class="ra-tools",
        oninput=js"""event => {
            const f = event.currentTarget.elements;
            const sum = [2,3,4].reduce((s,n) => s + f.namedItem('p'+n).valueAsNumber, 0);
            f.namedItem('fifth').value = Number.isFinite(sum) ? String(Number((1-sum).toPrecision(8))) : '—';
        }""", onsubmit=js"""event => {
            event.preventDefault();
            const f = event.currentTarget.elements;
            $(commit).notify({revision: $revision, age: $(Int(age)),
                values: [2,3,4].map(n => f.namedItem('p'+n).valueAsNumber)});
        }""")
end

function _growth_unit_panel(session, draft, error, age_field, open_rule)
    open = Observable(0)
    on(open_rule, session, open)
    stage = Dropdown([1=>"Axis organs", 2=>"Polycyclism", 3=>_GROWTH_CYCLE_TITLES[1],
        4=>_GROWTH_CYCLE_TITLES[2], 5=>_GROWTH_CYCLE_TITLES[3]];
        option_to_string=last, ariaLabel="Growth stage to edit")
    age = NumberInput(age_field.value, Dict{Symbol,Any}(:min=>1, :step=>1, :ariaLabel=>"Growth unit physiological age"))
    founder = Observable{Any}(nothing)
    distribution = Observable{Any}(nothing)
    notice = Observable("")
    revision = Observable(1)
    on(session, draft) do _
        notice[] = ""
        revision[] += 1
    end
    for (submit, is_founder) in ((founder, true), (distribution, false))
        on(session, submit) do data
            notice[] = ""
            _guard(error) do
                data["revision"] == revision[] || throw(ArgumentError("The model changed. Check the displayed values before saving."))
                if is_founder
                    changed = _growth_set_founder(draft[], data["age"], data["angle"], data["length_cm"], data["diameter_cm"])
                    message = "Founding axis saved for the whole-plant simulation."
                else
                    data["age"] == age.value[] && first(stage.value[]) == 2 || throw(ArgumentError("Check the physiological age of the displayed distribution."))
                    changed = _growth_set_cycle_distribution(draft[], Int(data["age"]), data["values"])
                    message = "Cycle distribution saved at age $(data["age"])."
                end
                changed === draft[] || (draft[] = changed)
                notice[] = message
            end
        end
    end
    founder_form = map(rev -> _growth_founder_form(draft[], founder, rev), session, revision)
    laws = map(session, revision, age.value, stage.value) do rev, a, choice
        _growth_valid_age(a) || return DOM.p("Enter a whole-number physiological age of at least 1.")
        d = draft[]
        which = first(choice)
        if which == 1
            return _growth_law_table(d, a, (("Organ dimensions by physiological age", (115, 116, 117)),
                ("Growth unit", (32,))), open)
        elseif which == 2
            return DOM.div(_growth_law_table(d, a, (("Transition between growth units", 37:39),), open),
                DOM.h4("Number of cycles in a polycyclic growth unit"),
                DOM.p("The remaining probability applies to units with five cycles. Saving adds a control point to each of the three curves at this age."),
                _growth_distribution_form(d, a, distribution, rev),
                _growth_law_table(d, a, (("Cycle distribution by age", 40:42),), open))
        end
        base, shift = _GROWTH_CYCLES[which-2]
        groups = (("Cycle structure", (base+1, 32)),
            ("Single-zone cycle (preformed)", (base+2, base+3, shift)),
            ("Two-zone cycle · preformed zone", (base+8, base+9, shift+1)),
            ("Two-zone cycle · neoformed zone", (base+4, base+5, base+6, base+7)))
        return DOM.div(_growth_law_table(d, a, groups, open),
            DOM.details(DOM.summary("Cycle dormancy in the FPA"),
                DOM.p("AmapSimEdit writes zero in this field. Both growth engines ignore it when determining dormancy."),
                _growth_law_table(d, a, (("Parameter stored in the FPA", (base,)),), open)))
    end
    plant = DOM.section(Bonito.Asset(joinpath(@__DIR__, "growth_unit_editor.css")),
        DOM.h2("Plant starting conditions"),
        DOM.p("Initial age locates the founding bud on the reference axis. Changing the age or angle also sets the insertion-angle curve at that age. Length and diameter describe the initial internode in the Julia topology. Subsequent organs follow their own curves."),
        founder_form, DOM.div(notice; role="status"); class="ra-panel")
    growth = DOM.section(DOM.h2("Shoot development"),
        DOM.p("Select a physiological age and a law to open its curve. The second cycle has its own settings. Cycles three to five share the same laws."),
        DOM.div(_field("Stage", stage), _field("Physiological age", age); class="ra-tools"), laws,
        DOM.div(notice; role="status"); class="ra-panel ra-growth")
    return plant, growth
end
