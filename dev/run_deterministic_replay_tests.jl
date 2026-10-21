"""Focused test entry point; invoke in a Julia process controlled by Kaimon."""
module AMAPSimReplayTests

using AMAPSim
import Distributions
using Test
using TestItemRunner

"""Run byte-identical test copies without scanning unrelated source/docs files."""
function run_tests(; verbose=true)
    root = pkgdir(AMAPSim)
    files = ("test-deterministic-replay.jl", "test-binomial-replay.jl", "test-mixed-replay.jl",
             "test-short-profile-replay.jl", "test-residence-profile-replay.jl",
             "test-axillary-profile-replay.jl",
             "test-stage2-profile-replay.jl",
             "test-interpolated-axillary-profile-replay.jl",
             "test-categorical-profile-replay.jl",
             "test-rauh-stage2-profile-replay.jl",
             "test-rauh-stage2-extended-profile-replay.jl",
             "test-rauh-stage2-state-replay.jl",
             "test-rauh-lp23-zero-replay.jl",
             "test-merisier-stage2-state-replay.jl",
             "test-rauh-stage2-final-state.jl",
             "test-pruning-clock-rounding.jl",
             "test-distribution-preparation.jl")
    return mktempdir() do directory
        # TestItemRunner uses the project name for its testset. The active test
        # environment and loaded AMAPSim package remain the real project.
        write(joinpath(directory, "Project.toml"), "name = \"AMAPSim\"\n")
        for file in files
            source = joinpath(root, "test", file)
            destination = joinpath(directory, file)
            cp(source, destination)
            read(source) == read(destination) || error("test copy differs: $file")
        end
        started = time_ns()
        tests = TestItemRunner.run_tests(directory; verbose)
        return (; counts=Test.get_test_counts(tests), seconds=(time_ns()-started)/1e9)
    end
end

end # module

if abspath(PROGRAM_FILE) == @__FILE__
    println("Julia=", VERSION, " source=", pathof(AMAPSimReplayTests.AMAPSim),
            " project=", Base.active_project())
    println("Distributions=", Base.pkgversion(AMAPSimReplayTests.Distributions),
            " TestItemRunner=", Base.pkgversion(AMAPSimReplayTests.TestItemRunner))
    flush(stdout)
    result = AMAPSimReplayTests.run_tests()
    println("FOCUSED_SECONDS=", result.seconds)
    println("COUNTS=", result.counts)
end
