# AmapSimEdit's Branch pages, keyed by FPA identifiers (corresp.h).
const _BRANCH_STEPS = (
    (title="Shape",
        help="For bending, use the physiological age of the branch bud at initiation. For straightening, use its final physiological age. The straightening zone is counted in internodes back from the tip.",
        groups=("Bending" => (75, 76, 77), "Tip straightening" => (78, 79))),
    (title="Insertion",
        help="Choose how a branch attaches to its bearing axis. After the delay, the insertion angle changes from its initial value to that value multiplied by the final ratio.",
        groups=("Attachment to the bearing axis" => (73, 117, 118),
            "Insertion angle over time" => (88, 87, 86), "Organ bending" => (80,))),
    (title="Dimension and pruning",
        help="Set the limits that stop branch growth, then the delay before pruning. Before each new internode, the bud's survival probability depends on its current physiological age and position.",
        groups=("Branch growth limits" => (15, 119), "Position counting" => (27, 26),
            "Bud survival" => (122,), "Pruning after growth stops" => (120, 121, 96))),
    (title="Proleptic dormancy",
        help="Calibrate the delay between bud formation and the start of branch growth. Time-step dormancy and growth-test dormancy use different clocks.",
        groups=("Dormancy in time steps" => (22, 21), "Dormancy in growth tests" => (25, 23, 24),
            "Bud development during dormancy" => (20,))),
    (title="Sympodial growth",
        help="A sympodial relay produces a deviation in the axis. The magnitude of a signed probability gives the chance of a deviation. A negative value keeps successive deviations in one plane.",
        groups=("Relay probabilities" => (29, 30), "Deviation angle" => (74, 93, 92))),
)

const _BRANCH_RULE_NAMES = Dict(
    75 => "Young’s modulus", 76 => "Force location along the branch (ratio)",
    77 => "Branch taper ratio", 78 => "Final tip angle", 79 => "Straightening zone (internodes)",
    73 => "Insertion type", 117 => "Initial organ insertion angle",
    118 => "Bearing axis deviation angle", 88 => "Delay before insertion angle changes (time steps)",
    87 => "Duration of insertion angle change (time steps)", 86 => "Final to initial insertion angle ratio",
    80 => "Organ bending angle", 15 => "Maximum number of growth units",
    119 => "Maximum physiological age", 27 => "Count positions within", 26 => "Count positions by",
    122 => "Bud survival probability", 120 => "Pruning delay after reaching a limit (time steps)",
    121 => "Pruning delay after bud death (time steps)", 96 => "Progressive pruning probability",
    22 => "Minimum dormancy (time steps)", 21 => "Probability of dormancy at each time step",
    25 => "Minimum dormancy (growth tests)", 23 => "Dormancy trial count",
    24 => "Probability of dormancy at each growth test", 20 => "Physiological age during dormancy",
    29 => "Sympodial probability between growth units", 30 => "Sympodial probability between growth cycles",
    74 => "Initial sympodial angle", 93 => "Duration of angle change (growth tests)", 92 => "Final sympodial angle",
)

# Qt's Axe::display uses zero-based item numbers. TOPOGU/TOPOUC denote the
# position-counting units, independently of the hierarchy's GROWTHUNIT enum.
# Insertion 8 was labelled "inactive" in the form, but GeomBrancAMAP's INSER8
# actually uses the light direction. Recognize it when opening existing FPAs.
const _BRANCH_CHOICES = Dict(
    20 => ("Keep the initial age", "Advance physiological age"),
    26 => ("Growth tests", "Internodes"),
    27 => ("Growth unit", "Growth cycle", "Whole axis"),
    73 => ("Default insertion", "Attach at the centre", "Plagiotropic", "Align with the bearing axis",
        "Relative to the vertical", "Pseudo-plagiotropic", "Heliotropic", "Random insertion",
        "Relative to the light direction (legacy “inactive”)", "Attach at the surface"),
)

function _branch_validate_point(index, value)
    if haskey(_BRANCH_CHOICES, index)
        choices = _BRANCH_CHOICES[index]
        isinteger(value) && 0 <= value < length(choices) ||
            throw(ArgumentError("Choose a valid $(_BRANCH_RULE_NAMES[index]) setting (FPA codes 0–$(length(choices)-1))."))
    elseif index in (29, 30)
        -1 <= value <= 1 || throw(ArgumentError("A signed sympodial probability must be between −1 and 1."))
    elseif index in (21, 24, 76, 77, 96)
        0 <= value <= 1 || throw(ArgumentError("$(_BRANCH_RULE_NAMES[index]) must be between 0 and 1."))
    end
    return nothing
end

function _branch_choice_form(index, value, age, revision, submit)
    choices = _BRANCH_CHOICES[index]
    options = [DOM.option(label; value=code-1, (value == code-1 ? (; selected=true) : (;))...)
        for (code, label) in pairs(choices)]
    if !(isinteger(value) && 0 <= value < length(choices))
        # Preserve a nonstandard or interpolated source value until the user
        # explicitly selects one of the model's categorical codes.
        pushfirst!(options, DOM.option("Current FPA value: $value"; value="", selected=true, disabled=true))
    end
    return DOM.form(DOM.select(options...; name="choice", required=true, ariaLabel=_BRANCH_RULE_NAMES[index]),
        DOM.button("Apply"; type="submit", ariaLabel="Apply $(_BRANCH_RULE_NAMES[index])"); class="ra-tools",
        onsubmit=js"""event => {
            event.preventDefault();
            const value = event.currentTarget.elements.namedItem('choice').value;
            if (value !== '') $(submit).notify({index: $index, age: $age, revision: $revision, value: Number(value)});
        }""")
end

function _branch_laws(d, step, age, revision, submit, open)
    rows = []
    for (heading, indices) in step.groups
        push!(rows, DOM.tr(DOM.th(heading; colspan=2, scope="colgroup")))
        for index in indices
            title = _BRANCH_RULE_NAMES[index]
            button = DOM.button(title; type="button",
                ariaLabel=(index == 122 ? "Open surface · " : "Open curve · ") * title,
                onclick=js"() => $(open).notify({index: $index, age: $age, revision: $revision})")
            if index == 122
                editor = DOM.td("By position")
            else
                value = _growth_value(d, index, age)
                if haskey(_BRANCH_CHOICES, index)
                    editor = DOM.td(_branch_choice_form(index, value, age, revision, submit))
                else
                    units = d.parameters.legacy[index].provenance.unit
                    display = string(round(value; sigdigits=8), units == :radian ? "°" : "")
                    knot = age - 1 in d.parameters.legacy[index].positions
                    editor = DOM.td(display; class=knot ? "ra-knot" : "ra-derived",
                        title=knot ? "Control point" : "Interpolated or extended value")
                end
            end
            push!(rows, DOM.tr(DOM.td(button), editor))
        end
    end
    return DOM.div(DOM.p(step.help), DOM.table(DOM.tbody(rows...); class="ra-table ra-growth-laws",
        ariaLabel="$(step.title) at physiological age $age"))
end

function _branch_panel(session, draft, error, age_field, open_rule, open_surface)
    step = Dropdown(collect(eachindex(_BRANCH_STEPS)); option_to_string=i->_BRANCH_STEPS[i].title,
        ariaLabel="Branch calibration step")
    age = NumberInput(age_field.value, Dict{Symbol,Any}(:min=>1, :step=>1, :ariaLabel=>"Branch physiological age"))
    open = Observable{Any}(nothing)
    submit = Observable{Any}(nothing)
    notice = Observable("")
    revision_counter = Ref(0)
    revision = map(session, draft, age.value, step.value) do _, _, _
        notice[] = ""
        return revision_counter[] += 1
    end
    function target(request)
        request["revision"] == revision[] || throw(ArgumentError("The selection changed. Check the displayed branch settings."))
        index, a = Int(request["index"]), Int(request["age"])
        a == age.value[] && any(group -> index in last(group), _BRANCH_STEPS[step.value[]].groups) ||
            throw(ArgumentError("Select this branch setting before editing it."))
        return index, a
    end
    on(session, open) do request
        _guard(error) do
            index, a = target(request)
            index == 122 ? open_surface(index, a) : open_rule(index, a)
        end
    end
    on(session, submit) do request
        _guard(error) do
            index, a = target(request)
            haskey(_BRANCH_CHOICES, index) || throw(ArgumentError("Select a branch setting."))
            value = request["value"]
            _branch_validate_point(index, value)
            changed = _axis_set_point(draft[], index, a, value)
            changed === draft[] || (draft[] = changed)
            notice[] = "$(_BRANCH_RULE_NAMES[index]) saved at physiological age $a."
        end
    end
    laws = map(session, revision) do rev
        a = age.value[]
        _growth_valid_age(a) || return DOM.p("Enter a whole-number physiological age of at least 1.")
        return _branch_laws(draft[], _BRANCH_STEPS[step.value[]], Int(a), rev, submit, open)
    end
    return DOM.section(DOM.h2("Branch calibration"),
        DOM.div(_field("Branch development", step), _field("Physiological age", age); class="ra-tools"),
        DOM.p("Select a law to edit its curve at this physiological age. Use Apply to set a botanical choice at this age."),
        laws, DOM.div(notice; role="status"); class="ra-panel ra-growth")
end
