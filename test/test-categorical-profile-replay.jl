@testmodule CategoricalProfileReplayFixtures begin
    using AMAPSim
    using SHA
    using TOML
    import MultiScaleTreeGraph as MTG
    include(joinpath(pkgdir(AMAPSim),"dev","residence_profile_replay.jl"))
    const Replay = AMAPSimResidenceProfileReplay
    # Independent native probe at the real delayed Markov site. This signed
    # transition row is not a probability mass function.
    const NATIVE = [0.800000011920929,1.0,-0.800000011920929]
    const CDF = [0.800000011920929,1.7999999523162842,0.9999999403953552]
    const CANONICAL = [0.19999999999999996,0.8,0.0]
    function rows(;values=(.125,.875),probabilities=NATIVE,old_state=2)
        [(event_index=102,axis_id=1,time=1.0349999999999993,
          gu_index_zero_based=1,cycle_index_zero_based=0,test_cursor_zero_based=1,
          role_code=7,law_code=4,n=3.0,p=probabilities[1],d=0,trial_index=1,value,
          lateral_production_index=1,whorl_slot=0,whorl_size=0,
          probability_0=probabilities[1],probability_1=probabilities[2],probability_2=probabilities[3],
          categorical_old_state=old_state) for value in values]
    end
    function calls(tape;native_results,semantic_results,cumulative=CDF)
        length(tape) == length(native_results) == length(semantic_results) ||
            throw(ArgumentError("one authored native and semantic result per row"))
        [merge(Dict{String,Any}(string(key)=>value for (key,value) in pairs(row)),
            Dict{String,Any}("call_index"=>index,"call_kind"=>"delayed_categorical",
                "phase"=>"delayed_markov","categorical_callsite_code"=>1,"mechanism_source_code"=>0,
                "probabilities"=>[row.probability_0,row.probability_1,row.probability_2],
                "cumulative_probabilities"=>collect(cumulative),"bearer_reference_age"=>1.0,
                "query_reference_age"=>1.0,"current_reference_age"=>2.0,
                "branching_position_zero_based"=>12,"direction"=>1,"uniform_count"=>1,
                "uniform_value"=>row.value,"result"=>native_results[index],
                "result_zero_based"=>native_results[index],"semantic_result_one_based"=>semantic_results[index]))
         for (index,row) in enumerate(tape)]
    end
    function rng(;tape=rows(),native_results=(0,1),semantic_results=(2,1),cumulative=CDF,
        context_change=NamedTuple(),expected=nothing)
        expected === nothing && (expected=calls(tape;native_results,semantic_results,cumulative))
        Replay.ResidenceTapeRNG(tape,Dict{String,Any}[];allow_axillary=true,
            allow_interpolated=true,allow_categorical=true,calls=expected,
            axillary_calls=Dict{String,Any}[],categorical_calls=expected,
            context_provider=rng -> merge((event_index=102,axis_id=1,time=1.0349999999999993,
                gu_index_zero_based=1,cycle_index_zero_based=0,test_cursor_zero_based=1,role_code=7),context_change))
    end
    function enter!(rng;probabilities=NATIVE,cumulative=CDF,canonical=CANONICAL,family=2,
        query=1.0,current=2.0,position=12.0)
        rng.categorical_scope = (;previous_family=family,probabilities=collect(probabilities),
            cumulative_probabilities=collect(cumulative),canonical_probabilities=collect(canonical),
            gu_index_zero_based=1,cycle_index_zero_based=0,test_cursor_zero_based=1,
            bearer_reference_age=query,query_reference_age=query,current_reference_age=current,
            lateral_production_index=1,whorl_slot=0,whorl_size=0,direction=1,
            branching_position_zero_based=position)
        return rng
    end
    function header()
        Dict{String,Any}("schema_version"=>1,"requested_stage"=>2,
            "provenance"=>Dict{String,Any}("expected_data_origin"=>"native_cpp_categorical_profile_source"),
            "terminal"=>Dict{String,Any}("requested_stage"=>2,"requested_stage_completed"=>false),
            "events"=>Dict{String,Any}[],"branches"=>Dict{String,Any}[],
            "calls"=>Dict{String,Any}[],"residences"=>Dict{String,Any}[],
            "axillary_calls"=>Dict{String,Any}[],"categorical_calls"=>Dict{String,Any}[])
    end
    function caught(f)
        try
            f()
            nothing
        catch error
            error
        end
    end

    function artifact(root,record)
        Set(keys(record)) == Set(("path","sha256")) || throw(ArgumentError("invalid artifact record"))
        relative = record["path"]
        relative isa String && !isabspath(relative) && !occursin('\\',relative) ||
            throw(ArgumentError("artifact requires a package-relative path"))
        parts = split(relative,'/')
        all(part -> !(part in ("", ".", "..")),parts) || throw(ArgumentError("invalid artifact path"))
        path = realpath(root)
        for part in parts
            path = joinpath(path,part)
            islink(path) && throw(ArgumentError("symlinked artifact"))
        end
        isfile(path) && bytes2hex(sha256(read(path))) == record["sha256"] ||
            throw(ArgumentError("artifact SHA mismatch"))
        return path
    end

    function reference()
        root = joinpath(pkgdir(AMAPSim),"test","fixtures","categorical_profile_replay")
        index_path = joinpath(root,"index.toml")
        bytes2hex(sha256(read(index_path))) ==
            "c2183d7575cf510038526966820fc9ae7a0aabc96b6a4ea8030352009a74b8f2" ||
            throw(ArgumentError("changed independent categorical replay index"))
        index = TOML.parsefile(index_path)
        for record in values(index["provenance"])
            record isa AbstractDict && artifact(pkgdir(AMAPSim),record)
        end
        case = only(index["cases"])
        paths = Dict(key=>artifact(root,case[key]) for key in
            ("input","tape","expected","raw","record_raw","capture_manifest",
             "record_capture_manifest","record_values","process_status","record_process_status"))
        return (;index,case,paths,expected=TOML.parsefile(paths["expected"]))
    end

    # One authored, isolated callsite context, using the immutable native FPA
    # and the actual production kernel. It does not reconstruct events1:101.
    function microcall(data)
        source = only(filter(row -> row["call_index"] == 143,data.expected["categorical_calls"]))
        tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,
            allow_interpolated=true,allow_categorical=true)
        expected = deepcopy(source)
        expected["call_index"] = 1
        parameters = AMAPSim.read_parameters(data.paths["input"])
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        topology.growth_unit[:PhysiologicalAge] = 2.0
        topology.growth_unit[:GrowthUnitIndex] = 2
        topology.zone[:ZoneIndex] = 1
        for key in (:LegacyGrowthUnitTestIndex,:LegacyCycleTestIndex,:LegacyAxisTestIndex,
            :GrowthUnitInternodeIndex,:CycleInternodeIndex,:AxisInternodeIndex)
            topology.phytomer[key] = 2
        end
        context_provider = rng -> (event_index=102,axis_id=1,time=1.0349999999999993,
            gu_index_zero_based=Int(topology.growth_unit[:GrowthUnitIndex])-1,
            cycle_index_zero_based=Int(topology.growth_cycle[:CycleIndex])-1,
            test_cursor_zero_based=Int(topology.phytomer[:LegacyGrowthUnitTestIndex])-1,role_code=7)
        tape_rng = Replay.ResidenceTapeRNG([tape[143]],Dict{String,Any}[];
            allow_axillary=true,allow_interpolated=true,allow_categorical=true,
            calls=[expected],axillary_calls=Dict{String,Any}[],categorical_calls=[expected],context_provider)
        state = (;test_index_within_growth_unit=14,test_index_within_cycle=14,test_count_on_axis=14,
            internode_count_within_growth_unit=14,internode_count_within_cycle=14,internode_count_on_axis=14,
            vigor=(;reference_age=2.0))
        tape_rng.delayed_scope = (;parameters,axis=topology.axis,growth_unit=topology.growth_unit,
            state,lateral_index=1)
        transition = AMAPSim.sample_delayed_markov_state(tape_rng,
            first(parameters.lateral_productions).zones[1],1.0,12.0,AMAPSim.DelayedType1)
        return (;rng=tape_rng,transition,source,topology)
    end
end

@testitem "Categorical replay admits only a separate twenty-column native reference" setup=[CategoricalProfileReplayFixtures] begin
    using .CategoricalProfileReplayFixtures: Replay,header,rows
    reference = header()
    @test Replay.checked_reference(reference;requested_stage=2,allow_axillary=true,
        allow_interpolated=true,allow_categorical=true) == reference
    for options in ((;allow_categorical=true),(;allow_axillary=true,allow_categorical=true),
        (;allow_axillary=true,allow_interpolated=true))
        @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=2,options...)
    end
    @test_throws ArgumentError Replay.checked_reference(reference;requested_stage=1,
        allow_axillary=true,allow_interpolated=true,allow_categorical=true)
    for origin in ("native_cpp_interpolated_axillary_profile_source","native_cpp_stage2_profile_source",
        "native_cpp_axillary_profile_source","authored_synthetic")
        local changed = deepcopy(reference)
        changed["provenance"]["expected_data_origin"] = origin
        @test_throws ArgumentError Replay.checked_reference(changed;requested_stage=2,
            allow_axillary=true,allow_interpolated=true,allow_categorical=true)
    end
    @test Replay.checked_row(first(rows());allow_axillary=true,allow_interpolated=true,
        allow_categorical=true).probability_2 == -0.800000011920929
    @test_throws ArgumentError Replay.checked_row(first(rows());allow_axillary=true,allow_interpolated=true)
    for change in ((probability_2=0.0,),(categorical_old_state=5,),(whorl_slot=1,),
        (probability_0=.8,p=.8,),(law_code=2,))
        @test_throws ArgumentError Replay.checked_row(merge(first(rows()),change);
            allow_axillary=true,allow_interpolated=true,allow_categorical=true)
    end
end

@testitem "Native signed cumulative transition selects sequential crossings and maps the actual family" setup=[CategoricalProfileReplayFixtures] begin
    using .CategoricalProfileReplayFixtures: Replay,NATIVE,CDF,CANONICAL,rows,rng,enter!
    tape_rng = enter!(rng())
    @test AMAPSim.sample_categorical(tape_rng,CANONICAL) == 2
    @test AMAPSim.sample_categorical(tape_rng,CANONICAL) == 1
    @test [row["result_zero_based"] for row in tape_rng.calls] == [0,1]
    @test [row["semantic_result_one_based"] for row in tape_rng.calls] == [2,1]
    @test all(row -> row["probabilities"] == NATIVE && row["cumulative_probabilities"] == CDF,tape_rng.calls)
    @test tape_rng.cursor == tape_rng.law_cursor == 3
    @test isempty(tape_rng.residences)
    @test isempty(Replay.axillary_calls(tape_rng))
    @test length(Replay.categorical_calls(tape_rng)) == 2
    # CDF is nonmonotone: a U beyond its LAST value still crosses an earlier
    # threshold. The historical first-crossing algorithm must retain index1.
    @test Replay.native_categorical_index(tape_rng,CDF,prevfloat(1.0)) == 1
    for (family,mapping) in ((255,(1,2,3)),(0,(1,2,3)),(2,(2,1,3)),(3,(3,1,2)))
        @test [Replay.categorical_semantic_index(family,index) for index in 0:2] == collect(mapping)
    end
    for (source,family) in ((0,0),(8,0),(9,0),(10,0),(1,2),(2,2),(4,2),(6,2),(3,3),(255,255))
        @test Replay.categorical_family(source) == family
    end
    alias_rng = enter!(rng(tape=rows(old_state=1)))
    @test AMAPSim.sample_categorical(alias_rng,CANONICAL) == 2
    @test alias_rng.calls[1]["categorical_previous_family"] == 2
    @test !haskey(alias_rng.calls[1],"categorical_old_state")
end

@testitem "Categorical native Float32 ties advance without a last-state fallback" setup=[CategoricalProfileReplayFixtures] begin
    using .CategoricalProfileReplayFixtures: Replay,CANONICAL,rows,rng,enter!,caught
    probabilities = [.25,.5,.25]
    cumulative = [.25,.75,1.0]
    values = (0.0,prevfloat(.25),Float64(prevfloat(Float32(.25))),.25,.5,.75)
    natives = (0,1,0,1,1,2)
    semantics = (1,2,1,2,2,3)
    tape_rng = enter!(rng(tape=rows(;values,probabilities,old_state=255),
        native_results=natives,semantic_results=semantics,cumulative=cumulative);
        probabilities,cumulative,canonical=probabilities,family=255)
    for result in semantics
        @test AMAPSim.sample_categorical(tape_rng,probabilities) == result
    end
    @test tape_rng.cursor == 7
    undefined = enter!(rng(tape=rows(values=(prevfloat(1.0),),probabilities=probabilities,old_state=255),
        native_results=(2,),semantic_results=(3,),cumulative=cumulative);
        probabilities,cumulative,canonical=probabilities,family=255)
    @test caught(() -> AMAPSim.sample_categorical(undefined,probabilities)) isa Replay.ReplayHalt
    @test undefined.audit.report["status"] == "unsupported_call"
    @test undefined.cursor == undefined.law_cursor == 1
    @test isempty(undefined.draws) && isempty(undefined.calls)
    @test undefined.active_call === nothing
end

@testitem "Categorical context and complete source vector are checked before the uniform" setup=[CategoricalProfileReplayFixtures] begin
    using .CategoricalProfileReplayFixtures: Replay,CDF,CANONICAL,rows,calls,rng,enter!,caught
    for (change,path) in (((axis_id=2,),"axis_id"),((test_cursor_zero_based=2,),"test_cursor_zero_based"))
        local tape_rng = enter!(rng(;context_change=change))
        @test caught(() -> AMAPSim.sample_categorical(tape_rng,CANONICAL)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test tape_rng.cursor == 1 && isempty(tape_rng.draws)
    end
    for (kwargs,path) in (((;query=2.0),"bearer_reference_age"),((;current=3.0),"current_reference_age"),
        ((;position=11.0),"branching_position_zero_based"),((;family=0),"categorical_previous_family"))
        local tape_rng = enter!(rng();kwargs...)
        @test caught(() -> AMAPSim.sample_categorical(tape_rng,CANONICAL)) isa Replay.ReplayHalt
        @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].$path"
        @test tape_rng.cursor == tape_rng.law_cursor == 1
    end
    expected = calls(rows();native_results=(0,1),semantic_results=(2,1))
    expected[1]["probabilities"][2] = .5
    tape_rng = enter!(rng(;expected))
    @test caught(() -> AMAPSim.sample_categorical(tape_rng,CANONICAL)) isa Replay.ReplayHalt
    @test tape_rng.audit.report["first_mismatch"]["path"] == "calls[1].probabilities"
    @test isempty(tape_rng.draws)
    wrong_canonical = enter!(rng())
    @test caught(() -> AMAPSim.sample_categorical(wrong_canonical,[.8,.2,0.0])) isa Replay.ReplayHalt
    @test wrong_canonical.audit.report["status"] == "unsupported_call"
    @test wrong_canonical.cursor == 1
end

@testitem "Categorical candidate copies isolate cursors logs and scopes while the first stop is sticky" setup=[CategoricalProfileReplayFixtures] begin
    using Random
    using Distributions
    using .CategoricalProfileReplayFixtures: Replay,CANONICAL,rng,enter!,caught
    source = enter!(rng())
    left,right = copy(source),copy(source)
    @test left.allow_categorical && right.allow_categorical
    @test AMAPSim.sample_categorical(left,CANONICAL) == 2
    @test source.cursor == right.cursor == 1
    @test isempty(source.calls) && isempty(right.calls)
    empty!(left.categorical_scope.probabilities)
    @test length(source.categorical_scope.probabilities) == length(right.categorical_scope.probabilities) == 3
    @test AMAPSim.sample_categorical(right,CANONICAL) == 2
    @test length(right.calls) == 1
    unsupported = enter!(rng())
    @test caught(() -> rand(unsupported,Categorical(CANONICAL))) isa Replay.ReplayHalt
    @test unsupported.cursor == 1
    first_stop = deepcopy(unsupported.audit.report)
    @test caught(() -> AMAPSim.sample_categorical(unsupported,CANONICAL)) isa Replay.ReplayHalt
    @test unsupported.audit.report == first_stop
end

@testitem "Categorical twenty-column parser keeps earlier tape formats exclusive" setup=[CategoricalProfileReplayFixtures] begin
    using .CategoricalProfileReplayFixtures: Replay,rows
    mktempdir() do directory
        local path = joinpath(directory,"tape.txt")
        local source = rows()
        write(path,"# retained numeric schema\n\n"*join((join(Tuple(row),' ') for row in source),'\n')*"\n")
        @test Replay.read_tape(path;allow_axillary=true,allow_interpolated=true,allow_categorical=true) == source
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_interpolated=true)
        write(path,join((join(Tuple(first(source)),' ') for _ in 1:257),'\n'))
        @test_throws ArgumentError Replay.read_tape(path;allow_axillary=true,allow_interpolated=true,allow_categorical=true)
    end
end

@testitem "Independent categorical source fixture retains the complete native stage and exact stream partitions" setup=[CategoricalProfileReplayFixtures] begin
    using SHA
    using .CategoricalProfileReplayFixtures: Replay,NATIVE,CDF,reference
    data = reference()
    expected,case = data.expected,data.case
    @test data.index["kind"] == "categorical_profile_reference"
    @test data.index["status"] == "cpp_stage_complete_no_julia_acceptance_implied"
    @test data.index["expected_data_origin"] == expected["provenance"]["expected_data_origin"] ==
        "native_cpp_categorical_profile_source"
    @test data.index["provenance"]["source_tree_sha256"] ==
        "30459faa11d88eef06a09fb5cda7530f0b6b1a405de7f0373791e4a0983de273"
    @test case["id"] == "merisier_stage2"
    @test read(data.paths["raw"]) == read(data.paths["record_raw"])
    @test expected["provenance"]["input_sha256"] == case["input"]["sha256"] ==
        "cf316a3ecd559c69a8b8091b867386ad125c17818c4b3648d8314612d936742a"
    @test expected["provenance"]["uniform_tape_sha256"] == case["tape"]["sha256"]
    @test expected["provenance"]["raw_sha256"] == case["raw"]["sha256"]
    @test expected["provenance"]["capture_manifest_sha256"] == case["capture_manifest"]["sha256"]
    @test expected["provenance"]["record_capture_manifest_sha256"] == case["record_capture_manifest"]["sha256"]
    @test expected["requested_stage"] == expected["terminal"]["requested_stage"] == 2
    @test expected["terminal"]["requested_stage_completed"] === true
    @test expected["terminal"]["profile_completed"] === true
    @test expected["terminal"]["stop_kind"] == "stage_complete"
    @test expected["terminal"]["process_exitcode"] == 1
    @test expected["terminal"]["harness_exitcode"] == 0
    @test expected["terminal"]["pending_branch_observation_count"] == 0
    @test !haskey(expected,"pending_event")
    @test length(expected["events"]) == case["event_count"] == 123
    @test count(row -> haskey(row,"pruning_event"),expected["events"]) == case["pruning_event_count"] == 9
    @test expected["growth_event_count"] == case["growth_event_count"] == 114
    @test length(expected["branches"]) == 63
    @test length(expected["axes"]) == case["final_axis_count"] == 55
    @test length(expected["calls"]) == case["uniform_count"] == 229
    @test length(expected["residences"]) == case["residence_count"] == 181
    @test length(expected["axillary_calls"]) == case["axillary_call_count"] == 38
    @test length(expected["categorical_calls"]) == case["categorical_call_count"] == 10
    # These are retained native0U observations, not direct Julia call matches.
    @test length(expected["categorical_deterministic"]) == case["categorical_deterministic_count"] == 55
    @test filter(row -> row["role_code"] in (4,5),expected["calls"]) == expected["residences"]
    @test filter(row -> row["role_code"] == 6,expected["calls"]) == expected["axillary_calls"]
    @test filter(row -> row["role_code"] == 7,expected["calls"]) == expected["categorical_calls"]
    first_call = first(expected["categorical_calls"])
    @test first_call["call_index"] == 143
    @test first_call["probabilities"] == NATIVE
    @test first_call["cumulative_probabilities"] == CDF
    @test (first_call["categorical_old_state"],first_call["categorical_previous_family"],
        first_call["branching_position_zero_based"],first_call["test_cursor_zero_based"],
        first_call["zone_index_zero_based"],first_call["growth_unit_test_count"]) == (2,2,12,1,0,14)
    @test (first_call["uniform_value"],first_call["result_zero_based"],first_call["semantic_result_one_based"]) == (.125,0,2)
    tape = Replay.read_tape(data.paths["tape"];allow_axillary=true,allow_interpolated=true,allow_categorical=true)
    @test length(tape) == 229
    for (index,row) in enumerate(tape)
        local wanted = expected["calls"][index]
        @test Tuple(getproperty(row,key) for key in Replay.CATEGORICAL_TAPE_FIELDS) ==
            Tuple(key == :value ? wanted["uniform_value"] : wanted[string(key)] for key in Replay.CATEGORICAL_TAPE_FIELDS)
    end
    @test Replay.checked_reference(expected;requested_stage=2,allow_axillary=true,
        allow_interpolated=true,allow_categorical=true) == expected
    @test_throws ArgumentError Replay.checked_reference(expected;requested_stage=2,
        allow_axillary=true,allow_interpolated=true)
end

@testitem "Native Merisier FPA and actual delayed kernel reproduce one isolated categorical call" setup=[CategoricalProfileReplayFixtures] begin
    using .CategoricalProfileReplayFixtures: Replay,NATIVE,CDF,CANONICAL,reference,microcall
    data = reference()
    measured = microcall(data)
    @test measured.transition.previous_state === AMAPSim.DelayedType1
    @test measured.transition.state === AMAPSim.DelayedType1
    @test collect(measured.transition.state_probabilities) ==
        [1-0.800000011921,0.800000011921,0.0]
    @test measured.rng.cursor == measured.rng.law_cursor == 2
    @test length(measured.rng.draws) == length(measured.rng.calls) == 1
    @test measured.rng.draws[1].value == measured.source["uniform_value"] == .125
    @test measured.rng.calls[1]["probabilities"] == measured.source["probabilities"] == NATIVE
    @test measured.rng.calls[1]["cumulative_probabilities"] == measured.source["cumulative_probabilities"] == CDF
    @test measured.rng.calls[1]["result_zero_based"] == measured.source["result_zero_based"] == 0
    @test measured.rng.calls[1]["semantic_result_one_based"] == measured.source["semantic_result_one_based"] == 2
    @test measured.rng.calls[1]["categorical_previous_family"] == 2
    @test measured.rng.calls[1]["test_cursor_zero_based"] == 1
    @test measured.rng.calls[1]["branching_position_zero_based"] == 12
    @test measured.rng.categorical_scope === nothing
    @test measured.rng.active_call === nothing
    @test measured.rng.audit.report === nothing
end
