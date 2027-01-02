# A local rank clock shared by the products of a phytomer. The FPA owns
# emergence and mature stem dimensions. Only the detached scene is changed.
function _register_coordination!(r)
    duration(label) = ModelParameterSpec(Float64; unit="development_time",
        minimum=0., default=0., description=label)
    _profile_model!(r, "AMAPSim.CoordinatedExpansion@1", ProfileModel{:coordination,:local}, (
        expansion_ages=ModelParameterSpec(AbstractVector; unit="physiological_age",
            description="Physiological ages of the bearing internodes to expand"),
        internode_by_rank=ModelParameterSpec(AbstractVector; unit="fraction",
            description="Internode length fractions at zero, one or more newer local sites"),
        blade_by_rank=ModelParameterSpec(AbstractVector; unit="fraction", default=Float64[],
            description="Blade and petiole fractions outside CohortBlade. Omit for cohort-only targets"),
        internode_duration=duration("Time to full internode extension, zero uses rank alone"),
        blade_duration=duration("Time to full blade and petiole extension, zero uses rank alone"),
    ))
end

_has_cohort(t, pa) = !isnothing(t) && haskey(t,:cohort_ages) && pa in t.cohort_ages

function _check_coordination(models)
    haskey(models.shape,:blade_length_cm) && !haskey(models,:spray) && !haskey(models,:division) ||
        throw(ArgumentError("CoordinatedExpansion requires one undivided ExpandingBlade per leaf"))
    c = models.coordination
    ages = c.expansion_ages
    !isempty(ages) && allunique(ages) && all(x -> x isa Integer && !(x isa Bool) && x > 0, ages) ||
        throw(ArgumentError("Supply unique positive integer expansion_ages"))
    t = get(models,:transition,nothing)
    outside = any(pa -> !_has_cohort(t,pa), ages)
    outside == !isempty(c.blade_by_rank) ||
        throw(ArgumentError("Supply blade_by_rank only when some expansion_ages lack a CohortBlade rule"))
    for name in (:internode_by_rank,:blade_by_rank)
        name === :blade_by_rank && !outside && continue
        v = getproperty(c,name)
        _check_series(v, string(name))
        issorted(v) && last(v) == 1 ||
            throw(ArgumentError("$name must increase monotonically to one"))
    end
end

function _local_expansion!(node, by_id, now, newer, fractions, duration)
    newer >= 0 || throw(ArgumentError("Invalid local rank on organ $(node_id(node))"))
    age = now - _expansion_origin(node, by_id, now)
    g = Float64(fractions[min(newer + 1, length(fractions))])
    if duration > 0
        law = ExpansionLaw(; duration, initial=first(fractions))
        g = max(g, expansion_fraction(law, age))
    end
    node[:NewerSites] = newer
    node[:ExpansionAge] = age
    node[:ExpansionFraction] = g
    return g
end

function _coordinate_stems!(nodes, by_id, c, now)
    for n in nodes
        symbol(n) === :Internode && !_is_runtime_scaffold(n) || continue
        n[:PhysiologicalAge] in c.expansion_ages || continue
        axis = _mtg_owner_axis(n)
        newer = axis[:PhytomerCount] - _internode_axis_index_value(n)
        g = _local_expansion!(n, by_id, now, newer, c.internode_by_rank, c.internode_duration)
        n[:MatureLength] = n[:Length]
        n[:Length] *= g
    end
end

function _coordinate_leaf!(leaf, bearer, c, transition, by_id, now)
    fractions = _has_cohort(transition, bearer[:PhysiologicalAge]) ?
        transition.expansion_by_rank : c.blade_by_rank
    return _local_expansion!(leaf, by_id, now, bearer[:NewerSites], fractions, c.blade_duration)
end
