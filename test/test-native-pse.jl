@testitem "Native PSE adapter exposes only declared consumer scales" begin
    include(joinpath(@__DIR__, "native_pse_checks.jl"))
    NativePSEChecks.run_checks()
end
