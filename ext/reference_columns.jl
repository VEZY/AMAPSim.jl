# With no saved selection, retain the original table that follows the curve editor.
function _visible_reference_columns(draft, selected)
    isnothing(draft.reference_columns) || return draft.reference_columns
    columns = [115, 116, 19]
    selected.kind == :curve && !(selected.index in columns) && push!(columns, selected.index)
    return columns
end

function _reference_column_controls(session, draft, rule, errors)
    edit = Observable{Any}(nothing)
    on(session, edit) do action
        _guard(errors) do
            current = _visible_reference_columns(draft[], rule[])
            index = Int(action["index"])
            columns = if action["show"]
                unique([current; index])
            else
                filter(!=(index), current)
            end
            draft[] = _axis_set_columns(draft[], columns)
        end
    end
    function chooser(specs, label, caption, show_column)
        isempty(specs) && return DOM.span()
        options = [DOM.option(rule_name(s); value=s.index) for s in specs]
        selector = DOM.select(options...; name="curve", ariaLabel=label)
        return DOM.form(_field(label, selector), DOM.button(caption; type="submit");
            class="ra-tools", onsubmit=js"""event => {
                event.preventDefault();
                const index = Number(event.currentTarget.elements.namedItem('curve').value);
                $(edit).notify({index, show: $(show_column)});
            }""")
    end
    controls = map(session, draft, rule) do d, selected
        d.reference_columns isa CFGTable && return DOM.p("Production columns follow the enabled zones and branching mechanisms. Custom CFG columns keep their saved order.")
        visible = _visible_reference_columns(d, selected)
        shown = [only(s for s in RULES if s.index == index) for index in visible]
        available = sort([s for s in RULES if !(s.index in visible)]; by=rule_name)
        DOM.div(chooser(available, "Available axis curves", "Add column", true),
            chooser(shown, "Displayed axis curves", "Remove column", false))
    end
    return DOM.details(DOM.summary("Table columns"), controls)
end

function _reference_ages(draft, curves)
    ages = collect(keys(draft.labels))
    for curve in curves
        append!(ages, Int.(curve.positions .+ 1))
    end
    return sort!(unique!(ages))
end

# Qt edit-widget object names recorded by AxeTableForm::writeConf.
const _CFG_AXIS_WIDGETS = Dict("symbolNumber"=>14, "initialLength"=>115, "initialDiameter"=>116,
    "positionLengthVariationRatio"=>94, "positionDiameterVariationRatio"=>95,
    "initialInsertionAngle"=>117, "lengthVariationRatio"=>83, "diameterVariationRatio"=>89,
    "maxUtNumber"=>15, "metamorphosisProba"=>19, "aging"=>20, "timeDormancyProba"=>21,
    "shiftTimeDormancy"=>22, "nbTestDormancy"=>23, "testDormancyProba"=>24, "shiftTestDormancy"=>25,
    "countingBase"=>26, "countingUnit"=>27, "sympodUtProba"=>29, "sympodShootProba"=>30,
    "maxTestNumber"=>32, "polyInit"=>37, "polyMono"=>38, "polyPoly"=>39,
    "pbCycle[0]"=>40, "pbCycle[1]"=>41, "pbCycle[2]"=>42, "InsertionType"=>73,
    "bearerDeviationAngle"=>118, "sympodInitialAngle"=>74, "youngModule"=>75, "locationRatio"=>76,
    "conicityRatio"=>77, "straighteningAngle"=>78, "straighteningArea"=>79, "organBendingAngle"=>80,
    "randomRatio"=>81, "countingDirectionGeom"=>82, "lengthVariationTime"=>84, "lengthVariationShift"=>85,
    "insertionAngleVariationRatio"=>86, "insertionAngleVariationTime"=>87, "insertionAngleVariationShift"=>88,
    "diameterVariationTime"=>90, "diameterVariationShift"=>91, "sympodFinalAngle"=>92, "sympodVariationArea"=>93,
    "maxBranchPhyAge"=>119, "pruningAgeEnd"=>120, "pruningAgeDeath"=>121, "pruningCoef"=>96, "livingProba"=>122,
    ("pbTransition$i" => 98+2i for i in 1:5)..., ("Transition$i" => 99+2i for i in 1:5)...,
    "Rhythm"=>123, "Speed"=>124, "nbRemain"=>97, "pbRemain"=>98, "shiftRemain"=>110)
const _CFG_SHOOT_WIDGETS = Dict("pbZ2"=>(44,54,64), "nbp"=>(45,55,65), "pbp"=>(46,56,66),
    "shiftZ2"=>(47,57,67), "nbnZ2"=>(48,58,68), "pbnZ2"=>(49,59,69), "pbrZ2"=>(50,60,70),
    "nbpZ2"=>(51,61,71), "pbpZ2"=>(52,62,72), "shiftp"=>(111,113,125), "shiftpZ2"=>(112,114,126))
const _CFG_GLOBAL_WIDGETS = Dict("LPNature"=>:nature, "AxilaryNumber"=>:axillary_count,
    "AxilaryProba"=>:axillary_probability, "BeginRamifArea"=>:production_start,
    "EndRamifArea"=>:production_end, "AxeAngle"=>:axillary_phase_angle, "Phyllotaxy"=>:phyllotaxy_angle,
    "CountingDirectionRamif"=>:delayed_branch_counting_direction, "CountingDirectionInitialValue"=>:delayed_branch_strength_direction)
const _CFG_ZONE_WIDGETS = Dict(
    (prefix * widget => Symbol(family, "_", suffix) for (prefix, family) in
        (("I","immediate"), ("CD","cycle_delayed"), ("T","traumatic")) for (widget, suffix) in
        (("overJump","jump_variation_count"), ("overJumpProba","jump_variation_probability"),
         ("rhythm","initial_rhythm"), ("pbInit","initial_probability"), ("pbBrch","unbranched_state_probability"),
         ("pbNonBrch","branched_state_probability")))...,
    (string("D", widget, ending) => Symbol("delayed_type_", type, "_", suffix)
        for (ending,type) in (("",1),("_2",2)) for (widget,suffix) in
        (("overJump","jump_variation_count"),("overJumpProba","jump_variation_probability"),("rhythm","initial_rhythm")))...,
    "Djump"=>:delayed_type_1_minimum_jump, "Djump_2"=>:delayed_type_2_minimum_jump,
    "Ijump"=>:immediate_minimum_jump, "CDjump"=>:cycle_delayed_minimum_jump, "Tjump"=>:traumatic_minimum_jump,
    "IpbBrch"=>:immediate_unbranched_state_probability, "IpbNonBrch"=>:immediate_branched_state_probability,
    "IpbInit"=>:immediate_initial_probability)

const _CFG_FAMILIES = ((:delayed,:delayed_type_1_minimum_jump,"D"),
    (:immediate,:immediate_minimum_jump,"I"), (:cycle_delayed,:cycle_delayed_minimum_jump,"CD"),
    (:traumatic,:traumatic_minimum_jump,"T"))

function _production_columns(p,name,zones,mechanisms,states)
    columns = CFGColumn[]
    for z in 1:2, (family,law,suffix) in _CFG_FAMILIES
        ((p,z) in zones || (p,family) in mechanisms) && continue
        laws = [law]
        family === :delayed && get(states,(p,family),0) == 3 && push!(laws,:delayed_type_2_minimum_jump)
        push!(columns, CFGColumn("$name-Z$z-$suffix",p,z,laws,0,true))
    end
    return columns
end

function _legacy_automatic_column(c, productions)
    p,z = c["production"],c["zone"]
    p in eachindex(productions) && z in 1:2 && !isempty(c["laws"]) || return false
    return any(_CFG_FAMILIES) do (_,law,suffix)
        c["title"] == "$(productions[p].name)-Z$z-$suffix" && first(c["laws"]) == String(law)
    end
end

function _current_cfg_columns(d)
    columns = CFGColumn[]
    for (p,lp) in pairs(d.parameters.lateral_productions)
        append!(columns,_production_columns(p,lp.name,d.disabled_zones,d.disabled_mechanisms,d.branch_states))
    end
    append!(columns,filter(c -> !c.automatic,d.reference_columns.columns))
    return columns
end

function _cfg_fields(d, col)
    col.axis > 0 && return [d.parameters.legacy[col.axis]]
    col.production in eachindex(d.parameters.lateral_productions) || return []
    if !col.automatic && !isempty(col.laws)
        p, z = col.production, col.zone
        family = z == 0 ? :global : _emission_family(only(col.laws))
        ((p,z) in d.disabled_zones || (p,family) in d.disabled_mechanisms) && return []
        states = get(d.branch_states,(p,family),0)
        semi = z != 0 && d.parameters.lateral_productions[p].branching_models[_editor_model_slot(family)] != AMAPSim.MarkovModel
        options = _lateral_law_options(family,states,semi,!(p in d.simple_productions))
        any(option -> first(option) == only(col.laws), options) || return []
    end
    return [_lateral_parameter(d, col.production, col.zone, law) for law in col.laws]
end

function _cfg_overview(d, selected_age, age_field, jump)
    columns = _current_cfg_columns(d)
    fields = [_cfg_fields(d, c) for c in columns]
    knots(f) = f isa AMAPSim.ParameterSurface ? f.physiological_ages : f.positions
    ages = sort!(unique(Int[a+1 for group in fields for f in group for a in knots(f)]))
    rows = map(ages) do age
        cells = map(eachindex(columns)) do i
            isempty(fields[i]) && return DOM.td("Unavailable"; title="No editable law in the current production settings.")
            buttons = map(eachindex(fields[i])) do j
                f = fields[i][j]
                age-1 in knots(f) || return DOM.span()
                raw = f isa AMAPSim.ParameterSurface ? AMAPSim.valueat(f, age-1, 0) : AMAPSim.valueat(f, age-1)
                DOM.button(string(round(raw/f.provenance.conversion; sigdigits=6)); type="button",
                    ariaLabel="$(columns[i].title) at age $age, law $j",
                    onclick=js"() => $(jump).notify({column: $i, title: $(columns[i].title), index: $(f.provenance.legacy_index), age: $age})")
            end
            DOM.td(buttons...)
        end
        DOM.tr(DOM.td(DOM.button(string(age); onclick=js"() => $(age_field.value).notify($age)")),
            DOM.td(get(d.labels,age,"")), cells...; class=age == selected_age ? "ra-current-age" : "")
    end
    return DOM.table(DOM.thead(DOM.tr(DOM.th("Physiol. age"), DOM.th("Age label"),
        (DOM.th(c.title; scope="col") for c in columns)...)), DOM.tbody(rows...);
        class="ra-table", ariaLabel="Reference axis table")
end
