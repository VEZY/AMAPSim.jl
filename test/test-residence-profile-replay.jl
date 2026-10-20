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
    function unit_rng(; rows=unit_rows(), residences=unit_residences(rows), context_change=NamedTuple(),
        pending_residence=nothing)
        Replay.ResidenceTapeRNG(rows,residences; context_provider=rng -> merge(
            (event_index=0, axis_id=1, time=0.0, gu_index_zero_based=-1,
             cycle_index_zero_based=-1, test_cursor_zero_based=-1, role_code=rng.role_code),
            context_change), pending_residence)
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

    # Authored deterministic variations exercise the production lifecycle;
    # they are not new C++ expectations and never modify the retained input.
    function birth_parameters(nature)
        input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "binomial_replay", "input.fpa")
        parameters = AMAPSim.read_parameters(input)
        curve(value) = AMAPSim.ParameterCurve([0.0], [Float64(value)])
        growth = AMAPSim.ParameterGroup(merge(parameters.axis.growth.values,
            (; first_cycle_preformed_elongation_probability=curve(1))))
        axis = AMAPSim.AxisParameters(parameters.axis.topology,
            parameters.axis.differentiation, growth, parameters.axis.geometry)
        lateral = only(parameters.lateral_productions)
        global_parameters = AMAPSim.ParameterGroup(merge(lateral.global_parameters.values,
            (; nature=curve(nature))))
        production = AMAPSim.LateralProductionParameters(lateral.name, global_parameters,
            lateral.branching_models, lateral.zones; organ_symbol=lateral.organ_symbol)
        return AMAPSim.AMAPSimParameters(parameters.source, parameters.initialization,
            axis, [production], parameters.legacy)
    end

    function terminal_birth_parameters(; maximum_units, maximum_age, survival)
        parameters = birth_parameters(2)
        curve(value) = AMAPSim.ParameterCurve([0.0], [Float64(value)])
        surface(value) = AMAPSim.ParameterSurface([0.0], [curve(value)])
        topology = AMAPSim.ParameterGroup(merge(parameters.axis.topology.values, (;
            maximum_growth_unit_count=curve(maximum_units),
            # The parent stores its age0 cap; the age1 child keeps a larger
            # cap so the parent-cap case can still verify a real dispatch.
            maximum_axis_physiological_age=AMAPSim.ParameterCurve([0.0,1.0], [Float64(maximum_age),10.0]),
            survival_probability=surface(survival))))
        differentiation = AMAPSim.ParameterGroup(merge(parameters.axis.differentiation.values, (;
            nondifferentiation_shift=curve(1),
            differentiation_state_1_physiological_age=curve(1))))
        growth = AMAPSim.ParameterGroup(merge(parameters.axis.growth.values, (;
            maximum_test_count=AMAPSim.ParameterCurve([0.0,1.0], [2.0,4.0]),
            local_growth_rhythm=AMAPSim.ParameterCurve([0.0,1.0], [1.0,2.0]))))
        axis = AMAPSim.AxisParameters(topology,differentiation,growth,parameters.axis.geometry)
        lateral = only(parameters.lateral_productions)
        zones = map(lateral.zones) do zone
            branching = AMAPSim.ParameterGroup(merge(zone.branching.values,
                (; immediate_initial_rhythm=surface(0.125))))
            AMAPSim.LateralProductionZone(zone.index,branching)
        end
        production = AMAPSim.LateralProductionParameters(lateral.name,lateral.global_parameters,
            lateral.branching_models,zones; organ_symbol=lateral.organ_symbol)
        return AMAPSim.AMAPSimParameters(parameters.source,parameters.initialization,
            axis,[production],parameters.legacy)
    end
end

@testitem "Residence boundary compares pending context before supplying another uniform" setup=[ResidenceProfileReplayFixtures] begin
    using .ResidenceProfileReplayFixtures: Replay, unit_rng, unit_residences, differentiation, call_first!, caught

    # These authored observer cases intentionally contain only two supplied
    # uniforms. A third call has context, but no observed uniform or result.
    function at_boundary(pending)
        rng = unit_rng(; pending_residence=pending)
        initial = AMAPSim.initial_vigor_state(rng,differentiation(),1.0)
        AMAPSim.advance_vigor(rng,differentiation(),initial)
        @test rng.cursor == rng.law_cursor == 3
        @test length(rng.draws) == length(rng.calls) == 2
        return rng
    end
    pending = first(unit_residences())
    matched = at_boundary(pending)
    @test caught(() -> call_first!(matched)) isa Replay.ReplayHalt
    @test matched.audit.report["status"] == "reference_prefix_matched"
    @test matched.audit.report["stop_kind"] == "cpp_residence_reference_exhausted"
    @test matched.audit.report["pending_residence_context_checked"] === true
    @test matched.audit.report["consumed_uniform_count"] == 2
    @test matched.audit.report["completed"] === false
    @test !haskey(matched.audit.report,"first_mismatch")
    @test matched.cursor == matched.law_cursor == 3
    @test length(matched.draws) == length(matched.calls) == 2
    @test matched.active_call === nothing

    for (field,value) in (("axis_id",2), ("query_reference_age",1.0), ("current_reference_age",1.0))
        changed = deepcopy(pending)
        changed[field] = value
        rng = at_boundary(changed)
        @test caught(() -> call_first!(rng)) isa Replay.ReplayHalt
        @test rng.audit.report["status"] == "first_divergence"
        @test rng.audit.report["stop_kind"] == "residence_context_divergence"
        @test rng.audit.report["first_mismatch"]["path"] == "pending_residence.$field"
        @test rng.audit.report["pending_residence_context_checked"] === false
        @test rng.cursor == rng.law_cursor == 3
        @test length(rng.draws) == length(rng.calls) == 2
        @test rng.active_call === nothing
    end

    unobserved = at_boundary(nothing)
    @test caught(() -> call_first!(unobserved)) isa Replay.ReplayHalt
    @test unobserved.audit.report["status"] == "reference_boundary_reached"
    @test unobserved.audit.report["pending_residence_context_checked"] === false
    @test unobserved.audit.report["consumed_uniform_count"] == 2
end

@testitem "Simple immediate organ birth time also anchors its first scheduled dispatch" setup=[ResidenceProfileReplayFixtures] begin
    import MultiScaleTreeGraph as MTG
    using PlantSimEngine
    using .ResidenceProfileReplayFixtures: birth_parameters

    # Source verticille() subtracts the parent interval only for
    # ANTICIPE + SimpleImmediateOrgan (Nature2). Natures0/1 retain timeloc.
    for nature in (0, 1, 2)
        @testset "Nature$nature" begin
            parameters = birth_parameters(nature)
            topology = AMAPSim.build_initial_topology(parameters; stage=0)
            model = AMAPSim.build_model(topology; development_increment=0.0, parameters, seed=1)
            status = only(model_objects(model; scale=:Plant)).status
            AMAPSim.advance_to!(model, 0.5; outputs=:none)
            parent_event = only(AMAPSim.event_table(model))
            @test parent_event.time == 0.5
            @test parent_event.immediate_branch_count == 1
            child_axis = MTG.get_node(topology.scene, only(parent_event.immediate_branch_axis_ids))
            child_bud_id = UInt64(only(parent_event.immediate_branch_bud_ids))
            child_bud = MTG.get_node(topology.scene, Int(child_bud_id))
            annual_shoot = only(node for node in MTG.children(child_axis) if MTG.symbol(node) == :AnnualShoot)
            birth_time = nature == 2 ? 0.0 : 0.5
            @test child_axis[:Nature] == nature
            @test child_axis[:BirthTime] == annual_shoot[:BirthTime] == child_bud[:BirthTime] == birth_time
            @test MTG.parent(child_axis)[:BirthTime] == 0.5
            @test status.bud_states[child_bud_id].time_per_test == 2.0
            scheduled = only(event for event in values(status.event_queue.events)
                if event.bud_id == child_bud_id)
            @test scheduled.process == :initial_dormancy
            @test scheduled.time == birth_time + 2.0

            # Checking the committed event as well as queue metadata catches
            # an unchanged scheduling origin behind a corrected BirthTime.
            AMAPSim.advance_to!(model, scheduled.time; outputs=:none)
            child_events = filter(event -> event.bud_id == child_bud_id, AMAPSim.event_table(model))
            @test only(child_events).time == scheduled.time
            @test child_bud[:BirthTime] == birth_time
        end
    end
end

@testitem "Terminal immediate organs use the post-growth interval until the physiological age cap" setup=[ResidenceProfileReplayFixtures] begin
    import MultiScaleTreeGraph as MTG
    using PlantSimEngine
    using .ResidenceProfileReplayFixtures: terminal_birth_parameters

    # Source endGu()985–999 refreshes getTimeGu(new_age) before checking
    # maxGU/death, but retains the old interval when new_age reaches maxAge.
    # Age0: 1/(rhythm1*budget2)=.5. Age1: 1/(rhythm2*budget4)=.125.
    cases = (
        (name=:maximum_units, maximum_units=1, maximum_age=10, survival=1,
            stop_time=1.0, interval=0.125, budget=4, birth_time=0.875),
        (name=:mortality, maximum_units=5, maximum_age=10, survival=0,
            stop_time=0.5, interval=0.125, budget=4, birth_time=0.375),
        (name=:maximum_age, maximum_units=5, maximum_age=1, survival=1,
            stop_time=1.0, interval=0.5, budget=2, birth_time=0.5),
    )
    for case in cases
        @testset "$(case.name)" begin
            parameters = terminal_birth_parameters(;
                case.maximum_units, case.maximum_age, case.survival)
            topology = AMAPSim.build_initial_topology(parameters; stage=0)
            model = AMAPSim.build_model(topology; development_increment=0.0, parameters, seed=1)
            status = only(model_objects(model; scale=:Plant)).status
            parent_bud_id = UInt64(MTG.node_id(topology.bud))
            @test status.bud_states[parent_bud_id].time_per_test == 0.5
            AMAPSim.advance_to!(model,case.stop_time; outputs=:none)
            parent_events = filter(event -> event.bud_id == parent_bud_id, AMAPSim.event_table(model))
            terminal = last(parent_events)
            @test terminal.time == case.stop_time
            @test terminal.bud_died == (case.name == :mortality)
            @test terminal.axis_ended == (case.name != :mortality)
            parent_state = status.bud_states[parent_bud_id]
            @test parent_state.ended === true
            @test parent_state.vigor.reference_age == 1.0
            @test parent_state.time_per_test == case.interval
            @test parent_state.growth_unit_test_count == case.budget
            child_axis = MTG.get_node(topology.scene,Int(only(terminal.immediate_branch_axis_ids)))
            child_bud_id = UInt64(only(terminal.immediate_branch_bud_ids))
            child_bud = MTG.get_node(topology.scene,Int(child_bud_id))
            annual_shoot = only(node for node in MTG.children(child_axis) if MTG.symbol(node) == :AnnualShoot)
            @test child_axis[:BirthTime] == annual_shoot[:BirthTime] == child_bud[:BirthTime] == case.birth_time
            @test status.bud_states[child_bud_id].time_per_test == 1.0
            scheduled = only(event for event in values(status.event_queue.events)
                if event.bud_id == child_bud_id)
            @test scheduled.time == case.birth_time + 1.0
            AMAPSim.advance_to!(model,scheduled.time; outputs=:none)
            child_events = filter(event -> event.bud_id == child_bud_id,AMAPSim.event_table(model))
            @test first(child_events).time == scheduled.time
        end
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
                "# é\n" * text,repeat(text,129))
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

    # This old reference remains an incomplete source prefix. Matching its
    # pending65th residence context must stop without inventing its uniform.
    prefix = Replay.replay_residence_profile(paths["input"],paths["tape"],expected)
    @test prefix["status"] == "reference_prefix_matched"
    @test prefix["stop_kind"] == "cpp_residence_reference_exhausted"
    @test prefix["matched_event_prefix"] == prefix["processed_event_count"] == 27
    @test prefix["last_processed_event_time"] == expected["events"][27]["time"] == 0.6001000100010001
    @test prefix["matched_residence_prefix"] == prefix["consumed_uniform_count"] == 64
    @test prefix["pending_residence_context_checked"] === true
    @test prefix["requested_stage_completed"] === false
    @test prefix["global_parity_claim"] === false
    @test !haskey(prefix,"first_mismatch")
    first_branch = expected["branches"][1]
    @test first_branch["birth_time"] == 0.2
    @test expected["events"][7]["axis_id"] == first_branch["axis_id"]
    @test expected["events"][7]["time"] == first_branch["next_event_time"] == 0.2001000100010001
    @test expected["events"][7]["time"] < expected["events"][6]["time"]

    for (field,value) in (("time",0.72),("axis_id",2))
        changed = deepcopy(expected)
        changed["pending_event"][field] = value
        mismatch = Replay.replay_residence_profile(paths["input"],paths["tape"],changed)
        @test mismatch["status"] == "first_divergence"
        @test mismatch["stop_kind"] == "next_event_divergence"
        @test mismatch["first_mismatch"]["path"] == "pending_event.$field"
        @test mismatch["matched_event_prefix"] == mismatch["processed_event_count"] == 27
        # The pending event is checked before its preparation consumes any
        # of the additional source uniforms retained in that open event.
        @test mismatch["consumed_uniform_count"] == count(
            row -> row["event_index"] <= 27, expected["residences"]) == 35
    end
end

@testitem "Authentic Rauh lateral birth replay matches the completed source stage one" setup=[ResidenceProfileReplayFixtures] begin
    using SHA
    using TOML
    using .ResidenceProfileReplayFixtures: Replay, artifact

    root = joinpath(pkgdir(AMAPSim),"test","fixtures","lateral_birth_replay")
    index_path = joinpath(root,"index.toml")
    @test bytes2hex(sha256(read(index_path))) == "53554c0fd19f93ba719f3e8947cfa06f28255286ea4640b77471c4688603e3ad"
    index = TOML.parsefile(index_path)
    @test index["schema_version"] === 1
    @test index["kind"] == "lateral_birth_profile_reference"
    @test index["case_count"] == length(index["cases"]) == 2
    @test index["provenance"]["source_tree_sha256"] == "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test index["provenance"]["uniform_capacity"] == 256
    for record in values(index["provenance"])
        record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
    end
    scenario = only(filter(row -> row["profile"] == "rauh",index["cases"]))
    @test scenario["id"] == "rauh_stage1"
    paths = Dict(name=>artifact(root,scenario[name]) for name in
        ("input","tape","expected","raw","record_raw","capture_manifest","record_capture_manifest",
         "record_values","process_status","record_process_status"))
    @test read(paths["raw"]) == read(paths["record_raw"])
    expected = TOML.parsefile(paths["expected"])
    origin = expected["provenance"]
    for (role,key) in (("input","input_sha256"),("tape","uniform_tape_sha256"),
            ("raw","raw_sha256"),("capture_manifest","capture_manifest_sha256"))
        @test origin[key] == scenario[role]["sha256"]
    end
    @test expected["terminal"]["requested_stage_completed"] === true
    @test expected["terminal"]["process_exitcode"] == 1
    @test expected["terminal"]["harness_exitcode"] == 0
    @test length(expected["events"]) == 29
    @test length(expected["residences"]) == 73
    @test length(expected["branches"]) == 29
    @test length(expected["axes"]) == 30

    report = Replay.replay_residence_profile(paths["input"],paths["tape"],expected)
    @test report["status"] == "bounded_stage_matched"
    @test report["stop_kind"] == "requested_stage_reached"
    @test report["matched_event_prefix"] == report["processed_event_count"] == 29
    @test report["last_processed_event_time"] == expected["events"][29]["time"] == 0.6401000100010001
    @test report["matched_residence_prefix"] == report["consumed_uniform_count"] == report["provided_uniform_count"] == 73
    @test report["requested_stage_completed"] === true
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test !haskey(report,"first_mismatch")
    @test expected["branches"][1]["birth_time"] == 0.2
    @test expected["events"][7]["time"] == 0.2001000100010001
    @test expected["events"][7]["time"] < expected["events"][6]["time"]

    # A source-complete terminal must not hide another due Julia event.
    shortened = deepcopy(expected)
    pop!(shortened["events"])
    extra = Replay.replay_residence_profile(paths["input"],paths["tape"],shortened)
    @test extra["status"] == "first_divergence"
    @test extra["stop_kind"] == "extra_event_divergence"
    @test extra["first_mismatch"]["path"] == "events[29]"
    @test extra["matched_event_prefix"] == extra["processed_event_count"] == 28
end

@testitem "Authentic Merisier residence replay preserves its incomplete source boundary" setup=[ResidenceProfileReplayFixtures] begin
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
    @test report["status"] == "unsupported_call"
    @test report["stop_kind"] == "unsupported_random_request"
    @test report["matched_event_prefix"] == report["processed_event_count"] == 20
    @test report["last_processed_event_time"] == expected["events"][20]["time"] == 0.027600010001000097
    @test report["matched_residence_prefix"] == report["consumed_uniform_count"] == 27
    @test report["provided_uniform_count"] == 27
    @test report["first_mismatch"]["path"] == "random_request"
    @test occursin("Bernoulli",report["first_mismatch"]["observed"])
    @test expected["branches"][1]["birth_time"] == 0.01
    @test expected["events"][6]["time"] == expected["branches"][1]["next_event_time"] == 0.0101000100010001
    @test expected["events"][6]["time"] < expected["events"][5]["time"]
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

@testitem "Authentic Merisier lateral birth replay stops before the unprovided Bernoulli draw" setup=[ResidenceProfileReplayFixtures] begin
    using SHA
    using TOML
    using .ResidenceProfileReplayFixtures: Replay, artifact

    root = joinpath(pkgdir(AMAPSim),"test","fixtures","lateral_birth_replay")
    index_path = joinpath(root,"index.toml")
    @test bytes2hex(sha256(read(index_path))) == "53554c0fd19f93ba719f3e8947cfa06f28255286ea4640b77471c4688603e3ad"
    index = TOML.parsefile(index_path)
    @test index["case_count"] == length(index["cases"]) == 2
    for record in values(index["provenance"])
        record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
    end
    scenario = only(filter(row -> row["profile"] == "merisier",index["cases"]))
    @test scenario["id"] == "merisier_stage1_prefix"
    paths = Dict(name=>artifact(root,scenario[name]) for name in
        ("input","tape","expected","raw","record_raw","capture_manifest","record_capture_manifest",
         "record_values","process_status","record_process_status"))
    @test read(paths["raw"]) == read(paths["record_raw"])
    expected = TOML.parsefile(paths["expected"])
    @test expected["provenance"]["input_sha256"] == scenario["input"]["sha256"] ==
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
    @test expected["provenance"]["uniform_tape_sha256"] == scenario["tape"]["sha256"]
    @test expected["provenance"]["raw_sha256"] == scenario["raw"]["sha256"]
    @test expected["provenance"]["capture_manifest_sha256"] == scenario["capture_manifest"]["sha256"]
    @test expected["terminal"]["stop_kind"] == "unsupported_random"
    @test expected["terminal"]["requested_stage_completed"] === false
    @test expected["terminal"]["law"] == "bernoulli"
    @test expected["terminal"]["p"] == Float64(Float32(0.4))
    @test expected["terminal"]["pending_event_index"] == 21
    @test length(expected["events"]) == 20
    @test length(expected["residences"]) == 27
    @test expected["pending_event"]["event_index"] == 21
    @test expected["pending_event"]["axis_id"] == 1
    @test expected["pending_event"]["time"] == 0.032499999999999994

    report = Replay.replay_residence_profile(paths["input"],paths["tape"],expected)
    @test report["status"] == "unsupported_call"
    @test report["stop_kind"] == "unsupported_random_request"
    @test report["matched_event_prefix"] == report["processed_event_count"] == 20
    @test report["last_processed_event_time"] == expected["events"][20]["time"] == 0.027600010001000097
    @test report["matched_residence_prefix"] == report["consumed_uniform_count"] == report["provided_uniform_count"] == 27
    @test report["requested_stage_completed"] === false
    @test report["completed"] === false
    @test report["global_parity_claim"] === false
    @test report["first_mismatch"]["path"] == "random_request"
    @test occursin("Bernoulli",report["first_mismatch"]["observed"])
    @test expected["events"][6]["time"] == 0.0101000100010001
    @test expected["events"][6]["time"] < expected["events"][5]["time"]

    # Even this explicitly unsupported boundary must check the pending
    # actor/time before beginning preparation, without drawing an extra value.
    for (field,value) in (("time",0.035),("axis_id",2))
        changed = deepcopy(expected)
        changed["pending_event"][field] = value
        mismatch = Replay.replay_residence_profile(paths["input"],paths["tape"],changed)
        @test mismatch["status"] == "first_divergence"
        @test mismatch["stop_kind"] == "next_event_divergence"
        @test mismatch["first_mismatch"]["path"] == "pending_event.$field"
        @test mismatch["matched_event_prefix"] == mismatch["processed_event_count"] == 20
        @test mismatch["consumed_uniform_count"] == count(
            row -> row["event_index"] <= 20, expected["residences"]) == 26
    end
end
