const BearingStep = @NamedTuple{production::Int, fate::String, rank::Int, slot::Int}
const BearingPath = Vector{BearingStep}

const BranchEmission = @NamedTuple{age::Float64, position::Float64, zone::Int, law::Symbol}

struct SegmentSource
    rank::Union{Nothing,Int}  # physical rank on the owning axis
    symbol::Symbol
    axis_age::Float64         # one-based age at birth of the owning axis
    law_age::Float64          # FPA coordinate actually queried for 115 and 116
    symbol_age::Int           # one-based growth-unit drawing coordinate (14)
    surface_age::Float64      # one-based dimension-ratio coordinates (94 and 95)
    position::Union{Nothing,Int}
    emission::Union{Nothing,BranchEmission}
end

SegmentSource(rank, symbol, age, law_age, symbol_age, surface_age, position) =
    SegmentSource(rank, symbol, age, law_age, symbol_age, surface_age, position, nothing)

include("workshop_geometry.jl")

struct StageSkeleton
    points::Vector{Makie.Point3f}
    production::Vector{Int}  # per segment, from the MTG axis that owns it
    sites::Dict{BearingPath,Int}  # counts per botanical address when comparing runs
    segment_sites::Vector{BearingPath}
    sources::Vector{SegmentSource}
    placements::Vector{OrganPlacement}
end

StageSkeleton() = StageSkeleton(Makie.Point3f[], Int[], Dict{BearingPath,Int}(), BearingPath[], SegmentSource[], OrganPlacement[])

function _bearing_paths(axes, founder_id)
    paths = Dict(founder_id => BearingStep[])
    # Bearer axes exist before their children and therefore have smaller MTG IDs.
    for axis in sort(axes; by=AMAPSim.node_id)
        AMAPSim.node_id(axis) == founder_id && continue
        bearer = axis[:BearerAxisID]
        haskey(paths, bearer) || continue
        step = (production=axis[:LateralProductionIndex], fate=axis[:BranchingType],
            rank=axis[:BearerAxisInternodeIndex], slot=axis[:WhorlSlot])
        any(isnothing, step) && continue
        path = copy(paths[bearer])
        push!(path, step)
        paths[AMAPSim.node_id(axis)] = path
    end
    return paths
end

function _axis_frames(parameters, stages, seed; compare_sites=false)
    plant = AMAPSim.generate_plant(parameters; stage=0, seed)
    next_whole = 0
    previous_stage = 0.0
    return map(stages) do stage
        isfinite(stage) && stage >= previous_stage || throw(ArgumentError("Stages must be finite and nondecreasing from zero."))
        previous_stage = stage
        # Reconstruction records the random orientation of newly formed axes on the MTG.
        # Realize these orientations at the same whole stages for every viewing range.
        while next_whole <= stage
            AMAPSim.advance_to!(plant.simulation, next_whole)
            AMAPSim.build_geometry!(plant)
            next_whole += 1
        end
        topology = plant.topology
        if !isinteger(stage)
            AMAPSim.advance_to!(plant.simulation, stage)
            # An extra view between two whole stages must not commit an orientation.
            topology = deepcopy(topology)
            AMAPSim.build_geometry!(topology; parameters)
        end
        root = topology.plant
        axes = AMAPSim.traverse(root, identity; symbol=:Axis, type=typeof(root))
        origin = Dict(AMAPSim.node_id(axis) => something(axis[:LateralProductionIndex], -1)
            for axis in axes)
        founder_id = AMAPSim.node_id(topology.axis)
        origin[founder_id] = 0
        # _refresh_axis_organ_dimensions! calls internode_dimensions with
        # _axis_initial_reference_age, including on axes with Leaf products.
        ages = Dict(AMAPSim.node_id(a) => AMAPSim._axis_initial_reference_age(a) + 1 for a in axes)
        emissions = Dict(AMAPSim.node_id(a) => BranchEmission((a[:BranchEmissionAge] + 1,
            a[:BranchEmissionPosition] + 1, a[:BranchEmissionZone], a[:BranchEmissionLaw]))
            for a in axes if !isnothing(a[:BranchEmissionLaw]))
        paths = compare_sites ? _bearing_paths(axes, founder_id) : nothing
        frame = StageSkeleton()
        unspecified = BearingStep[]
        rows = AMAPSim.geometry_table(topology)
        organ_nodes = AMAPSim.traverse(root, identity; symbol=[:Internode, :Leaf], type=typeof(root))
        organs = Dict(AMAPSim.node_id(n) => n for n in organ_nodes)
        for row in rows
            push!(frame.points, Makie.Point3f(row.base_x, row.base_y, row.base_z),
                Makie.Point3f(row.tip_x, row.tip_y, row.tip_z))
            push!(frame.production, origin[row.axis_id])
            organ = organs[row.organ_id]
            rank = row.organ_symbol === :Leaf ? AMAPSim._internode_axis_index_value(organ) : row.axis_internode_index
            age = ages[row.axis_id]
            gu_age = AMAPSim._geometry_reference_age(organ, age - 1)
            symbol_age = trunc(Int, gu_age) + 1
            position = organ[:GeometryPosition]
            push!(frame.sources, SegmentSource(rank, row.organ_symbol, age, age, symbol_age,
                gu_age + 1, isnothing(position) ? nothing : position + 1, get(emissions, row.axis_id, nothing)))
            push!(frame.placements, _organ_placement(parameters, organ, row, symbol_age))
            if !isnothing(paths)
                path = get(paths, row.axis_id, unspecified)
                push!(frame.segment_sites, path)
                frame.sites[path] = get(frame.sites, path, 0) + 1
            end
        end
        frame
    end
end

function _segment_groups(frame, selected, differences)
    other, highlighted, changed = Int[], Int[], Int[]
    changed_sites = Set(differences)
    for (i, production) in pairs(frame.production)
        output = if production != selected
            other
        elseif !isempty(changed_sites) && frame.segment_sites[i] in changed_sites
            changed
        else
            highlighted
        end
        push!(output, i)
    end
    return other, highlighted, changed
end

function _group_points(frame, group)
    points = Makie.Point3f[]
    sizehint!(points, 2 * length(group))
    for i in group
        push!(points, frame.points[2i-1], frame.points[2i])
    end
    return points
end

_production_segments(frame, selected, differences) =
    map(g -> _group_points(frame, g), _segment_groups(frame, selected, differences))

# Makie picks the endpoint index (2, 4, …) within this colored Linesegments plot.
# The mesh already highlights a picked organ. Draw the blue line only for
# organs represented by a line in the current view.
function _picked_line_points(frame, groups, picked)
    any(group -> picked in group, groups) || return Makie.Point3f[]
    return frame.points[2picked-1:2picked]
end

function _picked_segment(groups, layer, endpoint)
    iseven(endpoint) && endpoint >= 2 && layer in eachindex(groups) || return nothing
    i = endpoint ÷ 2
    return checkbounds(Bool, groups[layer], i) ? groups[layer][i] : nothing
end

function _changed_sites(current, baseline, selected)
    sites = union(keys(current.sites), keys(baseline.sites))
    filter!(sites) do path
        !isempty(path) && last(path).production == selected &&
            get(current.sites, path, 0) != get(baseline.sites, path, 0)
    end
    return sort!(collect(sites))
end

const _BRANCH_FATES = Dict("immediate"=>"immediate", "delayed_type_1"=>"delayed type 1",
    "delayed_type_2"=>"delayed type 2", "cycle_delayed"=>"end of cycle",
    "traumatic"=>"traumatic")

function _attachment_label(parameters, path)
    function label(step)
        name = parameters.lateral_productions[step.production].name
        fate = get(_BRANCH_FATES, step.fate, step.fate)
        return "rank $(step.rank) → $name ($fate, whorl slot $(step.slot))"
    end
    return "Founding axis · " * join(label.(path), " · ")
end

function _site_differences(parameters, current, baseline, selected, paths)
    (isnothing(baseline) || selected <= 0) && return DOM.div()
    isempty(paths) && return DOM.p("The counts match at every site of this production.")
    rows = map(Iterators.take(paths, 12)) do path
        address = _attachment_label(parameters, path)
        DOM.li(address, DOM.strong(" · $(get(baseline.sites, path, 0)) → $(get(current.sites, path, 0))"))
    end
    caption = length(paths) == 1 ? "1 changed site" : "$(length(paths)) changed sites"
    extra = length(paths) > 12 ? " · showing the first 12" : ""
    return DOM.details(DOM.summary(caption * extra),
        DOM.p("The path starts at the founding axis and gives the insertion rank and whorl position on each bearing axis. Counts run from starting model to current model."),
        DOM.ul(rows...); class="ra-sites")
end

function _stage_counts(parameters, current, baseline, selection)
    ids = collect(0:length(parameters.lateral_productions))
    if -1 in current.production || (!isnothing(baseline) && -1 in baseline.production)
        push!(ids, -1)
    end
    header = ["Segment origin"]
    isnothing(baseline) || push!(header, "Starting model")
    push!(header, "Current model")
    rows = map(ids) do id
        name = id == 0 ? "Founding axis" : id == -1 ? "Unspecified origin" :
            parameters.lateral_productions[id].name
        counts = isnothing(baseline) ? () : (count(==(id), baseline.production),)
        active = id == selection[]
        button = DOM.button(name; type="button", var"aria-pressed"=string(active))
        DOM.tr(DOM.th(button; scope="row"), (DOM.td(string(n)) for n in counts)...,
            DOM.td(string(count(==(id), current.production)));
            class=active ? "ra-selected-production" : "", var"data-origin"=string(id),
            onclick=js"() => $(selection).notify($id)")
    end
    return DOM.table(DOM.thead(DOM.tr(DOM.th.(header)...)), DOM.tbody(rows...);
        class="ra-table ra-counts", ariaLabel="Visible segments by production")
end

function _fit_stages!(axis, batches)
    lower, upper = _organ_view_bounds(batches)
    isfinite(lower[1]) || return
    limits = map(1:3) do k
        lo, hi = lower[k], upper[k]
        margin = max((hi-lo) * 0.06, 0.01)
        (lo - margin, hi + margin)
    end
    Makie.limits!(axis, limits...)
end

function _capture_stages(first_stage, last_stage)
    all(s -> isfinite(s) && s >= 0, (first_stage, last_stage)) ||
        throw(ArgumentError("Enter a nonnegative number for both Start stage and End stage."))
    last_stage >= first_stage || throw(ArgumentError("End stage must be at or after Start stage."))
    stages = Float64[first_stage]
    if first_stage < last_stage
        append!(stages, (floor(first_stage) + 1):(ceil(last_stage) - 1))
        push!(stages, last_stage)
    end
    return stages
end

function _capture_stages(list::AbstractString)
    stages = Float64[]
    for token in split(list, ','; keepempty=true)
        stage = tryparse(Float64, strip(token))
        if isnothing(stage) || !isfinite(stage) || stage < 0
            throw(ArgumentError("Enter nonnegative stages separated by commas, for example 0, 2.5, 4."))
        end
        if !isempty(stages) && stage <= last(stages)
            throw(ArgumentError("List the stages in increasing order, with each stage entered once."))
        end
        push!(stages, stage)
    end
    return stages
end

function _emission_family(law)
    return only(first(option) for option in _LATERAL_FATES
        if any(spec -> spec.name == law, _lateral_rules(first(option))))
end

function _second_delayed_law(law)
    law === :delayed_initial_state_0_probability && return :delayed_initial_state_1_probability
    law === :delayed_state_0_stay_probability && return :delayed_state_0_to_1_probability
    law === :delayed_state_1_stay_probability && return :delayed_state_1_to_0_probability
    return :delayed_state_2_to_0_probability
end

function _simulation_panel(session, draft, source, selected_production, errors, historical_replay,
        inspect_axis_rule, inspect_surface, inspect_symbol, inspect_production)
    seed = TextField("1"; ariaLabel="Seed")
    stage_mode = Dropdown(["Range", "Specific stages"]; ariaLabel="Stages to display")
    use_range = map(==("Range"), session, stage_mode.value)
    first_stage = NumberInput(0.0; min=0, step="any", ariaLabel="Start stage")
    last_stage = NumberInput(2.0; min=0, step="any", ariaLabel="End stage")
    stage_list = TextField("0, 3, 4"; ariaLabel="Stage list")
    historical_mode = "Historical AMAPsim (LP64)"
    julia_mode = "Julia architecture (PlantSimEngine)"
    modes = isnothing(historical_replay) ? [julia_mode] : [historical_mode, julia_mode]
    engine = Dropdown(modes; ariaLabel="Simulation engine")
    start = Dropdown(["Whole plant", "Subtree"]; ariaLabel="Starting point")
    start_age = NumberInput(1.0; min=1, step=1, ariaLabel="Starting physiological age")
    compare = Checkbox(false; ariaLabel="Compare with starting model")
    displayed = Dropdown(["Current model", "Starting model"]; ariaLabel="Displayed model")
    step = Dropdown(["—"]; ariaLabel="Displayed stage")
    times = Ref(Float64[])
    frames = Ref(StageSkeleton[])
    baseline = Ref(StageSkeleton[])
    generation = Ref(0)
    counts = Observable(DOM.div())
    site_summary = Observable(DOM.div())
    count_panel = DOM.div(counts)
    # Keep the focused button in the document when a row is chosen by keyboard.
    onjs(session, selected_production, js"""id => {
        for (const row of $(count_panel).querySelectorAll('tr[data-origin]')) {
            const active = Number(row.dataset.origin) === id;
            row.classList.toggle('ra-selected-production', active);
            row.querySelector('button').setAttribute('aria-pressed', String(active));
        }
    }""")
    segments = Observable(Makie.Point3f[])
    highlighted = Observable(Makie.Point3f[])
    changed = Observable(Makie.Point3f[])
    figure = Makie.Figure(size=(620, 420))
    axis = Makie.Axis3(figure[1, 1]; aspect=:data, xlabel="x (cm)", ylabel="y (cm)", zlabel="z (cm)")
    plots = (Makie.linesegments!(axis, segments; color=:darkgreen, linewidth=2),
        Makie.linesegments!(axis, highlighted; color=:darkorange2, linewidth=3),
        Makie.linesegments!(axis, changed; color=:purple3, linewidth=5))
    preview = Ref{Any}(nothing)
    picked_symbol = Observable(0)
    show_highlights = Checkbox(false; ariaLabel="Highlight selected row in 3D")
    picked_points = Observable(Makie.Point3f[])
    picked_plot = Makie.linesegments!(axis, picked_points; color=:dodgerblue, linewidth=6)
    visible_frame = Ref{Union{Nothing,StageSkeleton}}(nothing)
    visible_draft = Ref{Union{Nothing,AxisDraft}}(nothing)
    visible_groups = Ref((Int[], Int[], Int[]))
    line_groups = Ref((Int[], Int[], Int[]))
    view_mode = Dropdown(["Skeleton", "Organ surfaces"]; ariaLabel="Geometry")
    show_leaves = Checkbox(true; ariaLabel="Show leaves")
    surfaces = _surface_view(axis)
    selected_segment = Ref{Union{Nothing,Int}}(nothing)
    inspection = Observable(DOM.div())
    inspect_law = Observable(0)
    on(session, inspect_law) do index
        i = selected_segment[]
        isnothing(i) && return
        info = visible_frame[].sources[i]
        if index in (0,-1,-2)
            production = visible_frame[].production[i]
            event = info.emission
            isnothing(event) && return
            law = index == -1 ? :axillary_probability :
                index == -2 ? _second_delayed_law(event.law) : event.law
            inspect_production(production, (; event..., law))
        elseif index == 14
            inspect_symbol(info.symbol_age)
        elseif index in (94,95) && !isnothing(info.position)
            inspect_surface(index, info.surface_age, info.position)
        elseif index in (115,116) && !isnothing(info.rank)
            inspect_axis_rule(index, info.law_age)
        end
    end
    law_button(i, label) = DOM.button(label; type="button", onclick=js"() => $(inspect_law).notify($i)")
    function clear_pick!()
        preview[] = nothing
        picked_symbol[] = 0
        picked_points[] = Makie.Point3f[]
        selected_segment[] = nothing
        inspection[] = DOM.div()
    end
    Makie.register_interaction!(axis, :inspect_segment) do event::Makie.MouseEvent, ax
        event.type == Makie.MouseEventTypes.leftclick || return Makie.Consume(false)
        frame = visible_frame[]
        isnothing(frame) && return Makie.Consume(false)
        _guard(errors) do
            plot, endpoint = Makie.pick(figure.scene, Makie.events(ax.scene).mouseposition[], 4)
            layer = findfirst(p -> p === plot, plots)
            i = plot === picked_plot ? selected_segment[] :
                plot === surfaces.plot ? surfaces.pick_vertex(endpoint) :
                isnothing(layer) ? nothing : _picked_segment(line_groups[], layer, endpoint)
            isnothing(i) && return
            preview[] = nothing
            selected_segment[] = i
            show_stage(nothing; refresh_table=false)
            surfaces.recolor!(visible_groups[], i)
            picked_points[] = _picked_line_points(frame, line_groups[], i)
            info = frame.sources[i]
            original = displayed.value[] == "Starting model" && !isempty(baseline[])
            d = original ? source[] : draft[]
            production = frame.production[i]
            owner = production > 0 ? d.parameters.lateral_productions[production].name :
                production == 0 ? "Founding axis" : "Unspecified origin"
            rank = isnothing(info.rank) ? "unranked" : "rank $(info.rank) on its axis"
            age = isinteger(info.law_age) ? string(Int(info.law_age)) : string(info.law_age)
            birth = info.axis_age == info.law_age ? "" : " · starting age of axis $(info.axis_age)"
            role = get(d.product_symbols, production, nothing)
            p = frame.placements[i]
            picked_symbol[] = p.symbol_id
            lib = _workshop_shape_library(d)
            _, leaf = _organ_shape(lib, d.product_symbols, frame, i)
            name = leaf ? "Leaf" : "Internode"
            transverse = leaf ? "transverse scale" : "diameter"
            cm(x) = string(round(Float64(x); sigdigits=6), " cm")
            length_cm = sqrt(sum(abs2, frame.points[2i] - frame.points[2i-1]))
            path = isempty(frame.segment_sites) ? nothing : frame.segment_sites[i]
            intro = DOM.div(DOM.strong("$name · $owner · $rank"),
                DOM.p("Length $(cm(length_cm)) · Base $transverse $(cm(p.bottom)) · Tip $transverse $(cm(p.top))"),
                isnothing(role) ? DOM.span() : DOM.p("PlantSimEngine role · $role"),
                isnothing(path) || isempty(path) ? DOM.span() : DOM.p(_attachment_label(d.parameters, path)))
            dimensions = isnothing(info.rank) ?
                DOM.p("This founding organ takes its dimensions from the founding axis settings.") :
                DOM.div(DOM.p("FPA age for initial length and diameter · $age$birth"),
                    law_button(115, "Open initial length curve"), law_button(116, "Open initial diameter curve"))
            ratios = isnothing(info.position) ? DOM.span() :
                DOM.div(DOM.p("Dimension ratios · FPA age $(info.surface_age) · position $(info.position)"),
                    law_button(94, "Inspect length ratio"), law_button(95, "Inspect diameter ratio"))
            event = info.emission
            emission = if isnothing(event) || production <= 0
                DOM.span()
            else
                family = _emission_family(event.law)
                markov = d.parameters.lateral_productions[production].branching_models[_lateral_model_slot(family)] == AMAPSim.MarkovModel
                DOM.div(DOM.p("Branch emission · bearer FPA age $(event.age) · position $(event.position)"),
                    law_button(0, markov ? "Open branching law" : "Open semi-Markov settings"),
                    markov && family === :delayed ? law_button(-2, "Open other transition law") : DOM.span(),
                    law_button(-1, "Open axillary probability"))
            end
            symbol_name = get(Dict(_organ_symbol_choices(d)), p.symbol_id, "Simulated organ")
            inspection[] = DOM.div(intro,
                original ? DOM.p("This organ belongs to the starting model. Calibration links open the current model.") : DOM.span(),
                emission, dimensions, ratios, DOM.p("Drawing symbol $(p.symbol_id) · FPA age $(info.symbol_age) · $symbol_name"),
                law_button(14, "Inspect drawing symbol"),
                DOM.button("Edit shape and material"; type="button",
                    onclick=js"""() => {
                        const editor = document.getElementById('ra-appearance');
                        editor.querySelector('input')?.focus({preventScroll: true});
                        editor.scrollIntoView({block: 'nearest'});
                    }"""))
        end
        return Makie.Consume(false)
    end
    status = Observable("Choose the stages to display and select Simulate.")
    function show_stage(_; refresh_table=true)
        i = findfirst(==(step.value[]), times[])
        isnothing(i) && return
        current = frames[][i]
        original = isempty(baseline[]) ? nothing : baseline[][i]
        frame = displayed.value[] == "Starting model" && !isnothing(original) ? original : current
        selected = selected_production[]
        differences = isnothing(original) || selected <= 0 ? BearingPath[] : _changed_sites(current, original, selected)
        d = displayed.value[] == "Starting model" && !isnothing(original) ? source[] : draft[]
        (visible_frame[] === frame && visible_draft[] === d) || clear_pick!()
        visible_frame[] = frame
        visible_draft[] = d
        visible_groups[] = _segment_groups(frame, show_highlights.value[] ? selected : -2, differences)
        enabled = view_mode.value[] == "Organ surfaces"
        line_groups[] = surfaces.render!(frame, d, visible_groups[], selected_segment[], enabled, show_leaves.value[], preview[])
        picked = selected_segment[]
        if !isnothing(picked)
            picked_points[] = _picked_line_points(frame, line_groups[], picked)
        end
        segments[], highlighted[], changed[] = map(g -> _group_points(frame, g), line_groups[])
        refresh_table && (counts[] = _stage_counts(draft[].parameters, current, original, selected_production))
        site_summary[] = _site_differences(draft[].parameters, current, original, selected, differences)
        status[] = "Stage $(times[][i]) · $(length(frame.production)) segments"
    end
    on(v -> show_stage(v; refresh_table=false), session, selected_production)
    for observable in (view_mode.value, show_leaves.value)
        on(v -> _guard(() -> show_stage(v; refresh_table=false), errors), session, observable)
    end
    for obs in (step.value, displayed.value)
        on(show_stage, session, obs)
    end
    function invalidate(_)
        generation[] += 1
        times[] = Float64[]
        frames[] = StageSkeleton[]
        baseline[] = StageSkeleton[]
        displayed.option_index[] = 1
        step.option_index[] = 1
        step.options[] = Any["—"]
        segments[], highlighted[], changed[] = Makie.Point3f[], Makie.Point3f[], Makie.Point3f[]
        visible_frame[] = nothing
        visible_draft[] = nothing
        surfaces.reset!()
        clear_pick!()
        counts[] = DOM.div()
        site_summary[] = DOM.div()
        status[] = "Settings changed. Select Simulate to update the stages."
    end
    last_zones = Ref((draft[].disabled_zones,draft[].disabled_mechanisms,draft[].branch_states,draft[].simple_productions))
    last_sections = Ref(draft[].disabled_branch_sections)
    last_parameters = Ref{AMAPSim.AMAPSimParameters}(draft[].parameters)
    on(session, draft) do d
        if (d.disabled_zones,d.disabled_mechanisms,d.branch_states,d.simple_productions) == last_zones[] && d.disabled_branch_sections == last_sections[] && d.parameters === last_parameters[] && !isempty(frames[])
            # Names, roles and drawing libraries can change on an already simulated plant.
            clear_pick!()
            _guard(() -> show_stage(nothing; refresh_table=false), errors)
        else
            last_zones[] = (d.disabled_zones,d.disabled_mechanisms,d.branch_states, d.simple_productions)
            last_sections[] = d.disabled_branch_sections
            last_parameters[] = d.parameters
            invalidate(nothing)
        end
    end
    for obs in (stage_mode.value, first_stage.value, last_stage.value, stage_list.value,
                seed.value, start.value, start_age.value, compare.value, engine.value)
        on(invalidate, session, obs)
    end
    simulate = _button(session, "Simulate"; class="ra-primary") do _
        _guard(errors) do
            generation[] += 1
            token = generation[]
            requested = if use_range[]
                _capture_stages(first_stage.value[], last_stage.value[])
            else
                _capture_stages(stage_list.value[])
            end
            parsed_seed = parse(UInt64, strip(seed.value[]))
            replay = engine.value[] == historical_mode ? historical_replay : _axis_frames
            trial = start.value[] == "Subtree"
            age = trial ? Int(start_age.value[]) : 1
            parameters(d) = trial ? _axis_trial_parameters(d, age) : d.parameters
            candidate, original, compare_sites = _effective_branch_draft(draft[]), _effective_branch_draft(source[]), compare.value[]
            if compare_sites
                original_names = [p.name for p in original.parameters.lateral_productions]
                candidate_names = [p.name for p in candidate.parameters.lateral_productions]
                if length(candidate_names) < length(original_names) ||
                        candidate_names[1:length(original_names)] != original_names
                    status[] = "The production list has changed. Turn off Compare with starting model to simulate the current model."
                    return
                end
            end
            status[] = "Simulating stages…"
            result = try
                newframes = replay(parameters(candidate), requested, parsed_seed; compare_sites)
                reference = if !compare_sites
                    StageSkeleton[]
                elseif candidate.bytes == original.bytes
                    newframes
                else
                    replay(parameters(original), requested, parsed_seed; compare_sites=true)
                end
                (newframes, reference)
            catch
                token == generation[] && (status[] = "Simulation failed.")
                rethrow()
            end
            token == generation[] || return
            newframes, reference = result
            _fit_stages!(axis, ((newframes, candidate), (reference, original)))
            times[], frames[], baseline[] = requested, newframes, reference
            # Bonito selects the first option when rebuilding a menu in the browser.
            step.option_index[] = 1
            step.options[] = Any[Iterators.reverse(requested)...]
            show_stage(nothing)
        end
    end
    trial_age = DOM.div(_field("Starting age of subtree", start_age);
        style=map(s -> s == "Subtree" ? "display:block" : "display:none", session, start.value))
    which = DOM.div(_field("Displayed model", displayed);
        style=map(b -> b ? "display:block" : "display:none", session, compare.value))
    availability = map(session, draft, engine.value) do d, mode
        n = length(d.parameters.lateral_productions)
        if mode == historical_mode && n > 3
            return DOM.p("This FPA contains $n lateral productions. Historical replay supports up to three. Choose $julia_mode for this plant.")
        end
        return DOM.span()
    end
    engine_help = map(session, engine.value) do mode
        mode == historical_mode ?
            "Replays the original AMAPsim random sequence and organ geometry. Choose this to reproduce a C++ simulation." :
            "Grows the plant in Julia using PlantSimEngine and reconstructs its geometry from the resulting tree. Its random sequence can produce a different plant at the same seed. To simulate photosynthesis or carbon allocation, add those processes in a coupled PlantSimEngine scenario."
    end
    range_fields = DOM.div(_field("Start stage", first_stage), _field("End stage", last_stage);
        style=map(b -> b ? "display:contents" : "display:none", session, use_range))
    list_field = DOM.div(_field("Stage list", stage_list);
        style=map(b -> b ? "display:none" : "display:contents", session, use_range))
    stage_help = map(session, use_range) do ranged
        ranged ? "Growth starts at stage 0. The viewer keeps both endpoints and each whole stage between them." :
            "Enter stages in increasing order, separated by commas. Use a decimal point for fractions. Growth starts at stage 0 and the viewer keeps only the listed stages."
    end
    on(session, show_highlights.value) do _
        isempty(frames[]) || show_stage(nothing; refresh_table=false)
    end
    appearance = _organ_appearance_editor(session, draft, frames, step.options, picked_symbol, a -> begin
        i = selected_segment[]
        isnothing(i) && return
        displayed.value[] == "Starting model" && return
        preview[] = (; index=i, appearance=a)
        view_mode.option_index[] = 2
        show_stage(nothing; refresh_table=false)
    end, () -> begin
        displayed.option_index[] = 1
        show_highlights.value[] = false
        view_mode.option_index[] = 2
        show_leaves.value[] = true
        isempty(frames[]) || _fit_stages!(axis, ((frames[], draft[]), (baseline[], source[])))
    end)
    controls = DOM.div(
        DOM.div(_field("Simulation engine", engine), _field("Starting point", start), trial_age; class="ra-tools"), DOM.p(engine_help; class="ra-engine-help"), availability,
        DOM.div(_field("Stages to display", stage_mode), range_fields, list_field, _field("Seed", seed); class="ra-tools"),
        DOM.p(stage_help),
        DOM.div(DOM.label(compare, " Compare with starting model"), simulate; class="ra-tools"),
        DOM.div(_field("Displayed stage", step), which, status; class="ra-tools"),
        DOM.div(_field("Geometry", view_mode), DOM.label(show_leaves, " Show leaves";
            style=map(v -> v == "Organ surfaces" ? "" : "display:none", session, view_mode.value)),
            surfaces.notice; class="ra-tools"),
        DOM.div(DOM.label(show_highlights, " Highlight selected row in 3D"), count_panel), site_summary, DOM.p("Click an organ in the 3D view to inspect its dimensions, position-dependent ratios and drawing symbol."),
        DOM.div(inspection; class="ra-segment-inspection", role="status"),
        DOM.p("Purple marks sites where the organ count changed. To inspect a missing organ, display the model it came from.";
            style=map(b -> b ? "" : "display:none", session, compare.value)))
    return DOM.section(DOM.h2("Architectural simulation"),
        DOM.div(controls, DOM.div(DOM.div(figure; class="ra-view"), appearance); class="ra-simulation"); class="ra-panel")
end
