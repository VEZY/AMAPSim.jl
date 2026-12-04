const _LATERAL_FATES = [
    :immediate => "Immediate",
    :delayed => "Delayed",
    :cycle_delayed => "Cycle-delayed",
    :traumatic => "Traumatic",
]

const _LATERAL_TITLES = Dict(
    :nature => "Product nature (FPA code)",
    :axillary_count => "Number of axillary sites",
    :axillary_probability => "Axillary probability",
    :production_start => "Start of the production zone",
    :production_end => "End of the production zone",
    :axillary_phase_angle => "Whorl phase angle",
    :phyllotaxy_angle => "Phyllotactic angle",
    :delayed_branch_counting_direction => "Counting direction for delayed branching",
    :delayed_branch_strength_direction => "Direction of change in vigour",
    :bearing_axis_death_influence => "Effect of bearer axis death",
    :minimum_jump => "Minimum physiological age jump",
    :jump_variation_count => "Number of jump variation trials",
    :jump_variation_probability => "Probability of jump variation",
    :initial_rhythm => "Initial growth rhythm of the product",
    :initial_probability => "Initial branching probability",
    :unbranched_state_probability => "Probability of remaining unbranched",
    :branched_state_probability => "Probability of remaining branched",
    :unbranched_residence_trial_count => "Residence trials (unbranched state)",
    :branched_residence_trial_count => "Residence trials (branched state)",
    :unbranched_minimum_residence => "Minimum residence time (unbranched state)",
    :branched_minimum_residence => "Minimum residence time (branched state)",
)

function _lateral_law_label(spec, group)
    group === :global && return _LATERAL_TITLES[spec.name]
    key = chop(string(spec.name); head=length(string(group)) + 1, tail=0)
    m = match(r"^type_([12])_(.+)$", key)
    !isnothing(m) && return _LATERAL_TITLES[Symbol(m[2])] * " · type " * m[1]
    m = match(r"^initial_state_([01])_probability$", key)
    !isnothing(m) && return "Initial probability of state " * m[1]
    m = match(r"^state_([012])_to_([012])_probability$", key)
    !isnothing(m) && return "Transition probability " * m[1] * " → " * m[2]
    m = match(r"^state_([012])_(stay_probability|residence_trial_count|minimum_residence)$", key)
    if !isnothing(m)
        name = m[2] == "stay_probability" ? "Probability of remaining in the state" :
            m[2] == "minimum_residence" ? "Minimum residence time" : "Residence trials"
        return name * " · state " * m[1]
    end
    return _LATERAL_TITLES[Symbol(key)]
end

function _lateral_law_options(group)
    specs = _lateral_rules(group)
    priority = group === :global ? :axillary_probability :
        group === :delayed ? :delayed_initial_state_0_probability : Symbol(group, :_initial_probability)
    return [s.name => _lateral_law_label(s, group) for s in
        sort(specs; by=s -> (s.name != priority, s.index))]
end

function _lateral_unit(spec)
    spec.unit === :direction && return "direction (FPA code)"
    spec.unit === :category && return "FPA code"
    spec.unit === :development_time && return "development rhythm (FPA)"
    return rule_unit(spec)
end

_valid_lateral_coord(x) = isfinite(x) && isinteger(x) && 1 <= x < typemax(Int)

# In a ragged surface, the two rows contributing at a given age can have
# different positions and different interpolation modes.
function _surface_support(surface, age)
    ages = surface.physiological_ages
    i = clamp(searchsortedlast(ages, age), 1, length(ages))
    if age <= ages[i] || i == length(ages) || surface.interpolation == AMAPSim.PreviousStep
        return (surface.curves[i],)
    end
    return (surface.curves[i], surface.curves[i+1])
end

function _slice_plot_data(field, age, position, orientation)
    line = Makie.Point2d[]
    knots = Makie.Point2d[]
    cursor = Makie.Point2d[]
    isnothing(field) && return (; line, knots, cursor)
    isfinite(age) && 1 <= age < typemax(Int) || return (; line, knots, cursor)
    field isa AMAPSim.ParameterCurve || (isfinite(position) && 1 <= position < typemax(Int)) || return (; line, knots, cursor)
    x_age = age - 1
    x_position = position - 1
    source_units = field.provenance.conversion
    if field isa AMAPSim.ParameterCurve
        grid = unique(field.positions)
        controls = grid
        evaluate = x -> AMAPSim.valueat(field, x) / source_units
        selected = x_age
    elseif orientation == :age
        grid = field.physiological_ages
        controls = [a for (a,row) in zip(grid,field.curves) if x_position in row.positions]
        evaluate = x -> AMAPSim.valueat(field, x, x_position) / source_units
        selected = x_age
    else
        rows = _surface_support(field, x_age)
        grid = sort!(unique!(vcat([row.positions for row in rows]...)))
        controls = x_age in field.physiological_ages ? unique(first(rows).positions) : Float64[]
        evaluate = x -> AMAPSim.valueat(field, x_age, x) / source_units
        selected = x_position
    end
    xs = sort!(unique!(vcat(grid, selected)))
    for (i,x) in pairs(xs)
        if i > 1
            # Left limits preserve steps, including mixtures of linear and
            # step-interpolated rows at an intermediate physiological age.
            push!(line, Makie.Point2d(x + 1, evaluate(prevfloat(x))))
        end
        push!(line, Makie.Point2d(x + 1, evaluate(x)))
    end
    for x in controls
        push!(knots, Makie.Point2d(x + 1, evaluate(x)))
    end
    push!(cursor, Makie.Point2d(selected + 1, evaluate(selected)))
    return (; line, knots, cursor)
end

function _slice_figure(session, plot_data, xlabel, ylabel)
    figure = Makie.Figure(size=(510, 250))
    chart = Makie.Axis(figure[1, 1]; xlabel, ylabel)
    Makie.lines!(chart, map(d -> d.line, session, plot_data); color=:seagreen, linewidth=2)
    Makie.scatter!(chart, map(d -> d.knots, session, plot_data); color=:seagreen, markersize=8)
    Makie.scatter!(chart, map(d -> d.cursor, session, plot_data); color=:sienna, marker=:diamond, markersize=11)
    function fit_cut(data)
        isempty(data.line) && return
        limits = map(1:2) do dim
            lo,hi = extrema(p -> Float64(p[dim]), data.line)
            margin = hi > lo ? 0.06 * (hi-lo) : (dim == 1 ? 0.5 : max(0.05, 0.05 * abs(lo)))
            (lo-margin, hi+margin)
        end
        Makie.limits!(chart, limits...)
    end
    on(fit_cut, session, plot_data)
    fit_cut(plot_data[])
    return figure, chart
end

function _knot_buttons(coordinates, widget)
    return [DOM.button(string(Int(x+1)); type="button",
        onclick=js"() => $(widget.value).notify($(x+1))") for x in unique(coordinates)]
end

# Coordinates round-trip through Julia to evaluate the selected curve. A user
# can already be typing a replacement while that answer is travelling back.
# Keep the input they typed for this point and commit its visible value together
# with the coordinates acknowledged by the server.
function _lateral_value_input(session, point, commit)
    input = DOM.input(; type="number", step="any", autocomplete="off", ariaLabel="Lateral law value")
    apply = DOM.button("Apply value"; type="button", class="ra-primary ra-lateral-apply", disabled=true)
    Bonito.onload(session, input, js"""el => {
        const panel = el.closest('section');
        const button = panel.querySelector('.ra-lateral-apply');
        const field = label => panel.querySelector('[aria-label="' + label + '"]');
        const option = label => field(label).selectedOptions[0]?.textContent || '';
        const liveKey = () => {
            const zone = option('Bearer zone');
            const global = zone === 'Across the production';
            return JSON.stringify([option('Lateral production'), zone, global ? '' : option('Branching mechanism'),
                option('Production law'), field('Bearer physiological age').valueAsNumber,
                global ? 0 : field('Position on the bearer').valueAsNumber]);
        };
        let current = null, acknowledged = null, typedFor = null, lastKey = null;
        const refresh = () => {
            const key = liveKey(), ready = current && key === acknowledged;
            if (key !== lastKey && typedFor !== key) typedFor = null;
            lastKey = key;
            if (ready && typedFor !== key) el.value = current.value;
            button.disabled = !ready || !Number.isFinite(el.valueAsNumber);
            button.setAttribute('aria-busy', ready ? 'false' : 'true');
            button.title = ready ? '' : 'Reading the selected coordinates…';
        };
        const receive = p => {
            current = p;
            acknowledged = p && JSON.stringify([p.production, p.zone, p.fate, p.law, p.age, p.position]);
            refresh();
            requestAnimationFrame(refresh);
        };
        panel.addEventListener('input', e => {
            if (e.target === el) typedFor = liveKey();
            refresh();
        });
        panel.addEventListener('change', refresh);
        button.addEventListener('click', () => {
            refresh();
            if (button.disabled) return;
            $(commit).notify({ticket: current.ticket, index: current.index, age: current.age, position: current.position, value: el.valueAsNumber});
            typedFor = null;
        });
        $(point).on(receive);
        receive($(point).value);
    }""")
    return input, apply
end

function _lateral_production_options(draft, selected)
    names = [p.name for p in draft.parameters.lateral_productions]
    choices = [0 => "Founding axis"]
    selected == -1 && pushfirst!(choices, -1 => "Unspecified origin")
    for (i, name) in pairs(names)
        push!(choices, i => (count(==(name), names) > 1 ? "$name (no. $i)" : name))
    end
    return choices
end

function _lateral_production_selector(session, draft, selected)
    options = _lateral_production_options(draft[], selected[])
    index = findfirst(p -> first(p) == selected[], options)
    menu = Dropdown(options; index=something(index, 1),
        option_to_string=last, ariaLabel="Lateral production")
    select_new = Ref{Union{Nothing,Int}}(nothing)
    syncing = Ref(false)
    function sync!(_)
        syncing[] && return
        requested = something(select_new[], selected[])
        options = _lateral_production_options(draft[], requested)
        id = any(p -> first(p) == requested, options) ? requested : 0
        syncing[] = true
        try
            if options != sort(menu.options[]; by=first)
                # Bonito selects the first entry when the option list changes.
                # Put the requested FPA production there, including a new copy.
                i = findfirst(p -> first(p) == id, options)
                pushfirst!(options, splice!(options, i))
                menu.option_index[] = 1
                menu.options[] = Any[options...]
            else
                i = findfirst(p -> first(p) == id, menu.options[])
                menu.option_index[] == i || (menu.option_index[] = i)
            end
            selected[] == id || (selected[] = id)
        finally
            syncing[] = false
            select_new[] = nothing
        end
    end
    on(session, menu.value) do item
        syncing[] || selected[] == first(item) || (selected[] = first(item))
    end
    on(sync!, session, selected)
    on(sync!, session, draft)
    sync!(nothing)
    return menu, select_new
end

function _lateral_panel(session, draft, error, age_field, selected_production)
    production, select_copy = _lateral_production_selector(session, draft, selected_production)
    zone = Dropdown([0 => "Across the production", 1 => "Preformed zone", 2 => "Neoformed zone"];
        option_to_string=last, ariaLabel="Bearer zone")
    fate = Dropdown(_LATERAL_FATES; option_to_string=last, ariaLabel="Branching mechanism")
    group() = first(zone.value[]) == 0 ? :global : first(fate.value[])
    law = Dropdown(_lateral_law_options(group()); option_to_string=last, ariaLabel="Production law")
    age = NumberInput(age_field.value, Dict{Symbol,Any}(:min=>1, :step=>"any", :ariaLabel=>"Bearer physiological age"))
    position = NumberInput(1.0; min=1, step=1, ariaLabel="Position on the bearer")
    point = Observable{Any}(nothing)
    ticket = Ref(0)
    commit = Observable{Any}(nothing)
    value, apply = _lateral_value_input(session, point, commit)
    copy_name = TextField(""; ariaLabel="New production name")
    new_name = TextField(""; ariaLabel="Production name to add")
    model = Dropdown(["Markov", "Semi-Markov"]; ariaLabel="Branching model")
    cut = Dropdown([:position => "By position at a fixed age", :age => "By age at a fixed position"];
        option_to_string=last, ariaLabel="Slice direction")
    modes = ["Step", "Linear", "Legacy linear (2)"]
    outer = Dropdown(modes; ariaLabel="Interpolation between ages")
    inner = Dropdown(modes; ariaLabel="Interpolation between positions")
    context = Observable{Any}(nothing)
    notice = Observable("")
    roles = ["" => "Default role (Internode)", "Leaf" => "Leaf",
        "Internode" => "Internode", "Flower" => "Flower", "Fruit" => "Fruit"]
    role = Dropdown(roles; option_to_string=last, ariaLabel="Botanical role for PlantSimEngine")
    function sync_role!(p)
        name = string(get(draft[].product_symbols, p, ""))
        options = any(r -> first(r) == name, roles) ? roles : [roles; name => name]
        if role.options[] != options
            role.option_index[] = 1
            role.options[] = Any[options...]
        end
        role.option_index[] = findfirst(r -> first(r) == name, options)
    end

    function read_selection!(_)
        p = first(production.value[])
        sync_role!(p)
        items = draft[].parameters.lateral_productions
        if !checkbounds(Bool, items, p)
            context[] = nothing
            return
        end
        family = group()
        specs = _lateral_rules(family)
        i = findfirst(s -> s.name === first(law.value[]), specs)
        isnothing(i) && return
        spec = specs[i]
        z = first(zone.value[])
        parameter = _lateral_parameter(draft[], p, z, spec.name)
        applied_model = z == 0 ? nothing : items[p].branching_models[_lateral_model_slot(family)]
        isnothing(applied_model) || (model.option_index[] = Int(applied_model) + 1)
        outer.option_index[] = Int(parameter.interpolation) + 1
        context[] = (; production=p, zone=z, family, spec, parameter, applied_model)
        notice[] = ""
    end
    function change_group!(_)
        options = _lateral_law_options(group())
        if options != law.options[]
            law.option_index[] = 1
            law.options[] = Any[options...]
        end
        read_selection!(nothing)
    end
    for obs in (draft, production.value, law.value)
        on(read_selection!, session, obs)
    end
    for obs in (zone.value, fate.value)
        on(change_group!, session, obs)
    end
    read_selection!(nothing)

    surface = map(c -> !isnothing(c) && c.zone != 0, session, context)
    function read_point!(_)
        c, a, r = context[], age.value[], position.value[]
        if isnothing(c) || !_valid_lateral_coord(a) || (c.zone != 0 && !_valid_lateral_coord(r))
            point[] = nothing
            return
        end
        f = c.parameter
        if c.zone == 0
            raw = AMAPSim.valueat(f, a-1)
        else
            raw = AMAPSim.valueat(f, a-1, r-1)
            i = findfirst(==(a-1), f.physiological_ages)
            inner.option_index[] = isnothing(i) ? 1 : Int(f.curves[i].interpolation)+1
        end
        ticket[] += 1
        point[] = Dict("ticket"=>ticket[], "production"=>last(production.value[]), "zone"=>last(zone.value[]),
            "fate"=>(c.zone == 0 ? "" : last(fate.value[])), "law"=>last(law.value[]),
            "index"=>f.provenance.legacy_index, "age"=>Int(a), "position"=>(c.zone == 0 ? 0 : Int(r)),
            "value"=>raw / f.provenance.conversion)
    end
    for obs in (context, age.value, position.value)
        on(read_point!, session, obs)
    end
    read_point!(nothing)
    function edit(transform, description)
        _guard(error) do
            c = context[]
            isnothing(c) && throw(ArgumentError("Select a lateral production."))
            updated = transform(c)
            updated === draft[] || (draft[] = updated)
            notice[] = description
        end
        isempty(error[]) || (notice[] = error[])
    end
    function coords(c)
        a = age.value[]
        _valid_lateral_coord(a) || throw(ArgumentError("Bearer age must be a positive integer."))
        c.zone == 0 && return (Int(a), nothing)
        r = position.value[]
        _valid_lateral_coord(r) || throw(ArgumentError("Position must be a positive integer."))
        return (Int(a), Int(r))
    end
    on(session, commit) do request
        isnothing(request) && return
        edit("Point saved in the current model.") do c
            a, r = coords(c)
            index = c.parameter.provenance.legacy_index
            (ticket[], index, a, something(r,0)) == (request["ticket"], request["index"], request["age"], request["position"]) ||
                throw(ArgumentError("The coordinates changed. Check the selected point."))
            _lateral_set_point(draft[], index, a, r, request["value"])
        end
    end
    duplicate = _button(session, "Create copy") do _
        _guard(error) do
            p = selected_production[]
            p > 0 || throw(ArgumentError("Select a production to duplicate."))
            updated = _lateral_duplicate(draft[], p, copy_name.value[])
            n = length(updated.parameters.lateral_productions)
            select_copy[] = n
            draft[] = updated
            copy_name.value[] = ""
            notice[] = "Selected the copy “$(updated.parameters.lateral_productions[n].name)”."
        end
        isempty(error[]) || (notice[] = error[])
    end
    delete_request = Observable{Any}(nothing)
    delete_revision = Ref(0)
    delete_form = map(session, draft, selected_production) do d, p
        delete_revision[] += 1
        p in eachindex(d.parameters.lateral_productions) || return DOM.div()
        revision = delete_revision[]
        name = d.parameters.lateral_productions[p].name
        DOM.details(DOM.summary("Remove production"),
            DOM.p("Remove “$(name)” and its laws from the current model? Remaining productions and roles are renumbered."),
            DOM.button("Confirm removal"; type="button",
                onclick=js"() => $(delete_request).notify($revision)"))
    end
    on(session, delete_request) do revision
        _guard(error) do
            revision == delete_revision[] || throw(ArgumentError("The selection changed. Choose the production again."))
            p = selected_production[]
            name = draft[].parameters.lateral_productions[p].name
            updated = _lateral_remove(draft[], p)
            select_copy[] = min(p, length(updated.parameters.lateral_productions))
            draft[] = updated
            notice[] = "Removed “$(name)”."
        end
        isempty(error[]) || (notice[] = error[])
    end
    add = _button(session, "Add production") do _
        _guard(error) do
            updated = _add_lateral(draft[], new_name.value[])
            select_copy[] = length(updated.parameters.lateral_productions)
            draft[] = updated
            new_name.value[] = ""
            notice[] = "The new production is selected."
        end
    end
    set_role = _button(session, "Save role") do _
        _guard(error) do
            name = first(role.value[])
            draft[] = _axis_set_role(draft[], selected_production[], isempty(name) ? nothing : Symbol(name))
            notice[] = "Role saved in the project."
        end
    end
    remove = _button(session, "Remove lateral control point") do _
        edit("Point removed from the current model.") do c
            _lateral_drop_point(draft[], c.parameter.provenance.legacy_index, coords(c)...)
        end
    end
    remove_age = _button(session, "Remove age slice") do _
        edit("Age slice removed from the current model.") do c
            _lateral_drop_age(draft[], c.parameter.provenance.legacy_index, first(coords(c)))
        end
    end
    set_model = _button(session, "Apply branching model") do _
        edit("Branching model saved for both zones.") do c
            _lateral_set_model(draft[], c.production, c.family, model.option_index[]-1)
        end
    end
    function set_mode(widget, along_age, caption)
        _button(session, caption) do _
            edit("Interpolation saved.") do c
                level = along_age ? nothing : first(coords(c))
                _lateral_set_interpolation(draft[], c.parameter.provenance.legacy_index, level, widget.option_index[]-1)
            end
        end
    end
    outer_apply = set_mode(outer, true, "Apply between ages")
    inner_apply = set_mode(inner, false, "Apply between positions")
    mode_note = map(session, context) do c
        isnothing(c) && return ""
        notes = String[]
        if c.family === :cycle_delayed
            push!(notes, "In the historical engine, Markov enables branching at the end of the cycle. Semi-Markov leaves it inactive.")
        elseif c.family in (:traumatic, :delayed)
            push!(notes, "Delayed and traumatic branching share this model in the historical engine.")
        end
        if c.family !== :cycle_delayed && occursin("residence", String(c.spec.name)) &&
                c.applied_model === AMAPSim.MarkovModel
            push!(notes, "This residence law applies in semi-Markov mode.")
        end
        return join(notes, " ")
    end
    bearer = map(session, context, age.value) do c,a
        (isnothing(c) || !_valid_lateral_coord(a)) && return ""
        globals = draft[].parameters.lateral_productions[c.production].global_parameters
        sites = trunc(BigInt, AMAPSim.valueat(globals.axillary_count, a-1))
        p = round(100 * AMAPSim.valueat(globals.axillary_probability, a-1); sigdigits=5)
        label = get(draft[].labels, Int(a), "")
        age_name = isempty(label) ? string(Int(a)) : "$(Int(a)) ($label)"
        whorl = sites == 1 ? "1 axillary site" : "$sites axillary sites"
        return "Bearer age $age_name · $whorl · axillary probability $p%"
    end

    plot_data = map(session, context, age.value, position.value, cut.value) do c,a,r,orientation
        _slice_plot_data(isnothing(c) ? nothing : c.parameter, a, r, first(orientation))
    end
    along = map(session, surface, cut.value) do is_surface, orientation
        is_surface && first(orientation) === :position ? "Position on the bearer (FPA)" : "Bearer physiological age (FPA)"
    end
    unit = map(c -> isnothing(c) ? "" : _lateral_unit(c.spec), session, context)
    figure, _ = _slice_figure(session, plot_data, along, unit)
    knots = map(session, context, age.value) do c,a
        isnothing(c) && return DOM.div()
        f = c.parameter
        ages = c.zone == 0 ? f.positions : f.physiological_ages
        age_list = DOM.div(_knot_buttons(ages, age)...; class="ra-knots")
        if c.zone == 0
            return DOM.div(DOM.strong("Control ages"), age_list)
        end
        i = findfirst(==(a - 1), ages)
        positions = if isnothing(i)
            DOM.p("Applying a value at this age creates a step-interpolated slice with that value at every position.")
        else
            DOM.div(DOM.strong("Control positions at this age"),
                DOM.div(_knot_buttons(f.curves[i].positions, position)...; class="ra-knots"))
        end
        DOM.div(DOM.strong("Ages with stored slices"), age_list, positions)
    end
    surface_style = map(show -> show ? "" : "display:none", session, surface)
    controls_style = map(c -> isnothing(c) ? "display:none" : "", session, context)
    function open_emission(p, event)
        p in eachindex(draft[].parameters.lateral_productions) || return
        family = any(s -> s.name == event.law, _lateral_rules(:global)) ? :global : _emission_family(event.law)
        selected_production[] = p
        if family === :global
            zone.option_index[] = 1
        else
            fate.option_index[] = findfirst(option -> first(option) == family, _LATERAL_FATES)
            zone.option_index[] = event.zone + 1
            cut.option_index[] = 1
        end
        law.option_index[] = findfirst(option -> first(option) == event.law, law.options[])
        age.value[] = event.age
        position.value[] = event.position
        Bonito.evaljs(session, js"""document.getElementById('ra-productions').scrollIntoView()""")
    end
    panel = DOM.section(DOM.h2("Lateral productions"),
        DOM.details(DOM.summary("Add a lateral production"),
            DOM.div(_field("Production name to add", new_name), add; class="ra-tools")),
        DOM.div(_field("Lateral production", production),
            DOM.div(_field("Bearer zone", zone); style=controls_style),
            DOM.div(_field("Branching mechanism", fate); style=surface_style); class="ra-tools"),
        DOM.p(bearer; style=controls_style),
        DOM.details(DOM.summary("Role in structure–function models"),
            DOM.div(_field("Botanical role for PlantSimEngine", role), set_role; class="ra-tools"),
            DOM.p("Save the project to pass this role to a functional model. The FPA stores the growth laws.");
            style=controls_style),
        DOM.details(DOM.summary("Duplicate production"),
            DOM.p("The copy inherits the laws of both zones. Both the copy and the original participate in the simulation."),
            DOM.div(_field("New production name", copy_name), duplicate; class="ra-tools"); style=controls_style),
        delete_form, DOM.div(notice; role="status"),
        DOM.div(DOM.div(
            _field("Production law", law),
            DOM.div(_field("Bearer physiological age", age),
                DOM.div(_field("Position on the bearer", position); style=surface_style),
                _field("Lateral law value", value); class="ra-tools"),
            DOM.div(apply, remove, DOM.div(remove_age; style=surface_style); class="ra-tools"),
            DOM.div(_field("Interpolation between ages", outer), outer_apply; class="ra-tools"),
            DOM.div(DOM.div(_field("Interpolation between positions", inner), inner_apply; class="ra-tools"),
                DOM.div(_field("Model for both zones", model), set_model; class="ra-tools"),
                DOM.p(mode_note); style=surface_style)),
            DOM.div(DOM.div(_field("Slice direction", cut); style=surface_style),
                DOM.div(figure; class="ra-curve"),
                DOM.p("Green dots mark the FPA control points. The diamond shows the value at the selected coordinate."),
                knots); class="ra-lateral-grid", style=controls_style);
        class="ra-panel")
    return panel, open_emission
end
