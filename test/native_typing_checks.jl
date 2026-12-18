module NativeTypingChecks
using Test, Random
include(joinpath(@__DIR__, "native_pse_checks.jl"))
const Checks = NativePSEChecks
const Native = Checks.Native
const Adapter = Checks.Adapter
const PSE = Checks.PlantSimEngine
const Science = Native.NativeAMAPScientificCore

function run_checks()
    @testset "Native inference boundaries preserve scientific payloads" begin
        model = Native.NativeModel(Checks.BRANCH46; seed=17)
        state = deepcopy(first(model.plant.axes).state)
        rng = deepcopy(model.plant.rng)
        args = (state, model.plant.parameters, rng, state.next_time)
        result_type = Core.Compiler.return_type(Science.apical_plan!, Base.typesof(args...))
        @test result_type !== Union{}
        @test result_type <: Checks.AMAPSim.ApicalPlan
        closed_family = Checks.AMAPSim.ApicalPlan{Float64,Float64,D,N,
            Vector{NamedTuple},Vector{Int}} where {D<:Union{Nothing,Float64},N<:Union{Nothing,Float64}}
        @test result_type <: closed_family
        plan = Science.apical_plan!(args...)
        @test plan isa result_type
        @test plan isa Checks.AMAPSim.ApicalPlan
        @test isconcretetype(typeof(plan))
        updated = merge(plan, (growth_unit_ended=true, next_time=nothing))
        @test updated.growth_unit_ended
        @test updated.next_time === nothing
        @test updated.immediate_branches === plan.immediate_branches
        @test updated.floating_cleanup_lateral_indices === plan.floating_cleanup_lateral_indices
        @test_throws ArgumentError merge(plan, (unknown_scientific_field=1,))
        Science.finish_apical!(state, updated)
        @test state.next_time == Inf
        @test state.cycle === nothing
        @test state.growth_unit_node_id == 0
    end
    @testset "Native PSE identities keep concrete original value types" begin
        for id in (1, :one, (:plot, 1))
            model = Checks.build(; id, applications=(Checks.read_lengths(),))
            state = Adapter.native_state(model, PSE.ObjectId(id))
            @test isconcretetype(fieldtype(typeof(state), :plant_id))
            @test isconcretetype(valtype(typeof(state.registered)))
            @test state.plant_id.value === id
            simulation = PSE.run!(model; steps=1, outputs=:all)
            @test !isempty(state.registered)
            @test all(value -> value isa valtype(typeof(state.registered)), values(state.registered))
            @test all(PSE.final_state(simulation, object.id).Length ==
                PSE.final_state(simulation, object.id).length_seen
                for object in PSE.model_objects(model; scale=:IN))
            publisher = only(spec.model for spec in model.applications
                if spec.model isa Adapter.NativePropertyPublisher)
            @test publisher.properties == (:Length => :length,)
            @test (@inferred PSE.outputs_(publisher)) == PSE.outputs_(publisher)
        end
    end
    return nothing
end
end
