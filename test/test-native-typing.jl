@testitem "Native ordinary execution keeps concrete inference boundaries" begin
    include(joinpath(@__DIR__, "native_typing_checks.jl"))
    NativeTypingChecks.run_checks()
end
