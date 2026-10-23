# Non-GL structural-oracle preflight. The Kaimon parent owns the process deadline.
const PREFLIGHT_STARTED_NS = time_ns()
using AMAPSim
using TOML, SHA
const PREFLIGHT_REPO = pkgdir(AMAPSim)
const PREFLIGHT_ORACLE_PATH = joinpath(PREFLIGHT_REPO, "examples", "interactive_growth", "pipeline-oracle.jl")
const PREFLIGHT_ORACLE_LOAD = @timed include(PREFLIGHT_ORACLE_PATH)
const Oracle = PipelineOracle
const Growth = Oracle.Diagnostics.Growth
const PREFLIGHT_FROZEN = "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin"
const PREFLIGHT_COMPARISON = "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-view-2026-10-22/comparison/comparison.toml"
const PREFLIGHT_OUTPUT = joinpath(get(ENV, "AMAPSIM_PERF3_OUTPUT_DIR", @__DIR__), "science-preflight.toml")

function preflight_metric(timing)
    return Dict{String,Any}("seconds" => timing.time,
        "compile_seconds" => timing.compile_time,
        "recompile_seconds" => timing.recompile_time,
        "allocated_bytes" => timing.bytes,
        "allocation_count" => Base.gc_alloc_count(timing.gcstats),
        "gc_seconds" => timing.gctime)
end

function preflight_checkpoint(report)
    temporary = PREFLIGHT_OUTPUT * ".partial"
    open(temporary, "w") do io
        TOML.print(io, report; sorted=true)
    end
    mv(temporary, PREFLIGHT_OUTPUT; force=true)
    return nothing
end

function preflight_paths()
    result = String[@__FILE__, PREFLIGHT_ORACLE_PATH,
        joinpath(PREFLIGHT_REPO, "examples", "interactive_growth", "engine.jl"),
        joinpath(PREFLIGHT_REPO, "benchmark", "perf3_geometry.jl"),
        joinpath(PREFLIGHT_REPO, "Project.toml"),
        joinpath(PREFLIGHT_REPO, "Manifest.toml"),
        PREFLIGHT_FROZEN, PREFLIGHT_FROZEN * ".toml", PREFLIGHT_COMPARISON]
    for (directory, _, files) in walkdir(joinpath(PREFLIGHT_REPO, "src"))
        for file in files
            endswith(file, ".jl") && push!(result, joinpath(directory, file))
        end
    end
    return sort!(unique!(result))
end

preflight_hashes(paths) = Dict(path => bytes2hex(sha256(read(path))) for path in paths)

function run_science_preflight()
    Base.JLOptions().opt_level == 0 || error("science preflight requires O0")
    Base.JLOptions().can_inline == 0 || error("science preflight requires inlining disabled")
    !ispath(PREFLIGHT_OUTPUT) || error("science preflight output already exists")
    paths = preflight_paths()
    before = preflight_hashes(paths)
    report = Dict{String,Any}("schema_version" => 1, "status" => "running",
        "scope" => "No GL, capture, geometry reconstruction or visual performance qualification; all 26 frozen live scientific/runtime/RNG checkpoints, repeated after reset.",
        "julia_version" => string(VERSION), "active_project" => Base.active_project(),
        "amapsim_source" => pathof(AMAPSim), "opt_level" => Int(Base.JLOptions().opt_level),
        "inline_enabled" => Int(Base.JLOptions().can_inline),
        "oracle_module_load" => preflight_metric(PREFLIGHT_ORACLE_LOAD),
        "source_sha256_before" => before, "rows" => Dict{String,Any}[],
        "profiles" => Dict{String,Any}[], "canonical_smokes" => Dict{String,Any}())
    preflight_checkpoint(report)
    oracle = nothing
    try
        left = Dict{Int,Int}()
        right = Dict{Int,Int}()
        for key in 1:32
            left[key] = 2key
        end
        for key in 32:-1:1
            right[key] = 2key
        end
        dictionary_equal = isequal(Oracle.stable_recursive_runtime(left),
            Oracle.stable_recursive_runtime(right))
        dictionary_equal || error("canonical dictionary insertion-order smoke differs")
        forward = AMAPSim.PriorityQueue{Int,Int}(Base.Order.Forward)
        forward_reordered = AMAPSim.PriorityQueue{Int,Int}(Base.Order.Forward)
        reverse = AMAPSim.PriorityQueue{Int,Int}(Base.Order.Reverse)
        for key in 1:4
            forward[key] = key
            reverse[key] = key
        end
        for key in 4:-1:1
            forward_reordered[key] = key
        end
        forward_equal = isequal(Oracle.stable_recursive_runtime(forward),
            Oracle.stable_recursive_runtime(forward_reordered))
        order_different = !isequal(Oracle.stable_recursive_runtime(forward),
            Oracle.stable_recursive_runtime(reverse))
        forward_equal || error("canonical priority queue insertion-order smoke differs")
        order_different || error("canonical priority queue ordering policy was omitted")
        report["canonical_smokes"] = Dict("dictionary_insertion_order_equal" => dictionary_equal,
            "priority_queue_insertion_order_equal" => forward_equal,
            "priority_queue_forward_reverse_different" => order_different)
        prepared = @timed Oracle.create_oracle(PREFLIGHT_FROZEN, PREFLIGHT_COMPARISON)
        oracle = prepared.value
        report["oracle_preparation"] = preflight_metric(prepared)
        preflight_checkpoint(report)
        for profile in (:rauh, :merisier)
            initialized = @timed Base.invokelatest(Growth.GrowthSession, profile;
                seed=1, max_horizon=3.0, step=0.25, frame_capacity=1, metric_capacity=1)
            controller = initialized.value
            profile_row = Dict{String,Any}("profile" => string(profile),
                "initialization" => preflight_metric(initialized), "checkpoint_count" => 0)
            push!(report["profiles"], profile_row)
            try
                for cycle in 1:2
                    if cycle == 2
                        resetting = @timed Base.invokelatest(Growth.reset!, controller)
                        profile_row["reset"] = preflight_metric(resetting)
                    end
                    for horizon in 0.0:0.25:3.0
                        if horizon > controller.live_horizon
                            Base.invokelatest(AMAPSim.advance_to!, controller.simulation, horizon)
                            controller.live_horizon = horizon
                        end
                        checked = @timed Base.invokelatest(Oracle.verify_live!, oracle, controller)
                        row = checked.value
                        row["cycle"] = cycle
                        row["validation"] = preflight_metric(checked)
                        push!(report["rows"], row)
                        profile_row["checkpoint_count"] += 1
                        preflight_checkpoint(report)
                        println("SCIENCE_PREFLIGHT profile=", profile, " cycle=", cycle,
                            " horizon=", horizon, " exact=true elapsed=",
                            (time_ns() - PREFLIGHT_STARTED_NS)/1e9)
                        flush(stdout)
                    end
                end
            finally
                Base.invokelatest(Growth.close!, controller)
            end
        end
        length(report["rows"]) == 52 || error("science preflight omitted a checkpoint")
        length(oracle.canonical_runtime) == 26 || error("independent runtime grid differs")
        report["status"] = "passed_scientific_preflight"
    catch exception
        report["status"] = "failed"
        report["error"] = sprint(showerror, exception)
        rethrow()
    finally
        if oracle !== nothing
            Base.invokelatest(Oracle.close_oracle!, oracle)
            report["oracle"] = Oracle.oracle_summary(oracle)
        end
        report["source_sha256_after"] = preflight_hashes(paths)
        report["source_files_unchanged"] = before == report["source_sha256_after"]
        report["source_files_unchanged"] || (report["status"] = "failed_source_changed")
        report["elapsed_seconds_including_imports"] = (time_ns() - PREFLIGHT_STARTED_NS)/1e9
        preflight_checkpoint(report)
        report["source_files_unchanged"] || error("science preflight sources changed")
    end
    println("SCIENCE_PREFLIGHT_COMPLETE checkpoints=", length(report["rows"]),
        " elapsed=", report["elapsed_seconds_including_imports"])
    flush(stdout)
    return nothing
end

run_science_preflight()
