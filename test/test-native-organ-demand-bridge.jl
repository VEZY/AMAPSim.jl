@testitem "Organ-scale PSE demand models drive native expansion through a plant collector" begin
    include(joinpath(@__DIR__, "native_organ_demand_bridge_checks.jl"))
    NativeOrganDemandBridgeChecks.run_checks()
end
