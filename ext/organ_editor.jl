# AmapSimEdit's Organ page stores the drawing symbol in FPA axis law 14.
# The header catalogue supplies display names and meshes; the FPA stores IDs.
function _organ_symbol_choices(d)
    lib = _workshop_shape_library(d)
    names = copy(d.drawing.symbol_names)
    if !lib.complete
        for id in lib.stem_ids
            names[id] = "Internode · PlantGeom"
        end
    end
    return sort!(collect(names); by=first)
end

function _set_organ_symbol(d, age, id)
    _growth_valid_age(age) || throw(ArgumentError("Enter a positive whole-number FPA age."))
    return _axis_set_point(d, 14, Int(age), id)
end

function _organ_panel(session, draft, error, age_field, open_rule, open_surface)
    age = NumberInput(age_field.value, Dict{Symbol,Any}(:min=>1, :step=>1, :ariaLabel=>"Organ physiological age"))
    open = Observable(0)
    on(i -> open_rule(i, age.value[]), session, open)
    save = Observable{Any}(nothing)
    revision = Observable(0)
    notice = Observable("")
    on(session, draft) do _
        revision[] += 1
        notice[] = ""
    end
    on(_ -> (notice[] = ""), session, age.value)
    on(session, save) do data
        _guard(error) do
            data["revision"] == revision[] && data["age"] == age.value[] ||
                throw(ArgumentError("The model or age changed. Check the displayed symbol before saving."))
            d = _set_organ_symbol(draft[], data["age"], data["id"])
            d === draft[] || (draft[] = d)
            notice[] = "Saved symbol $(Int(data["id"])) at FPA age $(Int(data["age"]))."
        end
    end
    content = map(session, revision, age.value) do rev, a
        _growth_valid_age(a) || return DOM.p("Enter a whole-number FPA age of at least 1.")
        d = draft[]
        id = trunc(Int, _growth_value(d, 14, a))
        choices = _organ_symbol_choices(d)
        name = get(Dict(choices), id, "No matching drawing in the current library")
        input = DOM.input(; type="number", name="symbol", min=1, max=10000, step=1,
            required=true, ariaLabel="Drawing symbol ID", value=id)
        options = [DOM.option("$i · $label"; value=i) for (i,label) in choices]
        catalogue = DOM.select(DOM.option("Choose a symbol"; value=""), options...;
            ariaLabel="Drawing library", onchange=js"""event => {
                if (event.target.value) event.target.form.elements.namedItem('symbol').value = event.target.value;
            }""")
        form = DOM.form(_field("Drawing library", catalogue), _field("Drawing symbol ID", input),
            DOM.button("Save drawing symbol"; type="submit", class="ra-primary"); class="ra-tools",
            onsubmit=js"""event => {
                event.preventDefault();
                $(save).notify({revision: $rev, age: $a, id: event.currentTarget.elements.namedItem('symbol').valueAsNumber});
            }""")
        curve = DOM.button("Open drawing symbol curve"; type="button", onclick=js"() => $(open).notify(14)")
        laws = _growth_law_table(d, a, (("Initial dimensions", (115,116)),
            ("Length maturation", (83,84,85)), ("Diameter maturation", (89,90,91))), open)
        return DOM.div(DOM.p("Symbol $id · $name"), form, curve, laws)
    end
    function ratio_button(index, title)
        _button(session, title) do _
            _guard(error) do
                _growth_valid_age(age.value[]) || throw(ArgumentError("Enter a positive whole-number FPA age."))
                open_surface(index, age.value[], 1)
            end
        end
    end
    panel = DOM.section(DOM.h2("Organ shape and dimensions"),
        DOM.p("The growth unit’s physiological age selects the drawing symbol. Choose a shape from the library or enter its ID, then simulate with Organ surfaces to see it on the plant."),
        _field("Physiological age (FPA)", age), content, DOM.p(notice; role="status"),
        DOM.div(ratio_button(94, "Open length ratio by position"), ratio_button(95, "Open diameter ratio by position"); class="ra-tools");
        class="ra-panel", id="ra-organs")
    function open_symbol(a)
        age.value[] = Float64(a)
        Bonito.evaljs(session, js"""location.hash = '#ra-organs'; document.getElementById('ra-organs').scrollIntoView()""")
    end
    return panel, open_symbol
end

function _organ_appearance_editor(session, draft, frames, stage_options, picked_symbol, on_preview, on_apply)
    choices = map(session, draft, stage_options) do d, _
        names = Dict(_organ_symbol_choices(d))
        for frame in frames[], placement in frame.placements
            get!(names, placement.symbol_id, "Simulated organ")
        end
        return sort!([id => name for (id,name) in names if 1 <= id <= 10000]; by=first)
    end
    selected = Observable(0)
    on(session, picked_symbol) do id
        selected[] = id
    end
    submit = Observable{Any}(nothing)
    issue = Observable("")
    revision = Ref(0)
    content = map(session, choices, selected) do options, id
        revision[] += 1
        rev = revision[]
        isempty(options) && return DOM.p("Simulate the plant or import a drawing library to choose a symbol.")
        active = any(p -> first(p) == id, options) ? id : first(first(options))
        appearance = get(draft[].drawing.appearances, active, DEFAULT_ORGAN_APPEARANCE)
        library = _workshop_shape_library(draft[])
        kind = get(library.kinds, active, :internode)
        if !library.complete || !haskey(library.kinds, active)
            for frame in frames[], (i, placement) in pairs(frame.placements)
                placement.symbol_id == active || continue
                kind = _workshop_kind(library, draft[].product_symbols, frame, i)
                kind === :internode || break
            end
        end
        default_color = _WORKSHOP_COLORS[kind]
        options_dom = [DOM.option("$i · $name"; value=i, (i == active ? (; selected=true) : (;))...)
            for (i,name) in options]
        menu = DOM.select(options_dom...; ariaLabel="Appearance symbol",
            onchange=js"event => $(selected).notify(Number(event.target.value))")
        field(label, key, value, min, max) = _field(label,
            DOM.input(; name=key, type="number", value, min, max, step="any", required=true, ariaLabel=label))
        live = picked_symbol[] == active
        return DOM.div(_field("Appearance symbol", menu),
            DOM.form(DOM.div(field("Length scale", "length_scale", appearance.length_scale, 0.1, 3),
                field("Width scale", "width_scale", appearance.width_scale, 0.1, 3),
                field("Bend", "bend", appearance.bend, -1, 1),
                _field("Material color", DOM.input(; type="color", name="color", ariaLabel="Material color",
                    value=isempty(appearance.color) ? default_color : appearance.color)); class="ra-tools"),
                DOM.div(DOM.button("Apply to all"; type="submit", class="ra-primary"),
                    DOM.button("Reset shared appearance"; type="button",
                        onclick=js"() => $(submit).notify({id: $active, revision: $rev, reset: true})");
                    class="ra-tools"),
                oninput=js"""event => {
                    const form = event.currentTarget;
                    if (!$live || !form.checkValidity()) return;
                    const f = form.elements;
                    $(submit).notify({id: $active, revision: $rev, preview: true, reset: false,
                        length_scale: f.length_scale.valueAsNumber, width_scale: f.width_scale.valueAsNumber,
                        bend: f.bend.valueAsNumber, color: f.color.value});
                }""",
                onsubmit=js"""event => {
                    event.preventDefault();
                    const f = event.currentTarget.elements;
                    $(submit).notify({id: $active, revision: $rev, reset: false,
                        length_scale: f.length_scale.valueAsNumber, width_scale: f.width_scale.valueAsNumber,
                        bend: f.bend.valueAsNumber, color: f.color.value});
                }"""))
    end
    on(session, submit) do request
        _guard(issue) do
            request["revision"] == revision[] || throw(ArgumentError("The selection changed. Apply the displayed settings again."))
            appearance = request["reset"] ? DEFAULT_ORGAN_APPEARANCE :
                _organ_appearance(request["length_scale"], request["width_scale"], request["bend"], request["color"])
            if get(request, "preview", false)
                on_preview(appearance)
                return
            end
            symbol = Int(request["id"])
            draft[] = _set_organ_appearance(draft[], symbol, appearance)
            on_apply()
            # Redrawing clears the 3D pick. Keep the edited symbol in the form.
            selected[] = symbol
        end
    end
    return DOM.div(DOM.h3("Organ appearance"),
        DOM.p("Click an organ in the current model to preview edits on that organ. Apply to all updates every organ using this symbol. Save the project to keep the shared appearance."),
        content, DOM.div(map(s -> isempty(s) ? DOM.span() : DOM.div(s; class="ra-error"), session, issue); role="alert");
        id="ra-appearance")
end
