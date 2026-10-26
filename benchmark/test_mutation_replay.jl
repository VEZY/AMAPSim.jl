"""Focused replay checks. Run in an exclusive disposable Kaimon child only."""
module AMAPSimMutationReplayChecks
using Test, AMAPSim, Serialization, TOML
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
isdefined(Main,:AMAPSimMutationLayers) || Base.include(Main,joinpath(@__DIR__,"mutation_layer_benchmark.jl"))
const L=Main.AMAPSimMutationLayers
const B=L.B
const R=L.R
function rng_bytes(state)
    io=IOBuffer();serialize(io,PSE.model_status(state.model,state.topology.plant).rng);take!(io)
end
function run()
    parameters=read_parameters(joinpath(pkgdir(AMAPSim),L.INPUTS.rauh))
    result=@testset "Mutation replay protocol" begin
        state=B.prepare(parameters;backend=:pse)
        vector=[1.0,2.0]
        operations=R.record!(state.topology) do
            parent_status=PSE.add_organ!(state.topology.axis,state.model,:+,:Axis,3;
                index=1,attributes=(ProbeName=:parent,ProbeVector=vector),use_status_adapter=false)
            parent=PSE.source_node(state.model,parent_status)
            child_status=PSE.add_organ!(parent,state.model,:/,:Leaf,8;
                index=1,attributes=Dict{Symbol,Any}(:ProbeName=>:child),use_status_adapter=false)
            child=PSE.source_node(state.model,child_status)
            MTG.node_attributes(child)[:ProbeWrite]=7
            delete!(MTG.node_attributes(child),:ProbeWrite)
            PSE.reparent_object!(state.model,MTG.node_id(child),MTG.node_id(state.topology.axis))
            MTG.reparent!(child,state.topology.axis)
            PSE.remove_object!(state.model,MTG.node_id(parent))
            MTG.prune!(parent)
            last_status=PSE.add_organ!(state.topology.axis,state.model,:/,:Leaf,8;
                index=2,attributes=(ProbeName=:temporary,),use_status_adapter=false)
            last=PSE.source_node(state.model,last_status)
            PSE.remove_object!(state.model,MTG.node_id(last));MTG.prune!(last)
            PSE.add_organ!(state.topology.axis,state.model,:/,:Leaf,8;
                index=3,attributes=(ProbeName=:after_prune,),use_status_adapter=false)
        end
        PSE.continue!(state.simulation;steps=0)
        @test !R.INSTALLED[] && !R.RECORDING[]
        @test Set(op.kind for op in operations)==Set([:add,:write,:delete_attribute,:pse_reparent,:mtg_reparent,:pse_remove,:mtg_prune])
        adds=filter(op->op.kind===:add,operations)
        @test adds[1].payload.attributes isa NamedTuple
        @test adds[2].payload.attributes isa Dict
        @test collect(keys(adds[2].payload.attributes))==[:ProbeName]
        @test adds[1].payload.attributes.ProbeVector !== vector
        expected=B.scientific_fingerprint(state)
        vector[1]=99.0
        @test adds[1].payload.attributes.ProbeVector==[1.0,2.0]
        @test adds[end].id>adds[end-1].id
        for backend in (:mtg,:mtg_dict,:pse)
            target=B.prepare(parameters;backend)
            before_rng=backend===:pse ? rng_bytes(target) : nothing
            owned=B.owned_tape(operations)
            @test owned[1].payload.attributes.ProbeVector !== adds[1].payload.attributes.ProbeVector
            B.replay!(target,owned);B.finish!(target)
            @test B.scientific_fingerprint(target)==expected
            @test Set(keys(target.nodes))==Set(MTG.traverse(target.topology.scene,MTG.node_id;type=Int))
            backend===:pse && @test rng_bytes(target)==before_rng
        end
        failure_state=B.prepare(parameters;backend=:pse)
        before=which(Base.setindex!,Tuple{MTG.ColumnarAttrs,Float64,Symbol})
        @test_throws "replay sentinel" R.record!(failure_state.topology) do
            MTG.node_attributes(failure_state.topology.axis)[:FailureProbe]=1
            error("replay sentinel")
        end
        @test !R.INSTALLED[] && !R.RECORDING[]
        after=which(Base.setindex!,Tuple{MTG.ColumnarAttrs,Float64,Symbol})
        @test after.file==before.file && after.line==before.line
        MTG.node_attributes(failure_state.topology.axis)[:FailureProbe]=2
        @test MTG.node_attributes(failure_state.topology.axis)[:FailureProbe]==2
    end
    counts=Test.get_test_counts(result)
    return (passed=counts.passes+counts.cumulative_passes,failed=counts.fails+counts.cumulative_fails,
        errors=counts.errors+counts.cumulative_errors)
end
end
