struct ProfileEditor{A,R,C}
    app::A
    path::String
    architecture::String
    registry::R
    valid::Observable{Any}
    draft::Observable{String}
    error::Observable{String}
    controls::C
end

editor_profile(editor::ProfileEditor) = editor.valid[].profile
editor_toml(editor::ProfileEditor; draft::Bool=false) =
    draft ? editor.draft[] : editor.valid[].text
Base.show(io::IO, mime::MIME"text/html", editor::ProfileEditor) = show(io, mime, editor.app)

function _profile_state(profile)
    text = sprint(io -> AMAPSim.write_profile(io, profile))
    return (; profile, text, info=AMAPSim.inspect_profile(profile))
end

function _profile_commit!(candidate, editor)
    next = try
        _profile_state(candidate())
    catch error
        editor.error[] = _error_text(error)
        return false
    end
    editor.valid[] = next
    editor.draft[] = next.text
    editor.error[] = ""
    return true
end

function load_editor_toml!(editor::ProfileEditor, text::AbstractString)
    editor.draft[] = String(text)
    return _profile_commit!(editor) do
        # Check the only external reference before read_profile can open it.
        template = only(TOML.parse(text)["templates"])
        template["architecture"]["source"] == editor.architecture || throw(ArgumentError(
            "The architecture file is fixed. Open another trusted profile in Julia to change it.",
        ))
        candidate = AMAPSim.read_profile(IOBuffer(text); source=editor.path, registry=editor.registry)
        candidate.source_hash == editor_profile(editor).source_hash ||
            throw(ArgumentError("Architecture changed on disk. Reopen this profile in Julia."))
        candidate
    end
end

_numeric(x) = x isa Real && !(x isa Bool)

function _profile_indices(x)
    _numeric(x) && return Any[()]
    x isa AbstractVector || return Any[]
    all(_numeric, x) && return Any[(i,) for i in eachindex(x)]
    all(v -> v isa AbstractVector && all(_numeric, v), x) || return Any[]
    return Any[(i, j) for i in eachindex(x) for j in eachindex(x[i])]
end

function _profile_index_label(index)
    isempty(index) && return "Single value"
    length(index) == 1 && return "Rank $(index[1])"
    return "Age $(index[1]) · rank $(index[2])"
end

function _profile_paths(state)
    paths = Any[r.path for r in state.info.parameters if !isempty(_profile_indices(r.value))]
    return isempty(paths) ? Any["No numeric parameters"] : paths
end

function _profile_bind!(editor)
    (; parameter, position, value, hint, update, validate, restore) = editor.controls
    selected() = only(r for r in editor.valid[].info.parameters if r.path == parameter.value[])
    function show_value(index)
        value.value[] = string(foldl(getindex, index; init=selected().value))
    end
    function select(path)
        rows = editor.valid[].info.parameters
        i = findfirst(r -> r.path == path, rows)
        if isnothing(i)
            value.value[] = ""
            hint[] = "Use the TOML panel to edit this profile."
        else
            row = rows[i]
            indices = _profile_indices(row.value)
            if indices != position.options[]
                position.options[] = indices
                position.option_index[] = 1
            end
            show_value(position.value[])
            hint[] = join(filter(!isempty, string.([row.unit, row.description])), " · ")
        end
    end
    on(select, parameter.value)
    on(show_value, position.value)
    select(parameter.value[])
    on(editor.valid) do current
        paths = _profile_paths(current)
        if paths != parameter.options[]
            parameter.option_index[] = 1
            parameter.options[] = paths
        end
        select(parameter.value[])
    end
    on(validate) do _
        load_editor_toml!(editor, editor.draft[])
    end
    on(restore) do _
        editor.draft[] = editor_toml(editor)
        select(parameter.value[])
        editor.error[] = ""
    end
    on(update) do _
        _profile_commit!(editor) do
            editor.draft[] == editor_toml(editor) || throw(ArgumentError(
                "Validate or restore the TOML draft before changing a parameter.",
            ))
            row = selected()
            index = position.value[]
            target = typeof(foldl(getindex, index; init=row.value))
            number = tryparse(target, strip(value.value[]))
            !isnothing(number) && isfinite(number) ||
                throw(ArgumentError("Enter a finite $target for $(row.path)."))
            replacement = if isempty(index)
                number
            else
                series = deepcopy(row.value)
                parent = foldl(getindex, Base.front(index); init=series)
                parent[last(index)] = number
                series
            end
            AMAPSim.with_parameter(editor_profile(editor), row.path, replacement;
                                    origin="user", source="Bonito")
        end
    end
    return editor
end

function _profile_inspection(state)
    info = state.info
    rows = map(info.parameters) do row
        measurement = row.value isa AbstractVector ? DOM.details(
            DOM.summary("$(length(_profile_indices(row.value))) values"; style="cursor:pointer;"),
            DOM.code(string(row.value)),
        ) : DOM.strong(string(row.value))
        DOM.tr(
            DOM.td(DOM.code(row.path), DOM.br(), DOM.small(string(row.model));
                   title=string(row.description)),
            DOM.td(measurement, " ", string(row.unit),
                   row.defaulted ? _badge("default", "#ffe6b8") : nothing),
            DOM.td(_badge(string(row.origin), row.origin == "user" ? "#ffe6b8" : "#d9efe3"), DOM.br(),
                   DOM.small(string(row.source))),
        )
    end
    search = DOM.input(;
        type="search", placeholder="Filter by parameter, model or source",
        style="width:100%;padding:.55rem;border:1px solid #aebfb5;border-radius:7px;",
        oninput=js"""event => {
            const query = event.target.value.toLowerCase();
            for (const row of event.target.closest("section").querySelectorAll("tbody tr"))
                row.hidden = !row.textContent.toLowerCase().includes(query);
        }""",
    )
    return DOM.section(
        DOM.h2("Effective parameters ", _badge(string(length(rows)), "#d9efe3")),
        search,
        DOM.div(DOM.table(
            DOM.thead(DOM.tr(DOM.th("Parameter and model"), DOM.th("Value"), DOM.th("Origin"))),
            DOM.tbody(rows...);
            style="width:100%;border-spacing:.5rem .85rem;text-align:left;font-size:.88rem;",
        ); style="max-height:49vh;overflow:auto;overflow-wrap:anywhere;");
        style=PANEL_STYLE,
        dataTestId="profile-parameters",
    )
end

function _profile_view(valid, draft, error, controls)
    (; parameter, position, value, hint, update, validate, restore, download) = controls
    header = map(valid) do state
        info = state.info
        architecture = info.architecture
        DOM.header(
            DOM.strong("AMAPSim.jl  /  Plant profile"; style="color:#9fe2bd;"),
            DOM.h1(string(something(info.species, "Plant")), " · ", string(info.id);
                   style="margin:.4rem 0;"),
            DOM.code(string(architecture.source)),
            " · ", DOM.span("SHA-256 " * first(architecture.sha256, 12);
                            title=architecture.sha256),
            DOM.div(join(("$(p.name) → $(p.role)" for p in architecture.products), "  ·  ");
                    style="margin-top:.3rem;");
            style="background:linear-gradient(125deg,#0e3b29,#17613d);color:white;" *
                  "padding:1.6rem;border-radius:14px;overflow-wrap:anywhere;",
        )
    end
    status = map(valid, draft) do state, text
        state.text == text ? "Validated" : "Unvalidated draft"
    end
    area = DOM.textarea(draft[]; value=draft, spellcheck="false",
        oninput=js"event => $(draft).notify(event.target.value)",
        style="width:100%;height:57vh;box-sizing:border-box;border:1px solid #aebfb5;" *
              "padding:.8rem;border-radius:8px;font:13px/1.5 ui-monospace,monospace;",
        dataTestId="profile-toml",
    )
    return DOM.main(
        header, _feedback(error),
        DOM.div(
            DOM.div(
                DOM.section(
                    DOM.h2("Adjust a parameter"; style="margin:.2rem 0;"),
                    _field("Numeric parameter", parameter),
                    DOM.div(_field("Position", position), _field("New value", value; hint);
                            style="display:grid;grid-template-columns:1fr 1fr;gap:.6rem;"),
                    update, DOM.small("Marks this parameter or series as user-edited.");
                    style=map(s -> isempty(s.info.parameters) ? "display:none;" : PANEL_STYLE, valid),
                ),
                map(_profile_inspection, valid);
                style="display:grid;min-width:0;gap:1rem;",
            ),
            DOM.section(
                DOM.h2("Profile TOML ", _badge(status, "#e5f2ea"); style="margin:.2rem 0;"),
                DOM.p("Download the last validated profile. The local files stay unchanged."),
                area, DOM.div(validate, restore, download);
                style=PANEL_STYLE * "min-width:0;",
            );
            style=GRID_STYLE,
        );
        style="display:grid;gap:.8rem;max-width:1280px;margin:auto;padding:1rem;" *
              "color:#173d2a;background:#f4f8f5;font-family:Inter,system-ui,sans-serif;",
        dataTestId="amapsim-profile-editor",
    )
end

function profile_editor(path::AbstractString; registry=AMAPSim.profile_registry())
    path = abspath(path)
    initial = _profile_state(AMAPSim.read_profile(path; registry))
    valid = Observable{Any}(initial)
    draft, error = Observable(initial.text), Observable("")
    source = map(x -> x.text, valid)
    download = DOM.button(
        "Download validated TOML";
        style="padding:.5rem .75rem;border-radius:7px;border:0;background:#26764b;" *
              "color:white;font-weight:700;cursor:pointer;",
        onclick=js"""() => {
            const url = URL.createObjectURL(new Blob([$(source).value], {type:"text/plain"}));
            const link = document.createElement("a");
            link.href = url;
            link.download = $(basename(path));
            link.click();
            setTimeout(() => URL.revokeObjectURL(url), 1000);
        }""",
        dataTestId="download-profile",
    )
    controls = (
        parameter=Dropdown(_profile_paths(initial); style=INPUT_STYLE),
        position=Dropdown(Any[()]; option_to_string=_profile_index_label, style=INPUT_STYLE),
        value=TextField(""; style=INPUT_STYLE), hint=Observable(""),
        update=Button("Apply value"; dataTestId="update-profile"),
        validate=Button("Validate"; dataTestId="validate-profile"),
        restore=Button("Restore validated"; dataTestId="restore-profile"),
        download=download,
    )
    app = App(; title="AMAPSim plant profile", loading_page=nothing) do
        _profile_view(valid, draft, error, controls)
    end
    return _profile_bind!(ProfileEditor(
        app, path, initial.info.architecture.source, registry, valid, draft, error, controls,
    ))
end
