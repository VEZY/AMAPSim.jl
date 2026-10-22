# Launch only through Kaimon in a fresh -O0 child. Do not import AMAPSim into
# Main before this file: that is the display-context variable being tested.
const REPR_DIAGNOSTIC_STARTED = time_ns()
module PipelineRuntimeReprDiagnostic
using AMAPSim, TOML, SHA
import PlantSimEngine as PSE
include(joinpath(pkgdir(AMAPSim), "benchmark", "perf3_geometry.jl"))
const G = AMAPSimPerf3Geometry
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "engine.jl"))
const OtherEngine = AMAPSimInteractiveGrowth

sha(value) = bytes2hex(sha256(repr(value)))
function status_parts(session)
    status = PSE.model_status(session.model, session.topology.plant)
    return Dict(string(name) => repr(getproperty(status, name))
        for name in propertynames(status) if name !== :rng)
end

function capture(session)
    record = G.live_record(session)
    return (record=record, digest=G.digest(record), parts=status_parts(session))
end

function run_diagnostic()
    receipt = TOML.parsefile(joinpath(@__DIR__, "..", "perf3-geometry-2026-10-22",
        "inputs", "frozen-inputs.bin.toml"))
    expected = only(row for row in receipt["snapshots"]
        if row["profile"] == "rauh" && row["horizon"] == 0.0)
    first = G.Growth.GrowthSession(:rauh; seed=1, max_horizon=3.0, step=0.25)
    second = OtherEngine.GrowthSession(:rauh; seed=1, max_horizon=3.0, step=0.25)
    try
        before = capture(first)
        other_before = capture(second)
        # Imports change visibility, not either session or its numerical state.
        Core.eval(Main, :(using AMAPSim, LinearAlgebra))
        after = capture(first)
        other_after = capture(second)
        changed = sort!([name for name in keys(before.parts)
            if before.parts[name] != after.parts[name]])
        components = [string(name) for name in keys(before.record)
            if !isequal(getproperty(before.record, name), getproperty(after.record, name))]
        fields = Dict(name => Dict("before" => before.parts[name],
            "after" => after.parts[name]) for name in changed)
        report = Dict{String,Any}(
            "status" => "diagnostic_complete",
            "frozen_stage0_digest" => expected["source_sha256"],
            "before_main_import_digest" => before.digest,
            "after_main_import_digest" => after.digest,
            "before_main_import_matches_frozen" => before.digest == expected["source_sha256"],
            "after_main_import_matches_frozen" => after.digest == expected["source_sha256"],
            "engine_module_contexts_equal_before" => before.record == other_before.record,
            "engine_module_contexts_equal_after" => after.record == other_after.record,
            "changed_live_record_components" => components,
            "changed_status_fields" => changed,
            "changed_status_representations" => fields,
            "attributes_identical_before_after_import" => before.record.attributes == after.record.attributes,
            "simulation_step_identical_before_after_import" => before.record.simulation_step == after.record.simulation_step,
            "architecture_rng_bytes_identical_before_after_import" =>
                before.record.architecture_rng.serialized_hex == after.record.architecture_rng.serialized_hex,
            "architecture_rng_matches_frozen" =>
                after.record.architecture_rng.serialized_hex == expected["architecture_rng_serialized_hex"],
            "parameter_representation_before" => before.record.parameters,
            "parameter_representation_after" => after.record.parameters,
            "julia_version" => string(VERSION),
        )
        output = joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "runtime-repr.toml")
        open(output, "w") do io
            TOML.print(io, report; sorted=true)
        end
        println("RUNTIME_REPR_DIAGNOSTIC before_matches=",report["before_main_import_matches_frozen"],
            " after_matches=",report["after_main_import_matches_frozen"],
            " changed_components=",components," changed_status_fields=",changed)
        return report
    finally
        G.Growth.close!(first)
        OtherEngine.close!(second)
    end
end
end
PipelineRuntimeReprDiagnostic.run_diagnostic()
println("RUNTIME_REPR_DIAGNOSTIC_COMPLETE seconds=",(time_ns()-REPR_DIAGNOSTIC_STARTED)/1e9)
