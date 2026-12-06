const _AXIS_SURFACES = [
    94 => "Internode length multiplier",
    95 => "Internode diameter multiplier",
    122 => "Bud survival probability",
]

function _axis_surface_state(surface, age, position)
    a = isfinite(age) && 1 <= age < typemax(Int) ? age : nothing
    r = isfinite(position) && 1 <= position < typemax(Int) ? position : nothing
    valid = !isnothing(a) && !isnothing(r)
    level = isnothing(a) ? nothing : findfirst(==(a - 1), surface.physiological_ages)
    row = isnothing(level) ? nothing : surface.curves[level]
    hits = isnothing(row) || isnothing(r) ? 0 : length(searchsorted(row.positions, r - 1))
    value = valid ? AMAPSim.valueat(surface, a-1, r-1) / surface.provenance.conversion : nothing
    return (; age=a, position=r, value, hits, editable=valid && isinteger(a) && isinteger(r) && hits <= 1,
        rows=length(surface.curves), points=isnothing(row) ? 0 : length(row.positions),
        outer=Int(surface.interpolation), inner=isnothing(row) ? nothing : Int(row.interpolation))
end

function _axis_surface_edit(draft, index, state, action, value, mode)
    law = AMAPSim.parameter_by_legacy_index(draft.parameters, index)
    action == "outer" && return _set_law_interpolation(draft, law, nothing, Int(mode))
    if action == "inner" || action == "slice"
        isnothing(state.inner) && throw(ArgumentError("Select an age with a stored slice."))
        age = Int(state.age)
        action == "slice" && return _surface_drop_age(draft, law, age)
        return _set_law_interpolation(draft, law, age, Int(mode))
    end
    state.editable || throw(ArgumentError("Choose unambiguous whole-number FPA coordinates to edit a point."))
    a, r = Int(state.age), Int(state.position)
    action == "remove" && return _surface_drop_point(draft, law, a, r)
    action == "point" || throw(ArgumentError("Unknown axis surface edit."))
    value isa Real && isfinite(value) && value >= 0 ||
        throw(ArgumentError("Enter a finite, nonnegative value."))
    index == 122 && value > 1 && throw(ArgumentError("Survival probability must be between 0 and 1."))
    return _surface_set_point(draft, law, a, r, value)
end

function _axis_position_description(draft, index, age)
    isfinite(age) && 1 <= age < typemax(Int) || return ""
    top = draft.parameters.axis.topology
    at_age(law) = trunc(BigInt, AMAPSim.valueat(law, age - 1))
    item = iszero(at_age(top.topology_counting_base)) ? "developmental tests" : "internodes"
    unit = at_age(top.topology_counting_unit)
    scope = unit == 0 ? "growth unit" : unit == 1 ? "growth cycle" : "axis"
    from_tip = index != 122 && !iszero(at_age(draft.parameters.axis.geometry.geometry_counting_direction))
    start = from_tip ? "tip" : "base"
    return "At this age, position counts $item from the $start of the $scope. Counting starts at 1."
end

function _axis_surface_panel(session, draft, error)
    choice = Dropdown(_AXIS_SURFACES; option_to_string=last, ariaLabel="Axis surface")
    age = NumberInput(1.0; min=1, step="any", ariaLabel="Surface physiological age")
    rank = NumberInput(1.0; min=1, step="any", ariaLabel="Surface position")
    cut = Dropdown([:position => "By position at a fixed age", :age => "By age at a fixed position"];
        option_to_string=last, ariaLabel="Axis slice direction")
    parameter = map((d, selection) -> d.parameters.legacy[first(selection)], session, draft, choice.value)
    position_note = map((d, selection, a) -> _axis_position_description(d, first(selection), a),
        session, draft, choice.value, age.value)
    rule_help = map(session, choice.value) do selection
        index = first(selection)
        index == 122 && return "Probability that the bud survives at this position, from 0 to 1."
        dim = index == 94 ? "length" : "diameter"
        return "Scales the internode $dim set at axis initiation. The multiplier depends on the current growth unit's physiological age and the organ's position. A value of 1 leaves the initial $dim unchanged before maturation."
    end

    revision = Ref(0)
    # A missing age slice has no inner mode. Keep both that state and a stored
    # slice representable when the selection changes.
    state = Observable{Any}(nothing)
    map!(session, state, parameter, age.value, rank.value) do law, a, r
        revision[] += 1
        (; _axis_surface_state(law, a, r)..., index=law.provenance.legacy_index, revision=revision[])
    end
    notice = Observable("")
    on(_ -> (notice[] = ""), session, state)
    commit = Observable{Any}(nothing)
    on(session, commit) do request
        _guard(error) do
            s = state[]
            request["revision"] == s.revision || throw(ArgumentError("The selection changed. Check the displayed point."))
            next = _axis_surface_edit(draft[], s.index, s, request["action"], request["value"], request["mode"])
            next === draft[] || (draft[] = next)
            notice[] = "Axis surface saved in the current model."
        end
        isempty(error[]) || (notice[] = error[])
    end
    wire = map(s -> Dict{String,Any}(string(k)=>v for (k,v) in pairs(s)), session, state)
    value = DOM.input(; type="number", min=0, step="any", autocomplete="off", ariaLabel="Surface value")
    mode(label) = DOM.select(DOM.option("Step"), DOM.option("Linear"), DOM.option("Legacy linear (2)"); ariaLabel=label)
    outer, inner = mode("Surface age interpolation"), mode("Surface position interpolation")
    button(action, label; attrs...) = DOM.button(label; type="button", name=action, disabled=true, attrs...)
    fields = DOM.div(
        DOM.div(_field("Physiological age (FPA)", age), _field("Position (FPA)", rank), _field("Value", value); class="ra-tools"),
        DOM.div(button("point", "Update point"; class="ra-primary"), button("remove", "Delete point"),
            button("slice", "Delete age slice"); class="ra-tools"),
        DOM.p(; class="ra-surface-selection"),
        DOM.div(_field("Between ages", outer), button("outer", "Apply age interpolation"); class="ra-tools"),
        DOM.div(_field("Between positions at this age", inner), button("inner", "Apply position interpolation"); class="ra-tools"),
        DOM.p(notice; role="status"))
    Bonito.onload(session, fields, js"""el => {
        const panel = el.closest('section');
        const by = label => panel.querySelector('[aria-label="'+label+'"]');
        const law = by('Axis surface'), age = by('Surface physiological age'), pos = by('Surface position');
        const value = by('Surface value'), outer = by('Surface age interpolation'), inner = by('Surface position interpolation');
        const buttons = Array.from(el.querySelectorAll('button[name]'));
        const description = el.querySelector('.ra-surface-selection');
        const indices = $([first(o) for o in _AXIS_SURFACES]);
        const key = () => JSON.stringify([indices[law.selectedIndex], age.valueAsNumber, pos.valueAsNumber]);
        let current = null, lastKey = null;
        const dirty = new Map();
        const refresh = () => {
            const live = key(), s = current;
            const ready = s && live === JSON.stringify([s.index, s.age, s.position]);
            for (const [field, written] of dirty) if (written !== live) dirty.delete(field);
            if (ready) {
                if (!dirty.has(value)) value.value = s.value ?? '';
                if (!dirty.has(outer)) outer.selectedIndex = s.outer;
                if (!dirty.has(inner)) inner.selectedIndex = s.inner ?? -1;
                if (s.index === 122) value.max = 1; else value.removeAttribute('max');
            }
            inner.disabled = !(ready && s.inner != null);
            for (const b of buttons) {
                let enabled = ready;
                if (b.name === 'point') {
                    enabled = ready && s.editable && Number.isFinite(value.valueAsNumber) && value.validity.valid;
                    // A change on blur may run between pointerdown and pointerup.
                    // Replacing an unchanged text node there cancels WebKit's click.
                    const caption = ready && s.hits === 0 ? 'Add point' : 'Update point';
                    if (b.textContent !== caption) b.textContent = caption;
                } else if (b.name === 'remove') enabled = ready && s.editable && s.hits === 1 && s.points > 1;
                else if (b.name === 'slice') enabled = ready && s.inner != null && s.rows > 1;
                else if (b.name === 'inner') enabled = !inner.disabled;
                if (b.disabled !== !enabled) b.disabled = !enabled;
            }
            description.textContent = !ready ? 'Reading coordinates…' :
                !s.editable ? 'Choose whole-number coordinates with a unique position to edit a point.' :
                s.inner == null ? 'Adding a point creates an age slice with a constant value across positions.' :
                s.hits ? 'Stored control point.' : 'Value evaluated between or beyond the stored control points.';
        };
        panel.addEventListener('input', event => {
            if ([value,outer,inner].includes(event.target)) dirty.set(event.target, key());
            refresh();
        });
        panel.addEventListener('change', refresh);
        buttons.forEach(b => b.addEventListener('click', () => {
            refresh(); if (b.disabled) return;
            dirty.clear();
            $(commit).notify({revision: current.revision, action: b.name,
                value: Number.isFinite(value.valueAsNumber) ? value.valueAsNumber : null,
                mode: b.name === 'inner' ? inner.selectedIndex : outer.selectedIndex});
        }));
        const receive = next => {
            const nextKey = JSON.stringify([next.index,next.age,next.position]);
            if (lastKey === nextKey) dirty.clear();
            lastKey = nextKey; current = next; refresh(); requestAnimationFrame(refresh);
        };
        $(wire).on(receive); receive($(wire).value);
        const afterWidgetUpdate = () => requestAnimationFrame(refresh);
        $(choice.option_index).on(afterWidgetUpdate); $(age.value).on(afterWidgetUpdate); $(rank.value).on(afterWidgetUpdate);
    }""")

    knots = map(session, parameter, age.value) do law, a
        i = findfirst(==(a-1), law.physiological_ages)
        positions = isnothing(i) ? DOM.div() : DOM.div(DOM.strong("Stored positions at this age"),
            DOM.div(_knot_buttons(law.curves[i].positions, rank)...; class="ra-knots"))
        DOM.div(DOM.strong("Ages with stored slices"), DOM.div(_knot_buttons(law.physiological_ages, age)...; class="ra-knots"), positions)
    end
    plot_data = map((p, a, r, c) -> _slice_plot_data(p, a, r, first(c)), session, parameter, age.value, rank.value, cut.value)
    xlabel = map(c -> first(c) === :position ? "Position (FPA)" : "Physiological age (FPA)", session, cut.value)
    ylabel = map(c -> first(c) == 122 ? "Survival probability" : "Multiplier", session, choice.value)
    fig, axis = _slice_figure(session, plot_data, xlabel, ylabel)
    Makie.register_interaction!(axis, :select_surface_coordinate) do event::Makie.MouseEvent, ax
        event.type == Makie.MouseEventTypes.leftclick || return Makie.Consume(false)
        coordinate = _axis_picked_age(ax, event, plot_data[].knots)
        widget = first(cut.value[]) === :position ? rank : age
        isnothing(coordinate) || (widget.value[] = Float64(coordinate))
        return Makie.Consume(true)
    end
    panel = DOM.section(DOM.h2("Axis surfaces"), _field("Axis surface", choice), DOM.p(rule_help),
        DOM.div(DOM.div(DOM.p(position_note), fields),
            DOM.div(_field("Slice direction", cut), DOM.div(fig; class="ra-curve"),
                DOM.p("Green dots mark stored points. The diamond marks the selected coordinates. Click the plot to select a position or age."), knots);
            class="ra-lateral-grid"); class="ra-panel", id="ra-axis-surfaces")
    function open_surface(index, a, r=1)
        i = findfirst(option -> first(option) == index, _AXIS_SURFACES)
        isnothing(i) && throw(ArgumentError("Unknown axis surface $index."))
        choice.option_index[] = i
        age.value[] = Float64(a)
        rank.value[] = Float64(r)
        Bonito.evaljs(session, js"""location.hash = '#ra-axis-surfaces'; document.getElementById('ra-axis-surfaces').scrollIntoView()""")
    end
    return panel, open_surface
end
