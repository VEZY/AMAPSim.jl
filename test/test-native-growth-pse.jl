@testitem "Native PSE growth calls fund organ intentions and settle only realized organs" begin
    include(joinpath(@__DIR__, "native_growth_pse_checks.jl"))
    NativeGrowthPSEChecks.run_checks()
end
