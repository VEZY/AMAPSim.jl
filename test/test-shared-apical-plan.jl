@testitem "The shared planner retains clock types and branch references" begin
    include(joinpath(@__DIR__,"shared_apical_plan_checks.jl"))
    SharedApicalPlanChecks.run_checks()
end
