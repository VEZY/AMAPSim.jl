module AMAPSimReferenceAxisExt

using AMAPSim, Bonito
import Makie
import TOML, ZipArchives
import AMAPSim: reference_axis_editor

include("workshop_symbols.jl")
include("reference_axis_model.jl")
include("metamorphosis_model.jl")
include("lateral_model.jl")
include("new_plant_model.jl")

const RULES = [s for s in AMAPSim.LEGACY_AXIS_SPECS if s.kind == :curve]
const RULE_NAMES = Dict(
    14 => "Drawing symbol",
    115 => "Initial organ length", 116 => "Initial organ diameter",
    117 => "Initial insertion angle", 19 => "Reference axis progression probability",
    97 => "Residence trial count", 98 => "Residence probability",
    110 => "Residence shift", 99 => "Number of destinations",
    119 => "Maximum physiological age of the axis", 124 => "Physiological age increment",
)
rule_name(s) = get(RULE_NAMES, s.index) do
    haskey(_GROWTH_RULE_NAMES, s.index) && return _GROWTH_RULE_NAMES[s.index]
    haskey(_BRANCH_RULE_NAMES, s.index) && return _BRANCH_RULE_NAMES[s.index]
    suffix = match(r"^differentiation_state_(\d+)_(frequency|physiological_age)$", String(s.name))
    isnothing(suffix) && return uppercasefirst(replace(String(s.name), '_' => ' '))
    "Transition " * suffix[1] * (suffix[2] == "frequency" ? " · weight" : " · age jump")
end
function rule_unit(s)
    s.unit == :radian && return "°"
    s.unit == :legacy_length && return "cm"
    return get(Dict(:count=>"count", :physiological_age=>"physiological age",
        :probability=>"probability", :signed_probability=>"signed probability",
        :ratio=>"ratio", :weight=>"weight"), s.unit, replace(String(s.unit), '_' => ' '))
end

function _axis_open(bytes, filename)
    endswith(lowercase(filename), ".zip") && return _open_fpa_bundle(bytes)
    endswith(lowercase(filename), ".toml") && return _axis_read_project(String(copy(bytes)))
    return AxisDraft(bytes, basename(filename))
end

_field(label, input) = DOM.label(DOM.span(label), input; class="ra-field")
function _button(f, session, text; attrs...)
    btn = Button(text; attrs...)
    on(f, session, btn.value)
    return btn
end
function _guard(f, message)
    try
        f()
        message[] = ""
    catch err
        err isa InterruptException && rethrow()
        message[] = sprint(showerror, err; context=:limit=>true)
    end
end

include("reference_columns.jl")
include("fpa_bundle.jl")
include("control_age_moves.jl")

function _overview(d, selected, selected_age, age_field, jump)
    d.reference_columns isa CFGTable && return _cfg_overview(d, selected_age, age_field, jump)
    indices = _visible_reference_columns(d, selected)
    curves = [d.parameters.legacy[i] for i in indices]
    specs = [only(s for s in RULES if s.index == i) for i in indices]
    names = rule_name.(specs)
    headers = map(specs, names) do spec, name
        unit = rule_unit(spec)
        label = spec.unit in (:legacy_length, :radian) ? "$name ($unit)" : name
        DOM.th(label; scope="col", title="$name ($unit)")
    end
    ages = _reference_ages(d, curves)
    rows = map(ages) do age
        choose = DOM.button(string(age); type="button",
            onclick=js"() => $(age_field.value).notify($age)")
        cells = map(indices, curves, names) do index, c, name
            raw = AMAPSim.valueat(c, age - 1) / c.provenance.conversion
            ispoint = (age - 1) in c.positions
            value = string(round(raw; sigdigits=6))
            DOM.td(DOM.button(value; type="button", ariaLabel="$name at age $age, $value",
                onclick=js"() => $(jump).notify({curve: $index, age: $age})");
                class=ispoint ? "ra-knot" : "ra-derived", title=ispoint ? "Control point" : "Interpolated or extended value")
        end
        DOM.tr(DOM.td(choose), DOM.td(get(d.labels, age, "")), cells...; class=age == selected_age ? "ra-current-age" : "")
    end
    isempty(ages) && return DOM.p("Add a curve under Table columns to see its control ages.")
    return DOM.table(DOM.thead(DOM.tr(DOM.th("Physiol. age"), DOM.th("Age label"), headers...)), DOM.tbody(rows...);
        class="ra-table", ariaLabel="Reference axis table")
end

include("axis_curve_editor.jl")
include("reference_axis_simulation.jl")
include("lateral_editor.jl")
include("growth_unit_editor.jl")
include("metamorphosis_editor.jl")
include("axis_surface_editor.jl")
include("branch_editor.jl")
include("organ_editor.jl")

function _download(text, filename, caption)
    return DOM.button(caption; type="button", onclick=js"""() => {
        const a = document.createElement('a');
        const url = URL.createObjectURL(new Blob([$(text).value]));
        a.href = url; a.download = $(filename).value;
        a.click(); setTimeout(() => URL.revokeObjectURL(url), 1000);
    }""")
end

function _workshop(session, initial, historical_replay)
    draft = Observable{AxisDraft}(initial)
    source = Ref{AxisDraft}(initial)
    previous = Observable{Union{Nothing,Tuple{AxisDraft,AxisDraft}}}(nothing)
    selected_production = Observable(isempty(initial.parameters.lateral_productions) ? 0 : 1)
    error = Observable("")
    function open_document!(next)
        previous[] = (source[], draft[])
        source[] = next
        draft[] = next
        age.value[] = Float64(next.parameters.initialization.initial_physiological_age)
    end
    ordered = sort(RULES; by=s->(s.index != 115, s.index != 116,
        s.index != 19, s.group != :differentiation, string(s.group), s.index))
    rule_choice = Dropdown([s.index for s in ordered];
        option_to_string=i->rule_name(only(s for s in ordered if s.index == i)), ariaLabel="Curve")
    rule = map(i -> only(s for s in ordered if s.index == i), session, rule_choice.value)
    age = NumberInput(Float64(initial.parameters.initialization.initial_physiological_age); min=1, step="any", ariaLabel="Physiological age")
    controls = _axis_curve_controls(session, draft, rule, rule_choice, age)
    upload = Observable{Any}(nothing)
    on(session, upload) do file
        isnothing(file) && return
        filename = String(file["name"])
        _guard(error) do
            bytes = hex2bytes(file["hex"])
            if endswith(lowercase(filename), ".cfg")
                draft[] = _axis_import_cfg(draft[], bytes)
            elseif endswith(lowercase(filename), ".headeropf")
                drawing = WorkshopDrawing(draft[].drawing.profile; header=String(bytes), name=basename(filename))
                source[] = _with_drawing(source[], drawing)
                draft[] = _with_drawing(draft[], drawing)
            else
                open_document!(_axis_open(bytes, filename))
            end
        end
    end
    function file_input(accept, label)
        DOM.label(DOM.span(label), DOM.input(; type="file", class="ra-file-input", accept, ariaLabel=label, onchange=js"""async event => {
            const file = event.target.files[0]; if (!file) return;
            const bytes = new Uint8Array(await file.arrayBuffer());
            const hex = Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');
            $(upload).notify({name: file.name, hex}); event.target.value = '';
        }"""); class="ra-file-picker")
    end
    indices = [s.index for s in ordered]
    function open_rule(index, reference_age=nothing)
        isnothing(reference_age) || (age.value[] = Float64(reference_age))
        rule_choice.option_index[] = only(findall(==(index), indices))
        Bonito.evaljs(session, js"""location.hash = '#ra-axis-editor'; document.getElementById('ra-axis-editor').scrollIntoView()""")
    end
    jump = Observable{Any}(nothing)
    on(session, jump) do target
        if haskey(target, "column")
            draft[].reference_columns isa CFGTable || return
            columns = _current_cfg_columns(draft[])
            i = Int(target["column"])
            checkbounds(Bool,columns,i) || return
            c = columns[i]
            c.title == target["title"] || return
            j = findfirst(f -> f.provenance.legacy_index == target["index"], _cfg_fields(draft[],c))
            isnothing(j) && return
            a = target["age"]
            if c.axis in (94,95,122)
                open_surface(c.axis, a, 1)
            elseif c.axis > 0
                open_rule(c.axis, a)
            else
                open_emission(c.production, (; law=c.laws[j], zone=c.zone, age=a, position=1))
            end
        else
            open_rule(Int(target["curve"]), target["age"])
        end
    end
    surface_panel, open_surface = _axis_surface_panel(session, draft, error)
    organ_panel, open_symbol = _organ_panel(session, draft, error, age, open_rule, open_surface)
    table = map((d,s,a)->_overview(d,s,a,age,jump), session, draft, rule, age.value)
    plant_name = TextField("AMAPsimPlant"; ariaLabel="New plant name")
    initialization = Dropdown(["AmapSimEdit defaults (LP1)", "Single axis", "Use current model as a template"];
        ariaLabel="Starting architecture")
    create = _button(session, "Create plant"; class="ra-primary") do _
        _guard(error) do
            new = if initialization.value[] == "Use current model as a template"
                _axis_from_template(draft[], plant_name.value[])
            else
                _new_axis_draft(plant_name.value[]; with_production=initialization.option_index[] == 1)
            end
            open_document!(new)
        end
    end
    restore = _button(session, "Restore previous document") do _
        _guard(error) do
            old = previous[]
            isnothing(old) && return
            previous[] = (source[], draft[])
            source[], draft[] = old
            age.value[] = Float64(draft[].parameters.initialization.initial_physiological_age)
        end
    end
    lateral_panel, open_emission = _lateral_panel(session, draft, error, age, selected_production)
    export_pair = _button(session, "Export FPA + CFG (.zip)") do _
        _guard(error) do
            d = draft[]
            bytes = _fpa_bundle(d)
            filename = splitext(basename(d.filename))[1]*"-edit.zip"
            Bonito.evaljs(session, js"""(() => {
                const url = URL.createObjectURL(new Blob([$bytes], {type:'application/zip'}));
                const link = document.createElement('a');
                link.href = url; link.download = $filename; link.click();
                setTimeout(() => URL.revokeObjectURL(url), 1000);
            })()""")
        end
    end
    plant, growth = _growth_unit_panel(session, draft, error, age, open_rule)
    return DOM.main(Bonito.Asset(joinpath(@__DIR__, "reference_axis.css")), Bonito.Asset(joinpath(@__DIR__, "axis_curve_editor.css")),
        DOM.header(DOM.h1("Botanical workshop"), DOM.p(map(d->d.parameters.source.plant_name, session, draft); class="ra-plant-name"),
            DOM.details(DOM.summary("New plant"),
                DOM.div(_field("Plant name", plant_name), _field("Starting architecture", initialization),
                    create; class="ra-tools"); class="ra-new"),
            DOM.details(DOM.summary("Project files"),
                DOM.p("Open an FPA, an FPA + CFG bundle or a workshop project (.axis.toml). " *
                    "Save project keeps the calibration and organ appearance. Export FPA keeps the botanical laws."),
                DOM.div(file_input(".fpa,.toml,.zip", "Open FPA or project"),
                file_input(".cfg", "Import calibration table (CFG)"),
                file_input(".headeropf", "Import organ shapes (.headeropf)"),
                export_pair,
                _download(map(_axis_project, session, draft),
                    map(d->splitext(d.filename)[1]*".axis.toml", session, draft), "Save project"),
                _download(map(d->_effective_branch_draft(d).bytes, session, draft),
                    map(d->splitext(d.filename)[1]*"-edit.fpa", session, draft), "Export FPA");
                class="ra-tools"); class="ra-new"),
            DOM.div(restore; style=map(p -> isnothing(p) ? "display:none" : "", session, previous)),
            _field("Current physiological age", NumberInput(age.value, Dict{Symbol,Any}(:min=>1, :step=>1, :ariaLabel=>"Current physiological age"))),
            DOM.nav(DOM.a("Plant"; href="#ra-plant"),
                DOM.a("Branch"; href="#ra-branches"),
                DOM.a("Growth unit"; href="#ra-cycles"),
                DOM.a("Organ"; href="#ra-organs"),
                DOM.a("Lateral production"; href="#ra-productions"),
                DOM.a("Reference axis"; href="#ra-axis-laws"),
                DOM.a("Simulation"; href="#ra-simulate");
                class="ra-nav", ariaLabel="Workshop sections")),
        DOM.div(map(s -> isempty(s) ? DOM.span() : DOM.div(s; class="ra-error"), session, error); role="alert"),
        DOM.div(plant; id="ra-plant"),
        DOM.div(growth; id="ra-cycles"),
        _metamorphosis_panel(session, draft, age, jump),
        DOM.div(DOM.section(DOM.h2("Control ages"),
                DOM.p("Select an age to inspect it, or select a table value to open its curve at that age. Bold values are control points."),
                _age_move_panel(session, draft, error, age),
                _reference_column_controls(session, draft, rule, error),
                DOM.div(table; class="ra-scroll"),
                DOM.a("Edit bud metamorphosis at the selected age"; href="#ra-metamorphosis"); class="ra-panel"),
            DOM.section(DOM.h2("Reference axis curves"),
                _field("Curve", rule_choice),
                DOM.p("Click a marker to select a control point. Click between markers or enter an age to add a point. The orange ring shows the current selection."),
                DOM.div(_curve_plot(session, draft, rule, age.value); class="ra-curve"), controls;
                class="ra-panel", id="ra-axis-editor"); class="ra-grid", id="ra-axis-laws"),
        DOM.div(_branch_panel(session, draft, error, age, open_rule, open_surface); id="ra-branches"),
        organ_panel, surface_panel,
        DOM.div(lateral_panel; id="ra-productions"),
        DOM.div(_simulation_panel(session, draft, source, selected_production, error, historical_replay,
            open_rule, open_surface, open_symbol, open_emission); id="ra-simulate"),
        class="ra-workshop")
end

reference_axis_editor(; name="AMAPsimPlant", historical_replay=nothing) =
    _axis_app(_new_axis_draft(name), historical_replay)

function reference_axis_editor(path::AbstractString; historical_replay=nothing)
    return _axis_app(_axis_open_local(path), historical_replay)
end

function _axis_app(initial, historical_replay)
    # New browser sessions reconstruct the draft with the currently loaded types.
    project = _axis_project(initial)
    loading = LoadingPage(text="Opening the botanical workshop…")
    return App(; title="AMAPSim · Botanical workshop", loading_page=loading) do session::Session
        _workshop(session, _axis_read_project(project), historical_replay)
    end
end

end
