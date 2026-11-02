"""Private result of one apical planning event, shared by MTG and arena execution.

Keep actual numeric types: the generic scheduler can use Float32 or other Real
clocks independently of the existing Float64 vigor/rhythm fields. Optional values
remain optional; branch vectors are retained by reference. No promotion is
performed by the result constructor.
"""
struct ApicalPlan{R<:Real,E<:Real,D<:Union{Nothing,Real},N<:Union{Nothing,Real},
    B<:AbstractVector,C<:AbstractVector}
    reference_age::R
    starts_growth_unit::Bool
    starts_cycle::Bool
    growth_unit_sympody::Union{Nothing,SympodialTransition}
    cycle_sympody::Union{Nothing,SympodialTransition}
    starts_neoformed_zone::Bool
    creates_test_site::Bool
    zone_kind::Symbol
    zone_test_index::Int
    realized::Bool
    cycle_ended::Bool
    growth_unit_ended::Bool
    axis_ended::Bool
    mortality_position::Int
    mortality_death_position::Union{Nothing,Int}
    survived::Bool
    bud_died::Bool
    cycle_tail_test_count::Int
    cycle_tail_survival_test_count::Int
    theoretical_growth_unit_test_count::Int
    theoretical_growth_unit_end_time::E
    theoretical_growth_unit_duration::D
    branch_position::Int
    branching_zone_index::Int
    bearer_axis_internode_index::Int
    immediate_branches::B
    floating_cleanup_lateral_indices::C
    next_time::N
end

@generated function Base.merge(plan::ApicalPlan, overrides::NamedTuple{N}) where {N}
    names = fieldnames(ApicalPlan)
    all(name -> name in names, N) || return :(
        throw(ArgumentError("unknown ApicalPlan override field"))
    )
    fields = [name in N ? :(getfield(overrides, $(QuoteNode(name)))) : :(getfield(plan, $i))
              for (i, name) in enumerate(names)]
    return :(ApicalPlan($(fields...)))
end
