# Management modifies the living topology at explicit development boundaries.
# Geometry and its random streams never trigger a cut.
function _register_management!(r)
    column(unit,label) = ModelParameterSpec(AbstractVector;unit,description=label)
    _profile_model!(r,"AMAPSim.AxisThinning@1",ProfileModel{:management,:thinning},(
        cuts_enabled=ModelParameterSpec(Bool; default=true, description="Apply dated cuts during development"),
        cut_times=column("development_time","Positive intervention dates, in increasing order (ties allowed)"),
        cut_ages=column("physiological_age","Initial physiological age of lateral axes to remove"),
        cut_first_ranks=column("rank","First included basal internode rank on the bearer axis"),
        cut_last_ranks=column("rank","Last included basal internode rank on the bearer axis"),
        cut_slots=column("index","Whorl member, zero selects the entire whorl"),
    ))
end

function _check_management(m)
    t = m.cut_times
    !isempty(t) && all(x -> x isa Real && !(x isa Bool) && isfinite(x) && x>0,t) && issorted(t) ||
        throw(ArgumentError("cut_times must be sorted, finite and positive"))
    for v in (m.cut_ages, m.cut_first_ranks, m.cut_last_ranks, m.cut_slots)
        length(v)==length(t) && all(x -> x isa Integer && !(x isa Bool) && x>=0,v) ||
            throw(ArgumentError("Supply one nonnegative integer per intervention in each cut column"))
    end
    all(>(0),m.cut_ages) && all(>(0),m.cut_first_ranks) &&
        all(m.cut_first_ranks .<= m.cut_last_ranks) ||
        throw(ArgumentError("Positive cut ages and ordered, one-based bearer ranks required"))
end

const _CutRecord = @NamedTuple{time::Float64, rule::Int, axis_id::Int, bearer_id::Int,
    rank::Int, slot::Int, age::Int, axes_removed::Int, events_cancelled::Int}

"""Return a copy of the successful cut log. Rule zero denotes an explicit call to `prune_axis!`."""
function management_table(p::ProfiledPlant)
    attrs = MultiScaleTreeGraph.node_attributes(p.result.topology.plant)
    copy(get(attrs,:AxisCutLog,_CutRecord[]))
end

function _cut_axis!(p,axis,rule)
    root = p.result.topology.plant
    status = PlantSimEngine.model_status(p.result.model,root)
    attrs = MultiScaleTreeGraph.node_attributes(axis)
    get(attrs,:BearerAxisID,nothing) isa Integer || throw(ArgumentError("Cannot remove the main axis"))
    site = (Float64(status.development_time),rule,node_id(axis),axis[:BearerAxisID],
            axis[:BearerAxisInternodeIndex],axis[:WhorlSlot],axis[:InitialPhysiologicalAge])
    removed = _remove_axis_subtree!(status,axis,p.result.model)
    p.frame = nothing
    row = _CutRecord((site...,length(removed.removed_axis_ids),removed.cancelled_event_count))
    if !haskey(MultiScaleTreeGraph.node_attributes(root),:AxisCutLog)
        root[:AxisCutLog] = _CutRecord[]
    end
    push!(root[:AxisCutLog],row)
    return row
end

"""
    prune_axis!(plant::ProfiledPlant, axis_id::Integer)

Excise one existing lateral axis and its descendants at the current time.
Cancel queued events of removed buds. Retrieve successful cuts with
`management_table(plant)`. This edits the shared simulation irreversibly.
The FPA governs future growth. Cutting does not initiate replacement buds.
"""
function prune_axis!(p::ProfiledPlant, axis_id::Integer)
    axes = filter(n -> node_id(n)==axis_id && symbol(n)===:Axis,
                  traverse(p.result.topology.plant,identity))
    length(axes)==1 || throw(ArgumentError("Unknown axis $axis_id"))
    axis = only(axes)
    _cut_axis!(p,axis,0)
end

function _scheduled_cuts!(p, target)
    m = p.profile.models.management
    m.cuts_enabled || return
    _prepare_development_targets(p.result.simulation, target) # validate before the first irreversible change
    now = PlantSimEngine.model_status(p.result.model,p.result.topology.plant).development_time
    target = convert(typeof(now),target)
    last_time = now
    for i in eachindex(m.cut_times)
        time = convert(typeof(now),m.cut_times[i])
        now < time <= target || continue
        if last_time != time
            advance_to!(p.result.simulation, time)
            last_time = time
        end
        # Re-read surviving nodes for overlapping rules. A selector may match
        # a whole subtree. Only remove the highest matching axes.
        nodes = traverse(p.result.topology.plant,identity)
        selected = Set{Int}()
        for axis in nodes
            symbol(axis) === :Axis || continue
            attrs = MultiScaleTreeGraph.node_attributes(axis)
            get(attrs,:BearerAxisID,nothing) isa Integer || continue
            axis[:InitialPhysiologicalAge] == m.cut_ages[i] || continue
            m.cut_first_ranks[i] <= axis[:BearerAxisInternodeIndex] <= m.cut_last_ranks[i] || continue
            m.cut_slots[i] in (0,axis[:WhorlSlot]) || continue
            push!(selected,node_id(axis))
        end
        targets = eltype(nodes)[]
        for axis in nodes
            node_id(axis) in selected || continue
            a = parent(axis)
            while !isnothing(a) && !(node_id(a) in selected)
                a = parent(a)
            end
            isnothing(a) && push!(targets,axis)
        end
        for axis in targets
            _cut_axis!(p,axis,i)
        end
    end
end
