module SharedApicalPlanChecks
using AMAPSim, Random, Test
const FIELDS=(
    :reference_age,:starts_growth_unit,:starts_cycle,:growth_unit_sympody,:cycle_sympody,
    :starts_neoformed_zone,:creates_test_site,:zone_kind,:zone_test_index,:realized,
    :cycle_ended,:growth_unit_ended,:axis_ended,:mortality_position,:mortality_death_position,
    :survived,:bud_died,:cycle_tail_test_count,:cycle_tail_survival_test_count,
    :theoretical_growth_unit_test_count,:theoretical_growth_unit_end_time,
    :theoretical_growth_unit_duration,:branch_position,:branching_zone_index,
    :bearer_axis_internode_index,:immediate_branches,:floating_cleanup_lateral_indices,:next_time,
)
function run_checks()
    parameters=AMAPSim.read_parameters(joinpath(pkgdir(AMAPSim),"test","fixtures","native_arena","branch46.fpa"))
    @testset "Shared apical result preserves generic default clocks" begin
        for T in (Float32,Float64)
            topology=AMAPSim.build_initial_topology(parameters)
            rng=Xoshiro(17)
            state=AMAPSim._initialize_apical_bud_state(rng,parameters,topology.bud,T)
            time=state.time_per_test
            plan=AMAPSim._plan_apical_test!(state,rng,parameters,time,0,0,0.0,
                false,nothing,topology.axis,nothing,time)
            @test plan isa AMAPSim.ApicalPlan
            @test propertynames(plan)==FIELDS
            @test plan.reference_age isa Float64 # Existing VigorState policy.
            @test plan.theoretical_growth_unit_end_time isa T
            @test plan.next_time===nothing || plan.next_time isa T
            @test isconcretetype(typeof(plan))
            stopped=merge(plan,(next_time=nothing,))
            @test stopped.next_time===nothing
            @test stopped.immediate_branches===plan.immediate_branches
            @test stopped.floating_cleanup_lateral_indices===plan.floating_cleanup_lateral_indices
            mixed=merge(plan,(theoretical_growth_unit_duration=Float32(0.125),next_time=T(0.25)))
            @test mixed.theoretical_growth_unit_duration isa Float32
            @test mixed.next_time isa T
            @test mixed.immediate_branches===plan.immediate_branches
            @test_throws ArgumentError merge(plan,(unknown_scientific_field=1,))
        end
    end
    nothing
end
end
