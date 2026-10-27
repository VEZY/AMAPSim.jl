"""Architecture-only experiment: register all MTG identities, retain only active status variables.

The original complete MTG remains canonical for scientific organ attributes.
Non-plant objects have only :node plus explicit initial values in runtime Status.
A coupled application must supply an explicit per-scale list of its required
source-backed ports instead; this policy is not a transparent coupling default.
"""
module SelectedArchitectureStatus
using AMAPSim
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
const C=Main.RuntimeArchitectureComparison
struct PlantRuntimeOnly{I}
    initializer::I
end
function (policy::PlantRuntimeOnly)(node)
    MTG.symbol(node)===AMAPSim.AMAPSIM_MTG_SYMBOLS.plant&&return policy.initializer(node)
    return PSE.Status(node=node)
end
function organ_status(node,adapted,initial)
    MTG.symbol(node)===AMAPSim.AMAPSIM_MTG_SYMBOLS.plant&&throw(ArgumentError(
        "selected-status benchmark does not support creating new plants"))
    # No scientific attrs are mirrored into passive architecture statuses.
    # Preserve all explicit initial variables and their shallow value aliases.
    values=initial isa PSE.Status ? NamedTuple(initial) : initial
    values===nothing&&(values=NamedTuple())
    return PSE.Status(merge((;pairs(values)...),(;node)))
end
function prepare(parameters,variant)
    variant===:current||throw(ArgumentError("selected-status case uses the ordinary topology"))
    topology=build_initial_topology(parameters;stage=0)
    nodes=AMAPSim._validated_model_scene_preorder(topology.scene)
    AMAPSim._validate_parameterized_model_seed(nodes,parameters)
    AMAPSim._validate_initial_axis_categories!(topology.scene,nothing)
    initializer=AMAPSim._StatusInitializer{Float64}(0.0,parameters,1,nothing,nothing,nothing,false)
    architecture=PSE.ModelSpec(AMAPSim.ArchitectureDevelopment{Float64}();
        name=:architecture_development,on=PSE.Many(scale=AMAPSim.AMAPSIM_MTG_SYMBOLS.plant))
    model=PSE.CompositeModel(topology.scene;status=PlantRuntimeOnly(initializer),
        status_factory=organ_status,applications=(architecture,))
    C.install_runtime!(model,topology.plant,:current)
    simulation=PSE.run!(model;steps=0,outputs=:none)
    @assert all(object->object.scale===AMAPSim.AMAPSIM_MTG_SYMBOLS.plant||
        propertynames(object.status)==(:node,),PSE.model_objects(model))
    return (;topology,model,simulation)
end
end
