@testmodule Perf1BaselineFixtures begin
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim),"benchmark","perf1_baseline.jl"))
    const Perf = AMAPSimPerf1
end

@testitem "PERF-1 fingerprint distinguishes semantics while remapping runtime identities" setup=[Perf1BaselineFixtures] begin
    using .Perf1BaselineFixtures: Perf
    left = [(node_id=UInt64(17),parent_id=nothing,attr_State="active"),
        (node_id=UInt64(23),parent_id=UInt64(17),attr_State="ended")]
    right = [(node_id=UInt64(101),parent_id=nothing,attr_State="active"),
        (node_id=UInt64(108),parent_id=UInt64(101),attr_State="ended")]
    left_ids,right_ids = Dict(UInt64(17)=>1,UInt64(23)=>2),Dict(UInt64(101)=>1,UInt64(108)=>2)
    @test Perf.canonical(left,left_ids) == Perf.canonical(right,right_ids)
    @test Perf.canonical((branch_axis_ids=[17,23],),copy(left_ids)) ==
        Perf.canonical((branch_axis_ids=[101,108],),copy(right_ids))
    changed = copy(right)
    changed[2] = merge(changed[2],(;attr_State="dead"))
    @test Perf.canonical(left,copy(left_ids)) != Perf.canonical(changed,copy(right_ids))
    changed_parent = copy(right)
    changed_parent[2] = merge(changed_parent[2],(;parent_id=UInt64(108)))
    @test Perf.canonical(left,copy(left_ids)) != Perf.canonical(changed_parent,copy(right_ids))
    # Scheduler process identity is already a local ordinal, never a node ID.
    @test Perf.canonical((process_id=UInt64(7),),Dict(UInt64(7)=>1)) ==
        Perf.canonical((process_id=UInt64(7),),Dict(UInt64(7)=>99))
    @test Perf.canonical((process_id=UInt64(7),),Dict{UInt64,Int}()) !=
        Perf.canonical((process_id=UInt64(8),),Dict{UInt64,Int}())
end

@testitem "PERF-1 direct state selection includes physical attributes without extracting output tables" setup=[Perf1BaselineFixtures] begin
    using .Perf1BaselineFixtures: Perf
    import MultiScaleTreeGraph as MTG
    topology = AMAPSim.build_initial_topology(;runtime_scaffold=false)
    nodes = MTG.traverse(topology.scene,identity)
    ids = Dict(UInt64(MTG.node_id(node))=>i for (i,node) in enumerate(nodes))
    selected() = Perf.canonical(Perf.selected_snapshot(nodes),copy(ids))
    for (name,value) in ((:Length,1.0),(:Width,.1),(:Thickness,.05),
        (:GeometryPosition,(.1,.2,.3)),(:IndexFromTheoreticalEnd,4))
        @test name in Perf.ATTRIBUTES
        pop!(MTG.node_attributes(topology.internode),name,nothing)
        before = selected()
        topology.internode[name] = value
        @test selected() != before
        @test selected() == selected()
    end
end

@testitem "PERF-1 records one evaluation and portable partial checkpoints without launching engines" setup=[Perf1BaselineFixtures] begin
    using .Perf1BaselineFixtures: Perf
    using TOML
    @static if VERSION >= v"1.11"
        mktempdir() do directory
            output = joinpath(directory,"report.toml")
            report = Dict{String,Any}("status"=>"running","measurements"=>Dict{String,Any}[])
            calls = Ref(0)
            value = Perf.measure!(() -> (calls[] += 1; 42),report,"synthetic_probe",1,"warm",time_ns(),60.0,output)
            @test calls[] == 1 && value == 42
            row = only(report["measurements"])
            @test row["evals"] == 1
            @test row["allocated_bytes"] >= 0 && row["allocation_count"] >= 0
            @test row["seconds"] >= 0 && row["compile_seconds"] >= 0
            @test TOML.parsefile(output) == report
            @test !ispath(output*".partial")
            @test_throws Perf.BudgetStop Perf.measure!(() -> (calls[] += 1),report,
                "expired_probe",2,"warm",time_ns()-UInt64(2_000_000_000),1.0,output)
            @test calls[] == 1 && length(report["measurements"]) == 1
        end
    else
        # The opt-in timing harness requires Julia 1.11 @timed compilation fields.
        @test_skip VERSION >= v"1.11"
    end
    for invalid in (true,0,-1,11,1.0)
        @test_throws ArgumentError Perf.positive_integer(invalid,"samples")
    end
end
