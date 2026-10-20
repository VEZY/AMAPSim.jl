@testmodule ResidenceProfileReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    include(joinpath(pkgdir(AMAPSim), "dev", "residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay

    # Authored observer-protocol test data, not a C++ scientific oracle. The
    # retained authentic capture is exercised separately once it is published.
    function unit_rows()
        [(event_index=0, axis_id=1, time=0.0, gu_index_zero_based=-1,
          cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=role,
          law_code=3, n=-1.0, p=1.0, d=0, trial_index=1, value=value)
         for (role,value) in ((4,0.25), (5,0.75))]
    end
    function unit_residences(rows=unit_rows())
        [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)),
            Dict{String,Any}("query_reference_age"=>Float64(index-1),
                "current_reference_age"=>0.0, "result"=>0,
                "uniform_count"=>1, "uniform_value"=>row.value))
         for (index,row) in enumerate(rows)]
    end
    function unit_rng(; rows=unit_rows(), residences=unit_residences(rows), context_change=NamedTuple())
        Replay.ResidenceTapeRNG(rows,residences; context_provider=rng -> merge(
            (event_index=0, axis_id=1, time=0.0, gu_index_zero_based=-1,
             cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=rng.role_code),
            context_change))
    end
    function differentiation()
        path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "short_profile_replay",
            "rauh_initialization", "input.fpa")
        if !isfile(path)
            index_root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "short_profile_replay")
            index = TOML.parsefile(joinpath(index_root,"index.toml"))
            path = joinpath(index_root,first(index["cases"])["input"]["path"])
        end
        AMAPSim.read_parameters(path).axis.differentiation
    end
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end
    function call_first!(rng)
        rng.role_code, rng.current_reference_age = 4, 0.0
        AMAPSim._vigor_residence(rng,differentiation(),0.0; policy=AMAPSim.StandardSampling())
    end
    function artifact(root,record)
        Set(keys(record)) == Set(("path","sha256")) || throw(ArgumentError("invalid artifact record"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\',relative) ||
            throw(ArgumentError("artifact must have a relative path"))
        parts = split(relative,'/')
        all(part -> !(part in ("", ".", "..")),parts) || throw(ArgumentError("invalid artifact path"))
        path = realpath(root)
        for part in parts
            path = joinpath(path,part)
            islink(path) && throw(ArgumentError("symlinked artifact"))
        end
        isfile(path) && bytes2hex(sha256(read(path))) == record["sha256"] ||
            throw(ArgumentError("artifact SHA mismatch"))
        path
    end
end

@testitem "Residence replay supplies actual uniforms to both original initialization calls" setup=[ResidenceProfileReplayFixtures] begin
    using .ResidenceProfileReplayFixtures: Replay, unit_rng, differentiation

    rng = unit_rng()
    initial = AMAPSim.initial_vigor_state(rng,differentiation(),1.0)
    @test initial.remaining_growth_units == 1
    next = AMAPSim.advance_vigor(rng,differentiation(),initial)
    @test (next.reference_age,next.next_reference_age,next.remaining_growth_units) == (0.0,1.0,0)
    @test rng.cursor == rng.law_cursor == 3
    @test rng.audit.report === nothing
    @test [row.value for row in rng.draws] == [0.25,0.75]
    @test [row["query_reference_age"] for row in rng.calls] == [0.0,1.0]
    @test [row["current_reference_age"] for row in rng.calls] == [0.0,0.0]
    @test [row["role_code"] for row in rng.calls] == [4,5]
    @test all(row -> row["result"] == 0 && row["uniform_count"] == 1,rng.calls)
    @test rng.active_call === nothing
    @test rng.query_reference_age === nothing
    @test rng.current_reference_age === nothing
    @test rng.role_code == 0
end

@testitem "Residence candidate copies preserve stream and construction identity on abandonment" setup=[ResidenceProfileReplayFixtures] begin
    using .ResidenceProfileReplayFixtures: Replay, unit_rng, differentiation, caught

    original = unit_rng()
    candidate = copy(original)
    @test candidate.audit === original.audit
    @test candidate.rows !== original.rows
    @test candidate.calls !== original.calls
    @test candidate.draws !== original.draws
    @test candidate.axis_ordinals !== original.axis_ordinals
    @test AMAPSim.initial_vigor_state(candidate,differentiation(),1.0).remaining_growth_units == 1
    candidate.next_axis_id += 1
    candidate.axis_ordinals[23] = 2
    error = caught(() -> throw(ArgumentError("authored preparation failure after drawing")))
    @test error isa ArgumentError
    @test original.cursor == original.law_cursor == 1
    @test isempty(original.draws) && isempty(original.calls) && isempty(original.axis_ordinals)
    @test original.next_axis_id == 1
    @test original.audit.report === nothing
    retry = copy(original)
    @test AMAPSim.initial_vigor_state(retry,differentiation(),1.0).remaining_growth_units == 1
    @test retry.draws == candidate.draws
    @test retry.calls == candidate.calls
    @test retry.next_axis_id == 1
    @test isempty(retry.axis_ordinals)
    @test original.cursor == 1

    # Observation runs on the committed RNG before its candidate is cloned.
    # The hook itself consumes no random value and is retained by each copy.
    observed_cursors = Int[]
    hooked = unit_rng()
    hooked.before_copy = rng -> begin
        push!(observed_cursors,rng.cursor)
        rng.matched_events += 1
        rng.axis_ordinals[11] = 1
    end
    child = copy(hooked)
    @test observed_cursors == [1]
    @test hooked.matched_events == child.matched_events == 1
    @test child.before_copy === hooked.before_copy
    @test child.axis_ordinals == Dict(11=>1)
    @test child.axis_ordinals !== hooked.axis_ordinals
    @test child.cursor == hooked.cursor == 1
    @test isempty(child.draws) && isempty(hooked.draws)
end

@testitem "Residence replay fails at actual context drift and keeps the first diagnostic" setup=[ResidenceProfileReplayFixtures] begin
    using Distributions
    using Random
    using .ResidenceProfileReplayFixtures: Replay, unit_rng, unit_residences, call_first!, caught

    for change in ((; event_index=1), (; axis_id=2), (; time=0.5),
            (; gu_index_zero_based=0), (; cycle_index_zero_based=0),
            (; test_cursor_zero_based=0))
        rng = unit_rng(context_change=change)
        error = caught(() -> call_first!(rng))
        @test error isa Replay.ReplayHalt
        @test error.kind == "residence_context_divergence"
        @test rng.cursor == 1 && isempty(rng.draws) && isempty(rng.calls)
        @test rng.audit.report["status"] == "first_divergence"
        first_report = deepcopy(rng.audit.report)
        @test caught(() -> rand(rng)) isa Replay.ReplayHalt
        @test rng.audit.report == first_report
        @test caught(() -> call_first!(copy(rng))) isa Replay.ReplayHalt
    end
    expected = unit_residences()
    expected[1]["query_reference_age"] = 2.0
    rng = unit_rng(residences=expected)
    @test caught(() -> call_first!(rng)) isa Replay.ReplayHalt
    @test endswith(rng.audit.report["first_mismatch"]["path"],"query_reference_age")
    @test rng.cursor == 1

    for request in (rng -> rand(rng), rng -> rand(rng,Float64),
            rng -> rand(rng,Bernoulli(.5)), rng -> rand(rng,NegativeBinomial(1,.5)))
        rng = unit_rng()
        error = caught(() -> request(rng))
        @test error isa Replay.ReplayHalt
        @test error.kind == "unsupported_random_request"
        @test rng.audit.report["status"] == "unsupported_call"
        @test rng.cursor == 1 && isempty(rng.draws)
    end
end

@testitem "Residence tape and sequential event comparison reject malformed and missing observations" setup=[ResidenceProfileReplayFixtures] begin
    using .ResidenceProfileReplayFixtures: Replay, unit_rows, unit_residences

    text = "0 1 0 -1 -1 -1 4 3 -1 1 0 1 0.25\n0 1 0 -1 -1 -1 5 3 -1 1 0 1 0.75\n"
    mktempdir() do directory
        tape = joinpath(directory,"tape.txt")
        write(tape,text)
        @test Replay.read_tape(tape) == unit_rows()
        for invalid in ("",text * "\0",replace(text,"0.75"=>"NaN"),
                replace(text,"0.75"=>"1.0"),replace(text," 3 -1 1 "=>" 3 -1 0.5 "),
                "# é\n" * text,repeat(text,33))
            write(tape,invalid)
            @test_throws ArgumentError Replay.read_tape(tape)
        end
    end
    @test Replay.first_difference(Dict("time"=>.5),Dict("time"=>.5),"events[1]") === nothing
    @test Replay.first_difference(Dict("time"=>.5),Dict("time"=>1.0),"events[1]") ==
        ("events[1].time",1.0,.5)
    @test Replay.first_difference(Dict(),Dict("axis_id"=>2),"events[1]") ==
        ("events[1].axis_id",2,"<unavailable>")
    @test Replay.first_difference(Dict("bud_died"=>1),Dict("bud_died"=>true),"events[1]") !== nothing
    @test Replay.first_difference(Any[],[Dict("axis_id"=>2)],"branches") == ("branches.length",1,0)
    @test Replay.first_difference(Dict("axis_id"=>1),Dict("axis_id"=>1,
        "unavailable_fields"=>["next_time"]),"events[1]") === nothing
    @test_throws ArgumentError Replay.ResidenceTapeRNG(unit_rows(),unit_residences()[1:1]; context_provider=identity)
    incomplete = unit_residences()
    delete!(incomplete[1],"query_reference_age")
    @test_throws ArgumentError Replay.ResidenceTapeRNG(unit_rows(),incomplete; context_provider=identity)
end

@testitem "Authentic Rauh residence replay checks a completed event before a bounded stop" setup=[ResidenceProfileReplayFixtures] begin
    using SHA
    using TOML
    using .ResidenceProfileReplayFixtures: Replay, artifact

    root = joinpath(pkgdir(AMAPSim),"test","fixtures","negative_endpoint_replay")
    index_path = joinpath(root,"index.toml")
    @test bytes2hex(sha256(read(index_path))) == "38a5201d0d95c8e3f500e633bf419649cd0f21a0db29bca8542817412fd431ad"
    index = TOML.parsefile(index_path)
    @test index["schema_version"] === 1
    @test index["expected_data_origin"] == "native_cpp_negative_endpoint_profile_source"
    @test index["case_count"] == length(index["cases"]) == 2
    for record in values(index["provenance"])
        record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
    end
    scenario = only(filter(row -> row["profile"] == "rauh",index["cases"]))
    paths = Dict(name=>artifact(root,scenario[name]) for name in
        ("input","tape","expected","raw","record_raw","capture_manifest","record_capture_manifest",
         "record_values","process_status","record_process_status"))
    @test read(paths["raw"]) == read(paths["record_raw"])
    expected = TOML.parsefile(paths["expected"])
    @test expected["provenance"]["input_sha256"] == scenario["input"]["sha256"] ==
        "d6579b1543f80fe5be360996e776699c2397776dca85a3a574a3e0d7e903ff56"
    @test expected["provenance"]["uniform_tape_sha256"] == scenario["tape"]["sha256"]
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["events"][1]["time"] == 0.04
    @test expected["events"][1]["axis_test_count"] == 1

    # A one-event test budget is deliberately smaller than the scientific
    # replay's default512. It proves event observation is active before the
    # second dispatch, without claiming that stage1 or this C++ trace ended.
    report = Replay.replay_residence_profile(paths["input"],paths["tape"],expected; max_events=1)
    @test report["status"] == "bounded_prefix_matched"
    @test report["stop_kind"] == "event_budget_reached"
    @test report["matched_event_prefix"] == 1
    @test report["processed_event_count"] == 1
    @test report["last_processed_event_time"] == 0.04
    @test report["matched_residence_prefix"] == report["consumed_uniform_count"] == 2
    @test report["requested_stage_completed"] === false
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test report["event_observer_contract"] == "ordinary_engine_before_candidate_rng_copy_and_final_flush"
    @test "cycle_index_zero_based" in report["uncompared_cpp_event_fields"]
    @test "axis_test_count" in report["compared_event_fields"]
    @test !haskey(report,"first_mismatch")

    # Tampering is detected at the live next-event guard, before any event or
    # associated stochastic preparation is performed. This unit mutation is
    # never written back to the independently captured expectation.
    for (field,value) in (("time",0.08),("axis_id",2))
        changed = deepcopy(expected)
        changed["events"][1][field] = value
        mismatch = Replay.replay_residence_profile(paths["input"],paths["tape"],changed)
        @test mismatch["status"] == "first_divergence"
        @test mismatch["stop_kind"] == "next_event_divergence"
        @test mismatch["matched_event_prefix"] == 0
        @test mismatch["processed_event_count"] == 0
        @test "last_processed_event_time" in mismatch["unavailable_fields"]
        @test mismatch["consumed_uniform_count"] == 2
        @test mismatch["first_mismatch"]["path"] == "events[1].$field"
    end

    # The default replay follows every earlier match and stops at the first
    # independently observed branch-birth disagreement. It never dispatches
    # event7 or changes the retained native expectation to match Julia.
    divergence = Replay.replay_residence_profile(paths["input"],paths["tape"],expected)
    @test divergence["status"] == "first_divergence"
    @test divergence["stop_kind"] == "branch_divergence"
    @test divergence["matched_event_prefix"] == 5
    @test divergence["processed_event_count"] == 6
    @test divergence["last_processed_event_time"] == expected["events"][6]["time"]
    @test divergence["matched_residence_prefix"] == divergence["consumed_uniform_count"] == 4
    @test divergence["first_mismatch"]["path"] == "branches_at_event[6][1].birth_time"
    @test divergence["first_mismatch"]["expected"] == expected["branches"][1]["birth_time"] == 0.2
    @test divergence["first_mismatch"]["observed"] == expected["events"][6]["time"] == 0.24000000000000002
    @test divergence["requested_stage_completed"] === false
    @test divergence["global_parity_claim"] === false
end

@testitem "Authentic Merisier residence replay stops at its first branch-birth disagreement" setup=[ResidenceProfileReplayFixtures] begin
    using SHA
    using TOML
    using .ResidenceProfileReplayFixtures: Replay, artifact

    root = joinpath(pkgdir(AMAPSim),"test","fixtures","negative_endpoint_replay")
    index_path = joinpath(root,"index.toml")
    @test bytes2hex(sha256(read(index_path))) == "38a5201d0d95c8e3f500e633bf419649cd0f21a0db29bca8542817412fd431ad"
    index = TOML.parsefile(index_path)
    scenario = only(filter(row -> row["profile"] == "merisier",index["cases"]))
    paths = Dict(name=>artifact(root,scenario[name]) for name in
        ("input","tape","expected","raw","record_raw","capture_manifest","record_capture_manifest",
         "record_values","process_status","record_process_status"))
    @test read(paths["raw"]) == read(paths["record_raw"])
    expected = TOML.parsefile(paths["expected"])
    @test expected["provenance"]["input_sha256"] == scenario["input"]["sha256"] ==
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
    @test expected["provenance"]["uniform_tape_sha256"] == scenario["tape"]["sha256"]
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["terminal"]["stop_kind"] == "unsupported_random"
    @test expected["terminal"]["event_count"] == length(expected["events"]) == 20
    @test length(expected["residences"]) == 27

    report = Replay.replay_residence_profile(paths["input"],paths["tape"],expected)
    @test report["status"] == "first_divergence"
    @test report["stop_kind"] == "branch_divergence"
    @test report["matched_event_prefix"] == 4
    @test report["processed_event_count"] == 5
    @test report["last_processed_event_time"] == expected["events"][5]["time"] == 0.0125
    @test report["matched_residence_prefix"] == report["consumed_uniform_count"] == 4
    @test report["provided_uniform_count"] == 27
    @test report["first_mismatch"]["path"] == "branches_at_event[5][1].birth_time"
    @test report["first_mismatch"]["expected"] == expected["branches"][1]["birth_time"] == 0.01
    @test report["first_mismatch"]["observed"] == expected["events"][5]["time"]
    @test report["requested_stage_completed"] === false
    @test report["completed"] === false
    @test report["global_parity_claim"] === false

    # The shared initial uniforms and endpoint result do not authenticate a
    # different profile or a tape with the same initial prefix.
    rauh = only(filter(row -> row["profile"] == "rauh",index["cases"]))
    @test_throws ArgumentError Replay.replay_residence_profile(
        artifact(root,rauh["input"]),paths["tape"],expected)
    @test_throws ArgumentError Replay.replay_residence_profile(
        paths["input"],artifact(root,rauh["tape"]),expected)
end
