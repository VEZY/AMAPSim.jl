@testitem "Native organ intentions preserve funded botany and defer independently" begin
    include(joinpath(@__DIR__, "native_growth_allocation_checks.jl"))
    NativeGrowthAllocationChecks.run_checks()
end
