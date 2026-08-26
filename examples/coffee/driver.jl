include(joinpath(@__DIR__, "workflow.jl"))
using .CoffeeScientificWorkflow

workflow = default_coffee_workflow()
run = run_coffee_workflow(
    workflow;
    record_path=joinpath(@__DIR__, "output", "coffee-workflow-record.toml"),
)

run.record
