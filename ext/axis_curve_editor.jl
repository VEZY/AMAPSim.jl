function _axis_plot_data(d, rule)
    curve = d.parameters.legacy[rule.index]
    knots = Makie.Point2d.(curve.positions .+ 1, curve.source_values)
    line = Makie.Point2d[]
    for (i, p) in pairs(knots)
        if i > 1 && curve.interpolation == AMAPSim.PreviousStep
            push!(line, Makie.Point2d(p[1], knots[i-1][2]))
        end
        push!(line, p)
    end
    return (; line, knots)
end

# Hit testing uses screen distance so the same marker is selectable after
# zooming, panning or resizing. Return the original FPA age of the closest knot.
function _axis_picked_age(axis, event, knots)
    best, limit = nothing, 9.0^2
    for p in knots
        pixel = Makie.project(axis.scene, p)
        distance = sum(abs2, (pixel[1] - event.px[1], pixel[2] - event.px[2]))
        if distance < limit
            best, limit = p[1], distance
        end
    end
    !isnothing(best) && return best
    x = event.data[1]
    return isfinite(x) && x < typemax(Int) ? max(1.0, round(x)) : nothing
end

function _curve_plot(session, draft, rule, age)
    data = map(_axis_plot_data, session, draft, rule)
    knots = map(d -> d.knots, session, data)
    figure = Makie.Figure(size=(510, 260))
    axis = Makie.Axis(figure[1, 1]; xlabel="Physiological age (FPA)", ylabel=map(rule_unit, session, rule))
    line = map(d -> d.line, session, data)
    Makie.lines!(axis, line; color=:seagreen, linewidth=2)
    Makie.scatter!(axis, knots; markersize=10, color=:darkgreen)
    selection = map(session, draft, rule, age) do d, r, a
        isfinite(a) && 1 <= a < typemax(Int) || return Makie.Point2d[]
        curve = d.parameters.legacy[r.index]
        v = AMAPSim.valueat(curve, a - 1) / curve.provenance.conversion
        return [Makie.Point2d(a, v)]
    end
    Makie.scatter!(axis, selection; marker=:circle, color=:transparent, strokecolor=:darkorange2,
        strokewidth=3, markersize=17, xautolimits=false, yautolimits=false)
    on(_ -> Makie.autolimits!(axis), session, line)
    Makie.register_interaction!(axis, :select_curve_point) do event::Makie.MouseEvent, ax
        event.type == Makie.MouseEventTypes.leftclick || return Makie.Consume(false)
        next = _axis_picked_age(ax, event, knots[])
        isnothing(next) || (age[] = next)
        return Makie.Consume(true)
    end
    return figure
end

function _axis_point_state(d, spec, a, rule_position, revision)
    c = d.parameters.legacy[spec.index]
    valid = isfinite(a) && 1 <= a < typemax(Int)
    integer_age = valid && isinteger(a)
    hits = integer_age ? length(searchsorted(c.positions, a - 1)) : 0
    v = valid ? AMAPSim.valueat(c, a - 1) / c.provenance.conversion : nothing
    label = integer_age ? get(d.labels, Int(a), "") : ""
    archived = !isnothing(d.semi_markov_backup) && 97 <= spec.index <= 110
    return (; revision, index=spec.index, rule_position, archived, age=valid ? a : nothing,
        value=v, label, mode=Int(c.interpolation), hits, integer_age, count=length(c.positions))
end

function _axis_curve_controls(session, draft, rule, choice, age)
    errors = Observable("")
    commit = Observable{Any}(nothing)
    state = Observable{Any}(nothing)
    revision = Ref(0)
    function refresh!(_)
        errors[] = ""
        revision[] += 1
        state[] = _axis_point_state(draft[], rule[], age.value[], choice.option_index[], revision[])
    end
    document_revision = Ref(0)
    on(session, draft) do _
        document_revision[] += 1
        refresh!(nothing)
    end
    for obs in (rule, age.value)
        on(refresh!, session, obs)
    end
    refresh!(nothing)
    client_state = map(session, state) do s
        Dict("document" => document_revision[], (string(k) => v for (k,v) in pairs(s))...)
    end
    on(session, commit) do request
        _guard(errors) do
            current = state[]
            request["revision"] == current.revision || throw(ArgumentError("The selection changed. Check the displayed point and try again."))
            action = request["action"]
            if current.archived && action != "label"
                throw(ArgumentError("Apply Semi-Markov under Bud metamorphosis to edit the saved calibration."))
            end
            if action == "interpolate"
                next = _axis_set_interpolation(draft[], current.index, Int(request["mode"]))
            else
                current.integer_age || throw(ArgumentError("Choose a positive whole-number FPA age to edit a control point or its label."))
                coord = Int(current.age)
                next = if action == "point"
                    v = request["value"]
                    if rule[].domain === :probability && !(0 <= v <= 1)
                        throw(ArgumentError("Enter a probability between 0 and 1. For 20%, enter 0.2."))
                    end
                    _axis_set_point(draft[], current.index, coord, v)
                elseif action == "remove"
                    _axis_drop_point(draft[], current.index, coord)
                elseif action == "label"
                    _axis_set_label(draft[], coord, request["label"])
                else
                    throw(ArgumentError("Unknown curve edit."))
                end
            end
            next === draft[] ? refresh!(nothing) : (draft[] = next)
        end
    end
    value = DOM.input(; type="number", step="any", ariaLabel="Point value", autocomplete="off")
    label = DOM.input(; type="text", ariaLabel="Age label", autocomplete="off")
    mode = DOM.select(DOM.option("Step"), DOM.option("Linear"), DOM.option("Legacy linear (2)"); ariaLabel="Interpolation")
    button(action, caption; attrs...) = DOM.button(caption; type="button", name=action, disabled=true, attrs...)
    # The age is shared by the graph, table, picked 3-D segments and other
    # panels. Commit the actual browser input only after Julia acknowledges the
    # corresponding curve and age. Preserve text entered while that reply travels.
    archive_help = DOM.p("This curve shows the active simple calibration. To edit the saved advanced curve, apply Semi-Markov under ",
        DOM.a("Bud metamorphosis"; href="#ra-metamorphosis"), ".";
        style=map(s -> s.archived ? "" : "display:none", session, state))
    feedback = map(s -> isempty(s) ? DOM.span() : DOM.div(s; class="ra-error"), session, errors)
    fields = DOM.div(DOM.p(; class="ra-axis-selection", role="status"), archive_help,
        DOM.div(_field("Physiological age", age), _field("Point value", value),
            button("point", "Update point"; class="ra-primary"), button("remove", "Delete point"); class="ra-tools"),
        DOM.div(feedback; role="alert"),
        DOM.div(_field("Interpolation", mode), button("interpolate", "Apply interpolation"); class="ra-tools"),
        DOM.div(_field("Age label", label), button("label", "Save age label"); class="ra-tools"))
    Bonito.onload(session, fields, js"""el => {
        const panel = el.closest('section');
        const by = label => panel.querySelector('[aria-label="'+label+'"]');
        const age = by('Physiological age'), choice = by('Curve');
        const value = by('Point value'), label = by('Age label'), mode = by('Interpolation');
        const status = el.querySelector('[role=status]');
        const buttons = Array.from(el.querySelectorAll('button[name]'));
        let current = null, sent = null;
        const dirty = new Map();
        const liveKey = () => JSON.stringify([choice.selectedIndex + 1, Number.isFinite(age.valueAsNumber) ? age.valueAsNumber : null]);
        const refresh = () => {
            const key = liveKey(), ready = current && key === JSON.stringify([current.rule_position, current.age]);
            for (const [field, written] of dirty) if (written !== key) dirty.delete(field);
            if (ready) {
                if (!dirty.has(value)) value.value = current.value ?? '';
                if (!dirty.has(label)) label.value = current.label;
                if (!dirty.has(mode)) mode.selectedIndex = current.mode;
            }
            for (const b of buttons) {
                const action = b.name;
                let enabled = ready;
                if (action === 'point') {
                    enabled = ready && current.integer_age && current.hits <= 1 && Number.isFinite(value.valueAsNumber);
                    const caption = ready && current.hits === 0 ? 'Add point' : 'Update point';
                    if (b.textContent !== caption) b.textContent = caption;
                } else if (action === 'remove') {
                    enabled = ready && current.hits === 1 && current.count > 1;
                    b.title = ready && current.hits === 1 && current.count === 1 ? 'A curve needs at least one control point.' : '';
                } else if (action === 'label') enabled = ready && current.integer_age;
                if (current?.archived && action !== 'label') enabled = false;
                if (b.disabled !== !enabled) b.disabled = !enabled;
            }
            const description = !ready ? 'Reading the selected age…' : !current.integer_age ? 'Choose a positive whole-number age to edit a control point.' :
                current.hits > 1 ? 'Several source points share this FPA age. Choose an unambiguous point.' :
                current.hits === 1 ? 'Control point selected at age '+current.age+(current.count === 1 ? ' · Last point on this curve.' : '.') :
                'Age '+current.age+' · Interpolated or extended value. Add a point to set its value at this age.';
            if (status.textContent !== description) status.textContent = description;
        };
        const receive = next => {
            if ((current && current.document !== next.document) || (sent !== null && next.revision !== sent)) {
                dirty.clear(); sent = null;
            }
            current = next; refresh(); requestAnimationFrame(refresh);
        };
        // A graph or table selection updates these widgets from Julia. Their
        // DOM updates can arrive after the new point, without an input event.
        const afterWidgetUpdate = () => requestAnimationFrame(refresh);
        $(age.value).on(afterWidgetUpdate);
        $(choice.option_index).on(afterWidgetUpdate);
        panel.addEventListener('input', event => {
            if ([value,label,mode].includes(event.target)) dirty.set(event.target, liveKey());
            refresh();
        });
        panel.addEventListener('change', refresh);
        buttons.forEach(b => b.addEventListener('click', () => {
            refresh(); if (b.disabled) return;
            sent = current.revision;
            $(commit).notify({revision: current.revision, action: b.name,
                value: Number.isFinite(value.valueAsNumber) ? value.valueAsNumber : null,
                mode: mode.selectedIndex, label: label.value});
        }));
        $(client_state).on(receive); receive($(client_state).value);
    }""")
    return fields
end
