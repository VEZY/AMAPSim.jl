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

function _lateral_law_options(group, states=0, semi=false, advanced=true)
    specs = _lateral_rules(group)
    if group !== :global && states != 0
        specs = filter(specs) do spec
            i = spec.index
            # FPA zone record numbers are shared by the preformed and neoformed zones.
            if group === :delayed
                i <= 4 && return true                     # type 1 organ
                i <= 8 && return states == 3               # type 2 organ
                states == 1 && return false
                states == 2 && !(i in (10,11,12,13,15,16,17)) && return false
                return semi || !(i in (12,13,16,17,20,21))
            end
            organ = group === :immediate ? (23:26) : group === :cycle_delayed ? (34:37) : (52:55)
            i in organ && return true
            states == 1 && return false
            return semi || !(i in (29,30,32,33,40,41,43,44,47,48,50,51))
        end
    end
    if !advanced
        specs = filter(s -> group === :global ? !haskey(_SIMPLE_GLOBAL_DEFAULTS,s.name) : !haskey(_SIMPLE_ZONE_DEFAULTS,s.index), specs)
    end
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
            const tab = panel.querySelector('[role="tab"][aria-selected="true"]');
            const fate = tab?.getAttribute('aria-label') || '';
            const global = fate === 'Production settings';
            return JSON.stringify([option('Lateral production'), global ? 'Across the production' : option('Bearer zone'), global ? '' : fate,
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
    toggle_zone = Observable{Any}(nothing)
    on(session, toggle_zone) do action
        _guard(error) do
            p = Int(action["production"])
            p == selected_production[] || return
            if haskey(action,"advanced")
                draft[] = _set_advanced(draft[],p,action["advanced"])
            elseif haskey(action,"states")
                draft[] = _set_branch_states(draft[],p,Symbol(action["mechanism"]),Int(action["states"]))
            elseif haskey(action,"mechanism")
                draft[] = _set_mechanism_enabled(draft[], p, Symbol(action["mechanism"]), action["enabled"])
            else
                draft[] = _set_zone_enabled(draft[], p, Int(action["zone"]), action["enabled"])
            end
        end
    end
    families = [:global => "Production settings"; _LATERAL_FATES]
    active_tab = Observable(1)
    group() = first(families[active_tab[]])
    tabs = map(enumerate(families) |> collect) do (i, (f, name))
        selected = map(j -> string(i == j), session, active_tab)
        status = map(session, draft, selected_production) do d, p
            f === :global ? "" : (p,f) in d.disabled_mechanisms ? "Off" : "On"
        end
        DOM.button(name, DOM.small(status); type="button", role="tab", ariaLabel=name,
            Symbol("aria-selected")=>selected, tabindex=map(j -> i == j ? 0 : -1, session, active_tab), onclick=js"() => $(active_tab).notify($i)")
    end
    tab_settings = map(session, draft, selected_production, active_tab) do d, p, tab
        p in eachindex(d.parameters.lateral_productions) || return DOM.span()
        f, name = families[tab]
        if f === :global
            inputs = map(enumerate(("Preformed zone enabled","Neoformed zone enabled")) |> collect) do (z,label)
                enabled = !((p,z) in d.disabled_zones)
                DOM.label(DOM.input(; type="checkbox", (enabled ? (;checked=true) : (;))...,
                    onchange=js"event => $(toggle_zone).notify({production: $p, zone: $z, enabled: event.target.checked})"), label)
            end
            advanced = DOM.label(DOM.input(; type="checkbox", (p in d.simple_productions ? (;) : (;checked=true))...,
                onchange=js"event => $(toggle_zone).notify({production: $p, advanced: event.target.checked})"), "Advanced")
            return DOM.div(advanced, inputs...; class="ra-tools")
        end
        enabled = !((p,f) in d.disabled_mechanisms)
        activation = DOM.label(DOM.strong("$name branching"),
            DOM.span(DOM.input(; type="checkbox", role="switch", ariaLabel="Enable $(lowercase(name)) branching",
                (enabled ? (;checked=true) : (;))...,
                onchange=js"event => $(toggle_zone).notify({production: $p, mechanism: $(String(f)), enabled: event.target.checked})"),
                enabled ? "On" : "Off"); class="ra-mechanism-heading")
        enabled || return activation
        n = get(d.branch_states,(p,f),0)
        labels = f === :delayed ? ("Systematic", "Two states", "Three states") : ("Systematic", "Two states")
        choices = map(enumerate(labels) |> collect) do (i, label)
            DOM.label(DOM.input(; type="radio", name="states-$p-$f", value=i,
                (n == i ? (;checked=true) : (;))...,
                onchange=js"event => $(toggle_zone).notify({production: $p, mechanism: $(String(f)), states: Number(event.target.value)})"), label)
        end
        DOM.div(activation, DOM.fieldset(DOM.legend("Branching pattern"),
            n == 0 ? DOM.small("As stored in FPA") : DOM.span(), choices...; class="ra-mechanism"))
    end
    zone = Dropdown([1 => "Preformed zone", 2 => "Neoformed zone"];
        option_to_string=last, ariaLabel="Bearer zone")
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
    model_choices = map(session, model.option_index) do selected
        choices = map(enumerate(("Markov", "Semi-Markov")) |> collect) do (i, label)
            DOM.label(DOM.input(; type="radio", name="branching-model", value=i,
                (i == selected ? (;checked=true) : (;))...,
                onchange=js"event => $(model.option_index).notify(Number(event.target.value))"), label)
        end
        DOM.fieldset(DOM.legend("State transitions · both bearer zones"), choices...; class="ra-mechanism")
    end
    cut = Dropdown([:position => "By position at a fixed age", :age => "By age at a fixed position"];
        option_to_string=last, ariaLabel="Slice direction")
    modes = ["Step", "Linear", "Legacy linear (2)"]
    outer = Dropdown(modes; ariaLabel="Interpolation between ages")
    inner = Dropdown(modes; ariaLabel="Interpolation between positions")
    context = Observable{Any}(nothing)
    notice = Observable("")
    roles = ["" => "Default role (Internode)", "Leaf" => "Leaf",
        "Internode" => "Internode", "Flower" => "Flower",
        "Inflorescence" => "Inflorescence", "Fruit" => "Fruit"]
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
        z = family === :global ? 0 : first(zone.value[])
        parameter = _lateral_parameter(draft[], p, z, spec.name)
        applied_model = z == 0 ? nothing : items[p].branching_models[_editor_model_slot(family)]
        isnothing(applied_model) || (model.option_index[] = Int(applied_model) + 1)
        outer.option_index[] = Int(parameter.interpolation) + 1
        context[] = (; production=p, zone=z, family, spec, parameter, applied_model)
        notice[] = ""
    end
    function change_group!(_)
        family = group()
        d, p = draft[], first(production.value[])
        checkbounds(Bool, d.parameters.lateral_productions, p) || return read_selection!(nothing)
        states = get(d.branch_states, (p, family), 0)
        semi = family !== :global && d.parameters.lateral_productions[p].branching_models[_editor_model_slot(family)] != AMAPSim.MarkovModel
        options = _lateral_law_options(family, states, semi, !(p in d.simple_productions))
        if options != law.options[]
            previous = law.value[]
            law.option_index[] = 1
            law.options[] = Any[options...]
            retained = findfirst(==(previous), options)
            isnothing(retained) || (law.option_index[] = retained)
        end
        read_selection!(nothing)
    end
    on(read_selection!, session, law.value)
    for obs in (zone.value, active_tab, draft, production.value)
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
        point[] = Dict("ticket"=>ticket[], "production"=>last(production.value[]), "zone"=>(c.zone == 0 ? "Across the production" : last(zone.value[])),
            "fate"=>(c.zone == 0 ? "" : last(families[active_tab[]])), "law"=>last(law.value[]),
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
            push!(notes, "The historical simulator runs the Markov end-of-cycle algorithm when the traumatic model is Markov. Setting the traumatic model to Semi-Markov suppresses end-of-cycle emissions.")
        elseif c.family in (:traumatic, :delayed)
            push!(notes, "AmapSimEdit saves separate delayed and traumatic settings. The historical simulator uses the delayed setting to choose the algorithm for both mechanisms.")
        end
        if c.family === :delayed && c.applied_model !== AMAPSim.MarkovModel &&
                get(draft[].branch_states, (c.production, :delayed), 0) in (2, 3)
            states = draft[].branch_states[(c.production, :delayed)] == 2 ? "0 and 1" : "0, 1 and 2"
            push!(notes, "For each state ($states), select Residence trials and Minimum residence time under Production law. Each zone has its own curves.")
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
    visibility = map(session, context, draft) do c, d
        valid = !isnothing(c)
        is_global = valid && c.family === :global
        mechanism = valid && !is_global && !((c.production, c.family) in d.disabled_mechanisms)
        state_model = mechanism && get(d.branch_states, (c.production, c.family), 0) != 1
        zone_active = mechanism && !((c.production, c.zone) in d.disabled_zones)
        (; production=is_global, mechanism, state_model, calibration=is_global || zone_active, inactive_zone=mechanism && !zone_active)
    end
    show_part(key) = map(v -> getproperty(v, key) ? "" : "display:none", session, visibility)
    function open_emission(p, event)
        p in eachindex(draft[].parameters.lateral_productions) || return
        family = any(s -> s.name == event.law, _lateral_rules(:global)) ? :global : _emission_family(event.law)
        selected_production[] = p
        if family === :global
            active_tab[] = 1
        else
            active_tab[] = findfirst(option -> first(option) == family, families)
            zone.option_index[] = event.zone
            cut.option_index[] = 1
        end
        i = findfirst(option -> first(option) == event.law, law.options[])
        if isnothing(i)
            notice[] = "This emission law is fixed by the selected branching mode."
        else
            law.option_index[] = i
        end
        age.value[] = event.age
        position.value[] = event.position
        Bonito.evaljs(session, js"""location.hash = '#ra-productions'; document.getElementById('ra-productions').scrollIntoView()""")
    end
    transition_edit = Observable{Any}(nothing)
    on(session, transition_edit) do request
        edit("Diagram value saved.") do c
            a, r = coords(c)
            (c.production, c.zone, a, r) == Tuple(request[k] for k in ("production","zone","age","position")) ||
                throw(ArgumentError("The selected production or coordinates changed."))
            key = Symbol(request["law"])
            get(draft[].branch_states, (c.production,c.family), 0) == request["states"] &&
                Int(c.applied_model) == request["model"] &&
                any(option -> first(option) === key, law.options[]) ||
                throw(ArgumentError("This transition is unavailable."))
            v = request["value"]
            if endswith(String(key), "_minimum_residence") || endswith(String(key), "_residence_trial_count")
                c.applied_model != AMAPSim.MarkovModel && v isa Real && isfinite(v) && isinteger(v) ||
                    throw(ArgumentError("Enter a whole number for the semi-Markov residence law."))
                endswith(String(key), "_minimum_residence") && v < 0 &&
                    throw(ArgumentError("Minimum residence time must be nonnegative."))
            else
                v isa Real && isfinite(v) && 0 <= v <= 1 || throw(ArgumentError("Enter a probability between 0 and 1."))
            end
            if request["states"] == 3 && key in (:delayed_initial_state_0_probability, :delayed_initial_state_1_probability)
                other = key === :delayed_initial_state_0_probability ? :delayed_initial_state_1_probability : :delayed_initial_state_0_probability
                other_value = AMAPSim.valueat(_lateral_parameter(draft[], c.production, c.zone, other), a-1, r-1)
                v + other_value <= 1 + eps(Float32) || throw(ArgumentError("The initial probabilities of states 0 and 1 must add up to at most 1."))
            end
            field = _lateral_parameter(draft[], c.production, c.zone, key)
            _lateral_set_point(draft[], field.provenance.legacy_index, a, r,
                request["complement"] ? 1-v : v)
        end
    end
    transition_diagram = map(session, context, age.value, position.value) do c, a, r
        isnothing(c) && return DOM.span()
        d = draft[]
        states = get(d.branch_states, (c.production, c.family), 0)
        states in (2,3) || return DOM.span()
        (c.production, c.family) in d.disabled_mechanisms && return DOM.span()
        (c.production, c.zone) in d.disabled_zones && return DOM.span()
        inputs = []
        height = states == 2 ? 190 : 310
        display_probability(v) = string(round(v; sigdigits=4))
        function probability_input(caption, key, complement; attrs...)
            field = _lateral_parameter(d, c.production, c.zone, key)
            valid = _valid_lateral_coord(a) && _valid_lateral_coord(r)
            stored = valid ? AMAPSim.valueat(field, Int(a)-1, Int(r)-1) : NaN
            shown = complement ? 1-stored : stored
            limit = if valid && states == 3 && key in (:delayed_initial_state_0_probability, :delayed_initial_state_1_probability)
                other = key === :delayed_initial_state_0_probability ? :delayed_initial_state_1_probability : :delayed_initial_state_0_probability
                min(1, 1-AMAPSim.valueat(_lateral_parameter(d,c.production,c.zone,other), Int(a)-1, Int(r)-1)+eps(Float32))
            else
                1
            end
            return DOM.input(; type="number", min=0, max=limit, step="any",
                value=valid ? display_probability(shown) : "",
                title=valid ? string(shown) : "", (valid ? (;) : (;disabled=true))...,
                ariaLabel="Probability $caption", attrs...,
                onkeydown=js"""event => {
                    if (event.key === 'Enter' && event.target.reportValidity()) event.target.blur();
                    if (event.key === 'Escape') {event.target.value = event.target.defaultValue; event.target.blur();}
                }""",
                onchange=js"""event => {
                    const el = event.target;
                    if (!el.value || !el.reportValidity()) {el.value = el.defaultValue; return;}
                    if (el.value === el.defaultValue) return;
                    $(transition_edit).notify({production: $(c.production), zone: $(c.zone), age: $a,
                        position: $r, law: $(String(key)), value: el.valueAsNumber,
                        states: $states, model: $(Int(c.applied_model)), complement: $complement});
                }""")
        end
        function edge(caption, key, path, x, y; complement=key === :delayed_state_1_to_0_probability)
            i = findfirst(option -> first(option) === key, law.options[])
            isnothing(i) && return SVG.g()
            push!(inputs, probability_input(caption,key,complement; class="ra-edge-value",
                style="left:$(100*x/460)%;top:$(100*y/height)%"))
            SVG.g(SVG.title(caption), SVG.path(; d=path, var"data-part"="edge-hit"),
                SVG.path(; d=path, var"data-part"="edge-line"); role="button", tabindex="0", ariaLabel=caption,
                ariaPressed=c.spec.name === key, var"data-part"="state-edge",
                onclick=js"() => $(law.option_index).notify($i)",
                onkeydown=js"event => { if (['Enter',' '].includes(event.key)) {event.preventDefault(); $(law.option_index).notify($i)} }")
        end
        initial_key = c.family === :delayed ? :delayed_initial_state_1_probability : Symbol(c.family, :_initial_probability)
        initial_fields = []
        for n in 0:states-1
            if n == 2
                valid = _valid_lateral_coord(a) && _valid_lateral_coord(r)
                remaining = if valid
                    p0, p1 = (AMAPSim.valueat(_lateral_parameter(d,c.production,c.zone,k), Int(a)-1, Int(r)-1)
                        for k in (:delayed_initial_state_0_probability,initial_key))
                    max(0,1-p0-p1)
                else
                    nothing
                end
                push!(initial_fields, _field("State 2 (remainder)", DOM.output(valid ? display_probability(remaining) : "–";
                    title=valid ? string(remaining) : "", ariaLabel="Remaining initial probability")))
            else
                key = states == 3 && n == 0 ? :delayed_initial_state_0_probability : initial_key
                push!(initial_fields, _field("State $n", probability_input("Initial state $n", key, states == 2 && n == 0)))
            end
        end
        initial_row = DOM.fieldset(DOM.legend("Initial state probabilities"), initial_fields...; class="ra-initial-row")
        semi = c.applied_model != AMAPSim.MarkovModel
        residence_fields = []
        function state(n, name, x, y)
            prefix = c.family === :delayed ? "delayed_state_$n" :
                string(c.family, n == 0 ? "_unbranched" : "_branched")
            minimum_key = Symbol(prefix, "_minimum_residence")
            trials_key = Symbol(prefix, "_residence_trial_count")
            idx = findfirst(opt -> first(opt) === minimum_key, law.options[])
            selected = c.spec.name in (minimum_key, trials_key)
            attrs = if semi && !isnothing(idx)
                if selected && _valid_lateral_coord(a) && _valid_lateral_coord(r)
                    fields = map(((minimum_key,"Minimum residence time"), (trials_key,"Residence trials"))) do (key,label)
                        field = _lateral_parameter(d,c.production,c.zone,key)
                        v = AMAPSim.valueat(field, Int(a)-1, Int(r)-1)
                        _field(label, DOM.input(; type="number", step=1, value=string(v), required=true,
                            (key === minimum_key ? (; min=0) : (;))..., ariaLabel=label,
                            onkeydown=js"event => { if(event.key === 'Enter' && event.target.reportValidity()) event.target.blur(); }",
                            onchange=js"""event => {
                                const el = event.target;
                                if (!el.reportValidity()) {el.value = el.defaultValue; return;}
                                $(transition_edit).notify({production: $(c.production), zone: $(c.zone), age: $a,
                                    position: $r, law: $(String(key)), value: el.valueAsNumber,
                                    states: $states, model: $(Int(c.applied_model)), complement: false});
                            }"""))
                    end
                    push!(residence_fields, DOM.fieldset(DOM.legend("Residence · state $n · $name"),
                        fields...; class="ra-tools"))
                end
                (;role="button", tabindex="0", ariaLabel="Edit residence for state $n", ariaPressed=selected,
                    onclick=js"() => $(law.option_index).notify($idx)",
                    onkeydown=js"event => { if (['Enter',' '].includes(event.key)) {event.preventDefault(); $(law.option_index).notify($idx)} }")
            else
                (;)
            end
            SVG.g(SVG.rect(; x=x-65, y=y-23, width=130, height=46, rx=23),
                SVG.text("State $n"; x, y=y-4, var"data-part"="state-number"),
                SVG.text(name; x, y=y+13); var"data-part"="state", attrs...)
        end
        # The clockwise cycle and outer loops follow markov3 in AmapSimEdit.
        keys = (:delayed_state_0_to_1_probability, :delayed_state_1_to_0_probability,
            :delayed_state_2_to_0_probability)
        tips = SVG.defs(SVG.marker(SVG.path(; d="M0 0 L8 4 L0 8 Z", fill="context-stroke");
                id="ra-state-tip", viewBox="0 0 8 8", refX=7, refY=4, markerWidth=4, markerHeight=4, orient="auto"))
        production_name = d.parameters.lateral_productions[c.production].name
        transition_heading = DOM.h4(semi ? "State transitions and residence times" : "State transition probabilities")
        if states == 2
            stay = c.family === :delayed ? (:delayed_state_0_stay_probability, :delayed_state_1_stay_probability) :
                (Symbol(c.family, :_unbranched_state_probability), Symbol(c.family, :_branched_state_probability))
            paths = ("M151 83 Q230 24 308 83", "M308 111 Q230 179 151 111")
            crossing(i, caption, y) = semi ? SVG.path(; d=paths[i], var"data-part"="edge-line", color="#527060") :
                edge(caption, stay[i], paths[i], 230, y; complement=true)
            diagram = SVG.svg(tips, state(0,"No emission",92,96), state(1,"Emission",368,96),
                crossing(1,"0 → 1",54), crossing(2,"1 → 0",145),
                edge(semi ? "Residence in 0" : "↺ Stay in 0", stay[1], "M61 74 C9 3 133 0 111 71", 74,25),
                edge(semi ? "Residence in 1" : "↺ Stay in 1", stay[2], "M348 72 C328 0 449 4 399 73",386,25);
                viewBox="0 0 460 190", var"data-part"="state-cycle")
            return DOM.section(DOM.h3("Two-state branching · $production_name"), initial_row, transition_heading,
                DOM.p(semi ? "The states alternate when residence ends. Select a state to edit its residence time and trials. Edit its probability on the loop." :
                    "Edit a loop to change the probability of staying. The outgoing arrow takes the remaining probability."),
                DOM.div(diagram, inputs...; class="ra-editable-cycle"), residence_fields...; ariaLabel="Two-state transition diagram")
        end
        diagram = SVG.svg(tips,
            state(0, "No emission", 92, 96), state(1, "Type 1 emission", 368, 96),
            state(2, "Type 2 emission", 230, 219),
            edge("0 → 1", keys[1], "M151 83 Q230 24 308 83", 230, 54),
            edge("1 → 2", keys[2], "M363 121 Q359 180 292 211", 344, 170),
            edge("2 → 0", keys[3], "M168 212 Q103 182 95 122", 118, 170),
            edge("↺ Stay in 0", :delayed_state_0_stay_probability, "M61 74 C9 3 133 0 111 71", 74, 25),
            edge("↺ Stay in 1", :delayed_state_1_stay_probability, "M348 72 C328 0 449 4 399 73", 386, 25),
            edge("↺ Stay in 2", :delayed_state_2_stay_probability, "M254 243 C289 306 171 306 205 243", 230, 288);
            viewBox="0 0 460 310", var"data-part"="state-cycle", ariaLabel="Delayed branching state diagram")
        middle_law = _lateral_parameter(d, c.production, c.zone, keys[2])
        middle = if _valid_lateral_coord(a) && _valid_lateral_coord(r)
            stored = AMAPSim.valueat(middle_law, Int(a)-1, Int(r)-1)
            "At this age and position, AmapSimEdit displays 1 → 2 = $(round(1-stored; sigdigits=6))."
        else
            ""
        end
        DOM.section(DOM.h3("Three-state delayed branching · $production_name"), initial_row, transition_heading,
            DOM.p(semi ? "Select a state to edit its residence time and trials, or an arrow to open its law." : "Edit a probability on the diagram. Press Enter or leave the field to save. Select an arrow to open its law."),
            DOM.div(diagram, inputs...; class="ra-editable-cycle"), residence_fields...,
            DOM.small("$middle Select 1 → 2 to edit its complementary FPA law, 1 → 0.");
            ariaLabel="Three-state transition diagram")
    end
    panel = DOM.section(DOM.h2("Lateral productions"),
        DOM.details(DOM.summary("Add a lateral production"),
            DOM.div(_field("Production name to add", new_name), add; class="ra-tools")),
        DOM.div(_field("Lateral production", production); class="ra-tools"),
        DOM.div(tabs...; role="tablist", ariaLabel="Production settings and branching mechanisms", class="ra-fate-tabs", style=controls_style,
            onkeydown=js"""event => {
                const tabs = Array.from(event.currentTarget.children);
                const i = tabs.indexOf(event.target);
                const next = {ArrowRight: (i+1) % tabs.length, ArrowLeft: (i+tabs.length-1) % tabs.length,
                    Home: 0, End: tabs.length-1}[event.key];
                if (i < 0 || next === undefined) return;
                event.preventDefault();
                tabs[next].focus();
                tabs[next].click();
            }"""),
        tab_settings,
        DOM.div(DOM.div(model; style="display:none"), model_choices, set_model, DOM.p(mode_note); style=show_part(:state_model)),
        DOM.div(_field("Bearer zone", zone); style=show_part(:mechanism)),
        DOM.p("This bearer zone is off in Production settings."; style=show_part(:inactive_zone)),
        transition_diagram, DOM.p(bearer; style=show_part(:calibration)),
        DOM.div(
        DOM.details(DOM.summary("Role in structure–function models"),
            DOM.div(_field("Botanical role for PlantSimEngine", role), set_role; class="ra-tools"),
            DOM.p("Save the project to pass this role to a functional model. The FPA stores the growth laws.");
            style=controls_style),
        DOM.details(DOM.summary("Duplicate production"),
            DOM.p("The copy inherits the laws of both zones. Both the copy and the original participate in the simulation."),
            DOM.div(_field("New production name", copy_name), duplicate; class="ra-tools"); style=controls_style),
        delete_form; style=show_part(:production)), DOM.div(notice; role="status"),
        DOM.div(DOM.div(
            _field("Production law", law),
            DOM.div(_field("Bearer physiological age", age),
                DOM.div(_field("Position on the bearer", position); style=surface_style),
                _field("Lateral law value", value); class="ra-tools"),
            DOM.div(apply, remove, DOM.div(remove_age; style=surface_style); class="ra-tools"),
            DOM.div(_field("Interpolation between ages", outer), outer_apply; class="ra-tools"),
            DOM.div(DOM.div(_field("Interpolation between positions", inner), inner_apply; class="ra-tools"); style=surface_style)),
            DOM.div(DOM.div(_field("Slice direction", cut); style=surface_style),
                DOM.div(figure; class="ra-curve"),
                DOM.p("Green dots mark the FPA control points. The diamond shows the value at the selected coordinate."),
                knots); class="ra-lateral-grid", style=show_part(:calibration));
        class="ra-panel")
    return panel, open_emission
end
