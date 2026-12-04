_meta_option(label, value, selected) =
    DOM.option(label; value, (selected ? (; selected=true) : (;))...)

function _meta_number(label, name, value; accessible=label, bounds...)
    return _field(label, DOM.input(; type="number", name, value, step="any", required=true,
        ariaLabel=accessible, bounds...))
end

function _meta_curve(jump, age, index, label)
    DOM.button(label; type="button",
        onclick=js"() => $(jump).notify({curve: $index, age: $age})")
end

function _meta_mode_form(mode, revision, submit)
    selector = DOM.select(_meta_option("Simple", "simple", mode === :simple),
        _meta_option("Semi-Markov", "semi_markov", mode === :semi_markov);
        name="mode", ariaLabel="Metamorphosis mode")
    return DOM.form(_field("Metamorphosis mode", selector), DOM.button("Apply mode"; type="submit");
        class="ra-tools", onsubmit=js"""event => {
            event.preventDefault();
            $(submit).notify({action: 'switch', revision: $revision, mode: event.currentTarget.elements.mode.value});
        }""")
end

function _simple_metamorphosis_form(d, age, revision, submit, jump)
    probability = _growth_value(d, 19, age)
    increment = _growth_value(d, 124, age)
    fmt(x) = string(round(x; sigdigits=8))
    function arrival(a)
        name = isinteger(a) && a < typemax(Int) ? get(d.labels, Int(a), "") : ""
        return "Age after a change: " * fmt(a) * (isempty(name) ? "" : " · $name")
    end
    labels = Dict(string(k)=>v for (k,v) in d.labels)
    return DOM.form(
        DOM.p("Choose how often the bud advances and how far it moves along the reference axis."),
        DOM.div(_meta_number("Probability of changing age", "probability", probability; min=0, max=1),
            _meta_number("Age increment", "increment", increment; min=0, max=1000); class="ra-tools"),
        DOM.output(arrival(age + increment); name="arrival", ariaLive="polite"),
        DOM.div(DOM.button("Save simple settings"; type="submit", class="ra-primary"),
            _meta_curve(jump, age, 19, "Open probability curve"),
            _meta_curve(jump, age, 124, "Open increment curve"); class="ra-tools");
        oninput=js"""event => {
            const fields = event.currentTarget.elements;
            const increment = fields.increment.valueAsNumber;
            const target = $age + increment;
            const label = $(labels)[String(target)];
            fields.arrival.value = Number.isFinite(target) && fields.increment.validity.valid
                ? 'Age after a change: ' + Number(target.toPrecision(8)) + (label ? ' · ' + label : '') : '';
        }""", onsubmit=js"""event => {
            event.preventDefault();
            const fields = event.currentTarget.elements;
            $(submit).notify({action: 'simple', revision: $revision, age: $age,
                probability: fields.probability.valueAsNumber, increment: fields.increment.valueAsNumber});
        }""")
end

function _meta_destination(d, age, i, count, total, jump)
    weight_index = 98 + 2i
    weight = _growth_value(d, weight_index, age)
    signed_jump = _growth_value(d, weight_index + 1, age)
    kind = DOM.select(_meta_option("Age increment", "increment", signed_jump >= 0),
        _meta_option("Absolute age", "absolute", signed_jump < 0);
        name="kind$i", ariaLabel="Target type $i")
    arrival = AMAPSim._vigor_destination(age - 1, signed_jump) + 1
    name = isinteger(arrival) && arrival < typemax(Int) ? get(d.labels, Int(arrival), "") : ""
    share = total > 0 ? string(round(100weight/total; sigdigits=6), "%") : "—"
    preview = "$share · Arrival age: $(round(arrival; sigdigits=8))" * (isempty(name) ? "" : " · $name")
    visible = i <= count
    attrs = visible ? (;) : (; hidden=true, disabled=true)
    return DOM.fieldset(DOM.legend("Destination $i"),
        DOM.div(_meta_number("Weight", "weight$i", weight; accessible="Weight $i", min=0),
            _field("Target type", kind),
            _meta_number(signed_jump < 0 ? "Absolute FPA age" : "Age increment", "target$i",
                abs(signed_jump); accessible="Target age or increment $i", min=0, max=9999);
            class="ra-tools"),
        DOM.output(preview; name="preview$i", ariaLive="polite"),
        DOM.div(_meta_curve(jump, age, weight_index, "Open weight curve"),
            _meta_curve(jump, age, weight_index + 1, "Open target curve"); class="ra-tools");
        class="ra-meta-destination", attrs...)
end

function _semi_markov_form(d, age, revision, submit, jump)
    n = trunc(Int, _growth_value(d, 99, age))
    1 <= n <= 5 || return DOM.div(DOM.p("The FPA destination count at this age must be between 1 and 5."),
        _meta_curve(jump, age, 99, "Open destination count curve"))
    total = sum(i -> _growth_value(d, 98 + 2i, age), 1:n)
    selector = DOM.select((_meta_option(string(i), i, i == n) for i in 1:5)...;
        name="count", ariaLabel="Number of destinations")
    labels = Dict(string(k)=>v for (k,v) in d.labels)
    return DOM.form(DOM.h3("Residence at this age"),
        DOM.p("Residence is measured in growth units. With positive trials, the model counts successes. With negative trials, it counts failures before reaching the required number of successes. It then adds the shift."),
        DOM.div(_meta_number("Residence trials", "trials", _growth_value(d, 97, age); min=-999, max=999),
            _meta_number("Residence probability", "probability", _growth_value(d, 98, age); min=0, max=1),
            _meta_number("Residence shift", "shift", _growth_value(d, 110, age); min=-9999, max=9999); class="ra-tools"),
        DOM.div(_meta_curve(jump, age, 97, "Open trial count curve"),
            _meta_curve(jump, age, 98, "Open residence probability curve"),
            _meta_curve(jump, age, 110, "Open shift curve"); class="ra-tools"),
        DOM.h3("Destinations after residence"),
        DOM.p("Changing the number of destinations applies it to all ages. Weights and targets are calibrated at the selected age. The bud can stay at its current age or move forward."),
        DOM.div(_field("Number of destinations", selector), _meta_curve(jump, age, 99, "Open destination count curve"); class="ra-tools"),
        DOM.div((_meta_destination(d, age, i, n, total, jump) for i in 1:5)...; class="ra-meta-destinations"),
        DOM.div(DOM.button("Save semi-Markov settings"; type="submit", class="ra-primary"); class="ra-tools");
        oninput=js"""event => {
            const form = event.currentTarget, f = form.elements;
            const rows = form.querySelectorAll('fieldset'), count = Number(f.count.value);
            let total = 0;
            rows.forEach((row, i) => {
                row.disabled = row.hidden = i >= count;
                if (i < count) total += f['weight' + (i + 1)].valueAsNumber;
            });
            for (let i = 1; i <= count; i++) {
                const target = f['target' + i], v = target.valueAsNumber;
                const absolute = f['kind' + i].value === 'absolute';
                const caption = target.labels[0].querySelector('span');
                const title = absolute ? 'Absolute FPA age' : 'Age increment';
                if (caption.textContent !== title) caption.textContent = title;
                target.setCustomValidity(absolute && v <= 0 ? 'Enter a positive FPA age.' : '');
                const arrival = absolute ? Math.max($age, v) : $age + v;
                const label = $(labels)[String(arrival)];
                const weight = f['weight' + i].valueAsNumber;
                const share = total > 0 && weight >= 0 ? Number((100 * weight / total).toPrecision(6)) + '%' : '—';
                f['preview' + i].value = share + ' · Arrival age: ' + (target.validity.valid && Number.isFinite(arrival)
                    ? Number(arrival.toPrecision(8)) + (label ? ' · ' + label : '') : '—');
            }
        }""", onsubmit=js"""event => {
            event.preventDefault();
            const f = event.currentTarget.elements, count = Number(f.count.value);
            const weights = [], jumps = [];
            for (let i = 1; i <= count; i++) {
                weights.push(f['weight' + i].valueAsNumber);
                const v = f['target' + i].valueAsNumber;
                jumps.push(f['kind' + i].value === 'absolute' ? -v : v);
            }
            $(submit).notify({action: 'semi_markov', revision: $revision, age: $age, weights, jumps,
                trials: f.trials.valueAsNumber, probability: f.probability.valueAsNumber, shift: f.shift.valueAsNumber});
        }""")
end

function _metamorphosis_panel(session, draft, age_field, jump)
    age = NumberInput(age_field.value, Dict{Symbol,Any}(:min=>1, :step=>1, :ariaLabel=>"Metamorphosis physiological age"))
    submit = Observable{Any}(nothing)
    revision = Observable(0)
    notice, problem = Observable(""), Observable("")
    on(session, draft) do _
        notice[] = problem[] = ""
        revision[] += 1
    end
    on(_ -> (notice[] = problem[] = ""), session, age.value)
    mode_form = map(session, revision) do rev
        _meta_mode_form(_metamorphosis_mode(draft[]), rev, submit)
    end
    controls = map(session, revision, age.value) do rev, a
        _growth_valid_age(a) || return DOM.div("Enter a whole-number FPA age of at least 1.")
        editor = _metamorphosis_mode(draft[]) === :simple ? _simple_metamorphosis_form : _semi_markov_form
        return DOM.div(editor(draft[], Int(a), rev, submit, jump))
    end
    on(session, submit) do data
        notice[] = ""
        _guard(problem) do
            data["revision"] == revision[] || throw(ArgumentError("The model changed. Check the displayed settings."))
            d = draft[]
            if data["action"] == "switch"
                mode = Symbol(data["mode"])
                next = _set_metamorphosis_mode(d, mode)
                message = mode === :simple ? "Simple metamorphosis is active." : "Semi-Markov metamorphosis is active."
            else
                mode = _metamorphosis_mode(d)
                data["age"] == age.value[] && data["action"] == String(mode) ||
                    throw(ArgumentError("The age or mode changed. Check the displayed settings."))
                a = Int(data["age"])
                next = if mode === :simple
                    _set_simple_metamorphosis(d, a, data["probability"], data["increment"])
                else
                    _set_semi_markov_metamorphosis(d, a, data["trials"], data["probability"],
                        data["shift"], data["weights"], data["jumps"])
                end
                message = "Metamorphosis settings saved at FPA age $a."
            end
            next === d || (draft[] = next)
            notice[] = message
        end
    end
    return DOM.section(DOM.h2("Bud metamorphosis"),
        DOM.p("The mode applies to the whole plant. Save the project to keep both calibrations. Export FPA writes the active calibration."),
        mode_form, _field("Physiological age (FPA)", age), controls,
        DOM.div(map(s -> isempty(s) ? DOM.span() : DOM.div(s; class="ra-error"), session, problem); role="alert"),
        DOM.div(notice; role="status");
        class="ra-panel ra-growth", id="ra-metamorphosis")
end
