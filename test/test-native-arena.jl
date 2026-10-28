@testitem "Native arena matches independent C++ structure and analytic geometry" begin
    include(joinpath(@__DIR__,"native_arena_checks.jl"))
    NativeArenaFixtures.run_checks()
end
