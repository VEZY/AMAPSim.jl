@testitem "Original Rauh and Merisier native architecture and geometry" begin
    include(joinpath(@__DIR__,"native_original_checks.jl"))
    NativeOriginalFixtures.run_checks()
end
