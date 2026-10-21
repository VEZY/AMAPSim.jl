@testmodule Perf2CompilationFixtures begin
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim),"benchmark","perf2_compilation.jl"))
    const Perf2 = AMAPSimPerf2
end

@testitem "PERF-2 retains exact copied RNG bytes without consuming the live stream" setup=[Perf2CompilationFixtures] begin
    using .Perf2CompilationFixtures: Perf2
    using Random, Serialization, SHA
    rng = Xoshiro(31)
    untouched = copy(rng)
    record = Perf2.rng_record(rng)
    @test record == Perf2.rng_record(rng)
    bytes = hex2bytes(record["serialized_hex"])
    @test record["sha256"] == bytes2hex(sha256(bytes))
    @test record["byte_count"] == length(bytes) > 0
    restored = deserialize(IOBuffer(bytes))
    @test typeof(restored) === typeof(rng)
    @test rand(restored,UInt64,64) == rand(copy(untouched),UInt64,64)
    @test rand(rng,UInt64,64) == rand(untouched,UInt64,64)
    @test Perf2.rng_record(rng)["serialized_hex"] != record["serialized_hex"]
end

@testitem "PERF-2 equality includes full RNG state and outputs while excluding timing metadata" setup=[Perf2CompilationFixtures] begin
    using .Perf2CompilationFixtures: Perf2
    entry = Dict{String,Any}("iteration"=>0,"retained_state_bytes"=>100,
        "state"=>Dict("state_sha256"=>"shape","counts"=>Dict("event_count"=>2),
            "rng_state"=>Dict("sha256"=>"same-hash","serialized_hex"=>"aabb")),
        "output_sha256"=>"tables")
    repeated = deepcopy(entry)
    repeated["iteration"],repeated["retained_state_bytes"] = 5,200
    @test Perf2.equality_fields(entry) == Perf2.equality_fields(repeated)
    repeated["state"]["rng_state"]["serialized_hex"] = "aabc"
    @test Perf2.equality_fields(entry) != Perf2.equality_fields(repeated)
    repeated = deepcopy(entry)
    repeated["output_sha256"] = "different"
    @test Perf2.equality_fields(entry) != Perf2.equality_fields(repeated)
end

@testitem "PERF-2 rejects unreviewed workloads before launching any generation" setup=[Perf2CompilationFixtures] begin
    using .Perf2CompilationFixtures: Perf2
    using SHA
    for (relative,wanted) in values(Perf2.INPUTS)
        @test bytes2hex(sha256(read(joinpath(pkgdir(AMAPSim),relative)))) == wanted
    end
    @static if VERSION >= v"1.11"
        @test_throws ArgumentError Perf2.run_case("unknown")
        @test_throws ArgumentError Perf2.run_case("rauh";stage=1)
        @test_throws ArgumentError Perf2.run_case("rauh";stage=2.0)
        @test_throws ArgumentError Perf2.run_case("rauh";seed=2)
        @test_throws ArgumentError Perf2.run_case("rauh";samples=true)
        @test_throws ArgumentError Perf2.run_case("rauh";mesh=true,geometry=false)
        @test_throws ArgumentError Perf2.run_case("rauh";budget_seconds=0)
    else
        # The opt-in benchmark needs @timed compilation fields from Julia 1.11.
        @test_throws ArgumentError Perf2.run_case("rauh")
    end
end
