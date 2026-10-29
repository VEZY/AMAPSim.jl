@testitem "Native reference and PSE-controlled coupled growth modes" begin
    include(joinpath(@__DIR__, "native_coupled_modes_checks.jl"))
    NativeCoupledModesChecks.run_checks()
end
