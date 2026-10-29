@testitem "Native cached carbon policy preserves resource and botanical contracts" begin
    include(joinpath(@__DIR__, "native_carbon_policy_checks.jl"))
    NativeCarbonPolicyChecks.run_checks()
end
