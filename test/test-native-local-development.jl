@testitem "Native local development preserves the architectural reference mode" begin
    include(joinpath(@__DIR__,"native_local_development_checks.jl"))
    NativeLocalDevelopmentChecks.run_checks()
end
