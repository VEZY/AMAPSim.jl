"""
    select_model_variant(rule, status, environment, constants, context)

Return the symbol or string identifier of the model variant that a
[`SwitchingModel`](@ref) should execute for the current call. Reusable rule
types extend this function. Function rules may accept `(status, environment,
constants, context)`, `(status, context)`, or `(context)`.
"""
function select_model_variant(rule, status, environment, constants, context)
    throw(MethodError(
        select_model_variant,
        (rule, status, environment, constants, context),
    ))
end

function select_model_variant(
    rule::Function,
    status,
    environment,
    constants,
    context,
)
    applicable(rule, status, environment, constants, context) &&
        return rule(status, environment, constants, context)
    applicable(rule, status, context) && return rule(status, context)
    applicable(rule, context) && return rule(context)
    throw(ArgumentError(
        "switch selection function must accept (status, environment, " *
        "constants, context), (status, context), or (context)",
    ))
end

"""
    SwitchingModel(models; select)
    SwitchingModel(; select, variants...)

Predeclare several contract-compatible PlantSimEngine models behind one stable
application. `select_model_variant(select, ...)` chooses a variant by its
`NamedTuple` key for every model call. All variants must implement the same
process and declared input, output, and environment-variable contract.

The wrapper changes algorithmic behavior without changing the compiled
application graph. Every variant uses the same object status, so this is
appropriate only when the variants intentionally share state semantics. It
does not perform arbitrary state migration.
"""
struct SwitchingModel{M,S} <: PlantSimEngine.AbstractModel
    models::M
    selector::S
end

function SwitchingModel(models::NamedTuple; select)
    length(models) >= 2 || throw(ArgumentError(
        "SwitchingModel requires at least two named model variants",
    ))
    for name in keys(models)
        _application_name(name)
    end
    first_model = first(values(models))
    first_model isa PlantSimEngine.AbstractModel || throw(ArgumentError(
        "switch variant $(repr(first(keys(models)))) must be a PlantSimEngine " *
        "AbstractModel, got $(typeof(first_model))",
    ))
    for (name, model) in pairs(models)
        context = "switch variant $(repr(name))"
        _validate_replacement_contract(first_model, model, context)
    end
    return SwitchingModel(models, select)
end

function SwitchingModel(; select, variants...)
    return SwitchingModel((; variants...); select)
end

_first_switch_model(model::SwitchingModel) = first(values(model.models))

PlantSimEngine.process(model::SwitchingModel) =
    PlantSimEngine.process(_first_switch_model(model))
PlantSimEngine.inputs_(model::SwitchingModel) =
    PlantSimEngine.inputs_(_first_switch_model(model))
PlantSimEngine.outputs_(model::SwitchingModel) =
    PlantSimEngine.outputs_(_first_switch_model(model))
PlantSimEngine.variable_contracts_(model::SwitchingModel) =
    PlantSimEngine.variable_contracts_(_first_switch_model(model))
PlantSimEngine.dep(model::SwitchingModel) =
    PlantSimEngine.dep(_first_switch_model(model))
PlantSimEngine.timespec(model::SwitchingModel) =
    PlantSimEngine.timespec(_first_switch_model(model))
PlantSimEngine.output_policy(model::SwitchingModel) =
    PlantSimEngine.output_policy(_first_switch_model(model))
PlantSimEngine.timestep_hint(model::SwitchingModel) =
    PlantSimEngine.timestep_hint(_first_switch_model(model))
PlantSimEngine.environment_hint(model::SwitchingModel) =
    PlantSimEngine.environment_hint(_first_switch_model(model))
PlantSimEngine.environment_inputs_(model::SwitchingModel) =
    PlantSimEngine.environment_inputs_(_first_switch_model(model))
PlantSimEngine.environment_outputs_(model::SwitchingModel) =
    PlantSimEngine.environment_outputs_(_first_switch_model(model))

function _selected_switch_model(model, status, environment, constants, context)
    selected = select_model_variant(
        model.selector,
        status,
        environment,
        constants,
        context,
    )
    selected isa Union{Symbol,AbstractString} || throw(ArgumentError(
        "switch selection must return a symbol or string variant identifier, " *
        "got $(typeof(selected))",
    ))
    identifier = Symbol(selected)
    haskey(model.models, identifier) || throw(ArgumentError(
        "switch selected unknown variant $(repr(identifier)); available " *
        "variants are $(keys(model.models))",
    ))
    return model.models[identifier]
end

function PlantSimEngine.run!(
    model::SwitchingModel,
    status,
    environment,
    constants=nothing,
    context=nothing,
)
    selected = _selected_switch_model(
        model,
        status,
        environment,
        constants,
        context,
    )
    return PlantSimEngine.run!(
        selected,
        status,
        environment,
        constants,
        context,
    )
end
