@testmodule RauhFinalStateFixtures begin
    using AMAPSim
    import MultiScaleTreeGraph as MTG
    include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_final_state.jl"))
    const Final = AMAPSimRauhFinalState
    include(joinpath(pkgdir(AMAPSim),"dev","rauh_stage2_state_replay.jl"))
    const StateReplay = AMAPSimRauhStage2StateReplay
    const Replay = StateReplay.Replay
    function plumbing_rng(;finalizer=nothing)
        # Unused, synthetic constructor input: this RNG observes the callback,
        # never supplies a draw to the independently generated tiny plant.
        row = (event_index=0,axis_id=1,time=0.0,gu_index_zero_based=-1,
            cycle_index_zero_based=-1,test_cursor_zero_based=-1,role_code=4,
            law_code=3,n=-1.0,p=1.0,d=0,trial_index=1,value=.25)
        observation = Dict{String,Any}(string(key)=>value for (key,value) in pairs(row))
        merge!(observation,Dict("result"=>0,"uniform_count"=>1,"uniform_value"=>.25,
            "query_reference_age"=>0.0,"current_reference_age"=>0.0))
        observer = StateReplay.ZeroDrawObserver(Dict{String,Any}[];finalizer)
        return Replay.ResidenceTapeRNG([row],[observation];
            context_provider=_ -> error("finalizer plumbing must not request a random context"),
            state_observer=observer)
    end
    portable(value) = value isa AbstractDict ?
        all(key isa String && portable(item) for (key,item) in value) :
        value isa AbstractVector ? all(portable,value) :
        value isa Union{String,Bool,Integer,AbstractFloat}
    function fragment(;child=false)
        topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
        topology.growth_unit[:PhysiologicalAge] = 1
        topology.internode[:EmissionTime] = .04
        topology.internode[:AxisInternodeIndex] = 1
        topology.phytomer[:BirthTime] = .04
        ordinals = Dict{Int,Int}()
        if child
            attributes = copy(MTG.node_attributes(topology.axis))
            merge!(attributes,Dict(:InitialPhysiologicalAge=>80,:Nature=>2,:BirthTime=>2.0,
                :DevelopmentSiteCount=>0,:PhytomerCount=>0,:LateralProductionIndex=>3,
                :BearerAxisInternodeIndex=>1,:BearerInternodeID=>MTG.node_id(topology.internode)))
            axis = AMAPSim._amapsim_node(topology.phytomer,:+,:Axis,1,
                AMAPSim.AMAPSIM_MTG_SCALES.axis;attributes)
            ordinals[Int(MTG.node_id(axis))] = 7
        end
        site = (;axis_id=UInt64(MTG.node_id(topology.axis)),
            growth_unit_id=UInt64(MTG.node_id(topology.growth_unit)),
            cycle_id=UInt64(MTG.node_id(topology.growth_cycle)),
            zone_id=UInt64(MTG.node_id(topology.zone)),
            zone_test_index=1,cycle_test_index=1,growth_unit_test_index=1,axis_test_index=1,
            axis_internode_index=1,outcome=AMAPSim.RealizedDevelopmentSite,
            realized_object_id=UInt64(MTG.node_id(topology.internode)))
        return (;topology,rng=(;axis_ordinals=ordinals),site)
    end
end

@testitem "Finalizer callback uses a real tiny model and preserves portable failure receipts" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final,Replay,plumbing_rng,portable
    using PlantSimEngine: model_objects
    using TOML

    input = joinpath(pkgdir(AMAPSim),"test","fixtures","cpp_mechanisms",
        "synthetic_unbranched_stage1","input.fpa")
    generated = AMAPSim.generate_plant(input;stage=1,seed=1)
    sites = only(model_objects(generated.model;scale=:Plant)).status.development_sites
    events = AMAPSim.event_table(generated.model)
    @test length(events) == length(sites) == 2
    rng = plumbing_rng()
    actual = Final.project_final_state(generated.topology,rng,sites)
    # This local mirror tests callback plumbing only. It is neither an
    # independent C++ expectation nor evidence of native final-state parity.
    synthetic = deepcopy(actual)
    synthetic["axes"][1]["death"] = 1
    synthetic["axes"][1]["synthetic_metadata_probe"] = "not a compared observable"
    synthetic["growth_units"][1]["test_interval"] = .5
    synthetic["cycles"][1]["intrinsic_ended"] = true
    rng.state_observer.finalizer = Final.finalizer(synthetic)
    reference = Dict("events"=>events)
    @test Replay.finalize_observer!(rng.state_observer,generated.model,generated.topology,rng,reference) === nothing
    receipt = rng.state_observer.final_state
    @test receipt["status"] == "final_mtg_shared_state_matched"
    @test receipt["actual"] == actual
    @test receipt["matched_counts"] == Dict(section=>length(actual[section]) for section in Final.SECTIONS)
    @test receipt["additional_cpp_fields_not_compared"]["axes"] == ["death","synthetic_metadata_probe"]
    @test receipt["additional_cpp_fields_not_compared"]["growth_units"] == ["test_interval"]
    @test receipt["additional_cpp_fields_not_compared"]["cycles"] == ["intrinsic_ended"]
    @test !haskey(receipt["actual"]["axes"][1],"synthetic_metadata_probe")
    @test receipt["geometry_compared"] === false
    @test portable(receipt)
    @test TOML.parse(sprint(io -> TOML.print(io,receipt;sorted=true))) == receipt
    @test rng.cursor == rng.law_cursor == 1 && isempty(rng.draws) && isempty(rng.calls)
    candidate = copy(rng)
    @test candidate.state_observer !== rng.state_observer
    @test candidate.state_observer.final_state !== receipt
    candidate.state_observer.final_state["actual"]["axes"][1]["nature"] = 999
    @test receipt["actual"]["axes"][1]["nature"] == actual["axes"][1]["nature"]

    tampered = deepcopy(synthetic)
    tampered["axes"][1]["nature"] += 1
    failing = plumbing_rng(;finalizer=Final.finalizer(tampered))
    sibling = copy(failing)
    @test_throws Replay.ReplayHalt Replay.finalize_observer!(
        failing.state_observer,generated.model,generated.topology,failing,reference)
    report = failing.audit.report
    @test report["status"] == "first_divergence"
    @test report["stop_kind"] == "final_mtg_divergence"
    @test report["first_mismatch"] == Dict("path"=>"final_mtg.axes[1].nature",
        "expected"=>tampered["axes"][1]["nature"],"observed"=>actual["axes"][1]["nature"])
    @test failing.state_observer.final_state["status"] == "first_divergence"
    @test report["final_state"]["actual"] == actual
    @test portable(report)
    @test TOML.parse(sprint(io -> TOML.print(io,report;sorted=true))) == report
    @test failing.cursor == failing.law_cursor == 1 && isempty(failing.draws)
    @test sibling.audit === failing.audit
    @test_throws Replay.ReplayHalt Replay.ensure_running(sibling)
    @test sibling.audit.report === report
end

@testitem "Final attachment follows the physical internode rank across a failed-test gap" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final,fragment,MTG
    data = fragment(;child=true)
    child = only(filter(node -> MTG.symbol(node) == :Axis && node !== data.topology.axis,
        MTG.traverse(data.topology.scene,identity)))
    data.topology.phytomer[:LegacyAxisTestIndex] = 3
    data.topology.phytomer[:AxisInternodeIndex] = 2
    data.topology.internode[:AxisInternodeIndex] = 2
    child[:BearerAxisInternodeIndex] = 2
    site = merge(data.site,(;axis_test_index=3,axis_internode_index=2))
    state = Final.project_final_state(data.topology,data.rng,[site])
    @test state["axes"][2]["bearer_test_index_zero_based"] == 1
    @test state["tests"][1]["test_index_within_axis_zero_based"] == 2
    @test state["internodes"][1]["internode_index_within_axis_zero_based"] == 1
    child[:BearerAxisInternodeIndex] = 3
    @test_throws ArgumentError Final.project_final_state(data.topology,data.rng,[site])
end

@testitem "Final MTG projection uses real container ranks and emission time without guessing primary birth" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final,fragment
    data = fragment()
    state = Final.project_final_state(data.topology,data.rng,[data.site])
    @test all(length(state[key]) == 1 for key in Final.SECTIONS)
    @test state["axes"][1]["axis_id"] == 1
    @test state["axes"][1]["parent_axis_id"] == 0
    @test !haskey(state["axes"][1],"birth_time")
    @test !haskey(state["axes"][1],"bearer_test_index_zero_based")
    @test state["growth_units"][1]["physiological_age"] == 1
    @test state["zones"][1]["zone_index_zero_based"] == 0
    @test state["tests"][1]["test_index_within_axis_zero_based"] == 0
    @test state["tests"][1]["internode_count"] == 1
    @test state["internodes"][1]["birth_time"] == .04
    @test state["internodes"][1]["physiological_age_inherited_from_growth_unit"] == 1
    @test Final.canonical_reference(state) == state
    @test Final.first_difference(state,Final.canonical_reference(state)) === nothing
    # Historical ledger entries for removed scopes must not reappear in the MTG.
    removed = merge(data.site,(;growth_unit_id=typemax(UInt64)))
    @test Final.project_final_state(data.topology,data.rng,[data.site,removed]) == state
    data.topology.phytomer[:LegacyAxisTestIndex] = 2
    @test_throws ArgumentError Final.project_final_state(data.topology,data.rng,[data.site])
end

@testitem "Final MTG retains empty lateral axes with original construction identities and bearer links" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final,fragment
    data = fragment(;child=true)
    state = Final.project_final_state(data.topology,data.rng,[data.site])
    @test [row["axis_id"] for row in state["axes"]] == [1,7]
    child = state["axes"][2]
    @test child["parent_axis_id"] == 1
    @test child["growth_unit_count"] == child["realized_count"] == child["test_count"] == 0
    @test child["nature"] == 2
    @test child["physiological_age_initial"] == 80
    @test child["birth_time"] == 2.0
    @test child["lateral_production_index_zero_based"] == 2
    @test child["bearer_test_index_zero_based"] == 0
    @test length(state["growth_units"]) == 1
    @test Final.canonical_reference(state) == state
    delete!(data.rng.axis_ordinals,only(keys(data.rng.axis_ordinals)))
    @test_throws ArgumentError Final.project_final_state(data.topology,data.rng,[data.site])
end

@testitem "Final MTG comparison reports the first differing field and refuses incomplete native records" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final,fragment
    data = fragment()
    state = Final.project_final_state(data.topology,data.rng,[data.site])
    expected = deepcopy(state)
    expected["tests"][1]["test_index_within_axis_zero_based"] = 2
    @test Final.first_difference(state["tests"],expected["tests"],"final_mtg.tests") ==
        ("final_mtg.tests[1].test_index_within_axis_zero_based",2,0)
    @test Final.first_difference([],state["tests"],"final_mtg.tests") ==
        ("final_mtg.tests.length",1,0)
    delete!(expected["growth_units"][1],"physiological_age")
    @test_throws ArgumentError Final.canonical_reference(expected)
end

@testitem "Final MTG keeps empty zones and failed developmental positions without fabricating phytomers" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final,fragment,MTG
    data = fragment()
    empty_zone = AMAPSim._amapsim_node(data.topology.growth_cycle,:+,:Zone,2,
        AMAPSim.AMAPSIM_MTG_SCALES.zone;attributes=(ZoneIndex=2,
            ZoneKind="neoformed",DevelopmentSiteCount=0,PhytomerCount=0))
    failed = merge(data.site,(;zone_test_index=2,cycle_test_index=2,
        growth_unit_test_index=2,axis_test_index=2,outcome=AMAPSim.FailedDevelopmentSite,
        realized_object_id=nothing))
    for node in (data.topology.axis,data.topology.growth_unit,data.topology.growth_cycle,data.topology.zone)
        node[:DevelopmentSiteCount] = 2
    end
    state = Final.project_final_state(data.topology,data.rng,[data.site,failed])
    @test length(state["zones"]) == 2
    @test state["zones"][2]["zone_index_zero_based"] == 1
    @test state["zones"][2]["test_count"] == state["zones"][2]["internode_count"] == 0
    @test state["growth_units"][1]["zone_count"] == state["cycles"][1]["zone_count"] == 2
    @test length(state["tests"]) == 2 && length(state["internodes"]) == 1
    @test state["tests"][2]["test_index_within_axis_zero_based"] == 1
    @test state["tests"][2]["internode_count"] == 0
    # Source-unavailable times are not manufactured for failed tests.
    @test !haskey(state["tests"][2],"birth_time")
end

@testitem "Final physical reference is authenticated separately from Julia observations" setup=[RauhFinalStateFixtures] begin
    using .RauhFinalStateFixtures: Final
    source = Final.load_reference()
    @test source["requested_stage"] == 2
    @test [length(source[key]) for key in Final.SECTIONS] == [150,73,73,87,195,195]
    @test sum(length(source[key]) for key in Final.SECTIONS) == 773
    @test count(row -> row["growth_unit_count"] == 0,source["axes"]) == 78
    @test all(row -> row["internode_count"] == 1,source["tests"])
    canonical = Final.canonical_reference(source)
    primary = only(filter(row -> row["axis_id"] == 1,canonical["axes"]))
    @test !haskey(primary,"birth_time") && !haskey(primary,"bearer_test_index_zero_based")
    @test !haskey(first(canonical["growth_units"]),"test_interval")
    @test !haskey(first(canonical["cycles"]),"intrinsic_ended")
end
