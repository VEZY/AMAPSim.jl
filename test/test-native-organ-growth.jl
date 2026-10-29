@testitem "Native potential and realized organ geometry remain distinct" begin
    include(joinpath(@__DIR__, "native_organ_growth_checks.jl"))
    NativeOrganGrowthChecks.run_checks()
end
