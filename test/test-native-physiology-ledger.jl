@testitem "Native coupled growth accounts signed carbon exchange" begin
    include(joinpath(@__DIR__, "native_physiology_ledger_checks.jl"))
    NativePhysiologyLedgerChecks.run_checks()
end
