"""Sample allocations on the ordinary architecture path. Include/run via Kaimon.

Call `ArchitectureAllocationProfile.run(; output="profile.toml")`. Each case
retains its first observation separately, times fresh deterministic repetitions,
then profiles another fresh run. Parsing, initialization, explicit GC, equality
checks and report I/O are outside growth clocks. Only repetitions with zero
compilation/recompilation enter the warm summary. Including this file runs no
simulation and installs no method interception.

Equality uses the existing scientific/runtime/registry fingerprint contracts,
plus every event-queue field and the last processed event ID. Rendering caches
and private engine execution caches are outside this comparison. Sampled bytes
and counts are observations, not estimates of total allocations; inclusive
stack attribution overlaps and depends on inlining and available debug frames.
"""
module ArchitectureAllocationProfile

using AMAPSim, Profile, SHA, Serialization, TOML
import PlantSimEngine as PSE
import MultiScaleTreeGraph as MTG
include("parameter_layout_benchmark.jl")
const B = ParameterLayoutBenchmark
const L = B.L

function save(output, report)
    open(output * ".partial", "w") do io
        TOML.print(io, L._toml(report); sorted=true)
    end
    mv(output * ".partial", output; force=true)
    return nothing
end

function fingerprints(state)
    status = PSE.model_status(state.model, state.topology.plant)
    queue = status.event_queue
    payload = (;
        next_event_id=queue.next_event_id, next_sequence=queue.next_sequence,
        next_process_id=queue.next_process_id, legacy_order=queue.legacy_order,
        process_ids=sort!(collect(queue.process_ids); by=first),
        priorities=sort!([(id.value, priority) for (id, priority) in queue.priorities]; by=first),
        events=sort!([(id.value, event) for (id, event) in queue.events]; by=first),
        last_event_id=status.last_event_id,
    )
    io = IOBuffer()
    serialize(io, payload)
    return (;
        scientific=L.B.scientific_fingerprint(state.topology.scene),
        runtime=L.runtime_fingerprint(state), registry=L.registry_fingerprint(state),
        queue_sha256=bytes2hex(sha256(take!(io))),
        pending_event_count=length(queue), processed_events=status.processed_events,
    )
end

fresh(profile) = B.prepare(read_parameters(joinpath(pkgdir(AMAPSim), getproperty(L.INPUTS, profile))))

function observe(profile, stage)
    state = fresh(profile)
    GC.gc()
    timing = @timed B.grow!(state, stage)
    return (; metrics=L.metric(timing), fingerprint=fingerprints(state))
end

function shorttype(type)
    type isa UnionAll && (type = Base.unwrap_unionall(type))
    return type isa DataType ? string(parentmodule(type), ".", nameof(type)) : string(typeof(type))
end

function source_frame(frame, roots)
    file = replace(string(frame.file), '\\' => '/')
    for (name, root) in roots
        startswith(file, root * "/src/") || continue
        relative = name * chopprefix(file, root)
        return (; file=relative, site=string(relative, ":", frame.line, " ", first(string(frame.func), 120)))
    end
    return nothing
end

function add!(entries, key, bytes)
    previous = get(entries, key, (0, 0))
    entries[key] = (previous[1] + bytes, previous[2] + 1)
    return nothing
end

function topentries(entries, limit)
    ordered = sort!(collect(entries); by=entry -> (last(entry)[1], first(entry)), rev=true)
    return [Dict("site" => key, "sampled_bytes" => bytes, "sampled_count" => count)
        for (key, (bytes, count)) in first(ordered, min(limit, length(ordered)))]
end

function aggregate(allocations, roots)
    exclusive = Dict{String,Tuple{Int,Int}}()
    inclusive = Dict{String,Tuple{Int,Int}}()
    files = Dict{String,Tuple{Int,Int}}()
    types = Dict{String,Tuple{Int,Int}}()
    attributed = 0
    sampled_bytes = 0
    for allocation in allocations
        sampled_bytes += allocation.size
        add!(types, shorttype(allocation.type), allocation.size)
        frames = filter(!isnothing, [source_frame(frame, roots) for frame in allocation.stacktrace])
        if !isempty(frames)
            attributed += 1
            add!(exclusive, first(frames).site, allocation.size)
            add!(files, first(frames).file, allocation.size)
        end
        for site in unique([frame.site for frame in frames])
            add!(inclusive, site, allocation.size)
        end
    end
    return Dict{String,Any}(
        "sample_count" => length(allocations), "sampled_bytes" => sampled_bytes,
        "attributed_sample_count" => attributed,
        "exclusive_source_files" => topentries(files, 30),
        "exclusive_sites" => topentries(exclusive, 40),
        "inclusive_sites" => topentries(inclusive, 30), "types" => topentries(types, 20),
    )
end

function profile_sample(profile, stage, rate, reference, roots)
    state = fresh(profile)
    GC.gc()
    Profile.Allocs.clear()
    try
        Profile.Allocs.@profile sample_rate=rate B.grow!(state, stage)
        fingerprints(state) == reference || error("profile state/queue/RNG differs for $profile at $stage")
        data = Profile.Allocs.fetch()
        summary = aggregate(data.allocs, roots)
        summary["sample_rate"] = rate
        summary["state_queue_rng_equal"] = true
        return summary
    finally
        Profile.Allocs.clear()
    end
end

function warm_summary(measurements)
    warm = filter(row -> iszero(row["compile_seconds"]) && iszero(row["recompile_seconds"]), measurements)
    result = Dict{String,Any}("sample_count" => length(warm),
        "all_repetitions_zero_compilation" => length(warm) == length(measurements))
    for key in ("seconds", "allocated_bytes", "allocation_count", "gc_seconds")
        isempty(warm) && continue
        values = sort!([row[key] for row in warm])
        count = length(values)
        result[key * "_minimum"] = first(values)
        result[key * "_median"] = isodd(count) ? values[(count+1)÷2] : (values[count÷2] + values[count÷2+1]) / 2
    end
    return result
end

function run(; output, profiles=((:merisier, 6.0, 0.001), (:rauh, 8.0, 0.0001)), repetitions=2)
    repetitions isa Integer && !(repetitions isa Bool) && repetitions >= 1 ||
        throw(ArgumentError("repetitions must be a positive integer"))
    output = abspath(output)
    mkpath(dirname(output))
    roots = [(name, replace(pkgdir(package), '\\' => '/'))
        for (name, package) in (("AMAPSim", AMAPSim), ("PlantSimEngine", PSE), ("MultiScaleTreeGraph", MTG))]
    report = Dict{String,Any}(
        "schema_version" => 1,
        "scope" => "Normal complete architecture growth, native geometry bookkeeping; no mesh/light/physiology or mutation replay",
        "sample_caveat" => "Sampled bytes/counts are observed samples, not allocation totals; inclusive sites overlap; inlining/debug information affects attribution",
        "equality_scope" => "Scientific topology/attributes, bud and branching states, traces/ledgers, registry, complete serialized RNG and event queue; execution/render caches excluded",
        "environment" => Dict("julia" => string(VERSION), "cpu" => Sys.CPU_NAME,
            "machine" => Sys.MACHINE, "threads" => Threads.nthreads(),
            "opt_level" => Int(Base.JLOptions().opt_level), "project" => something(Base.active_project(), ""),
            "source_roots" => Dict(roots),
            "package_versions" => Dict(name => string(Base.pkgversion(package))
                for (name, package) in (("AMAPSim", AMAPSim), ("PlantSimEngine", PSE), ("MultiScaleTreeGraph", MTG)))),
        "cases" => Any[], "phase" => "starting",
    )
    try
        for (profile, stage, rate) in profiles
            profile isa Symbol && hasproperty(L.INPUTS, profile) || throw(ArgumentError("unknown profile $profile"))
            stage isa Real && isfinite(stage) && stage >= 0 || throw(ArgumentError("stage must be finite and nonnegative"))
            rate isa Real && isfinite(rate) && 0 < rate <= 1 || throw(ArgumentError("sample rate must lie in (0, 1]"))
            @info "architecture allocation profile: first observation" profile stage
            first_observation = observe(profile, stage)
            reference = first_observation.fingerprint
            input = joinpath(pkgdir(AMAPSim), getproperty(L.INPUTS, profile))
            row = Dict{String,Any}("profile" => string(profile), "stage" => Float64(stage),
                "input" => input, "input_sha256" => bytes2hex(sha256(read(input))),
                "first_observation" => first_observation.metrics, "fingerprint" => reference,
                "measurements" => Any[])
            push!(report["cases"], row)
            for iteration in 1:repetitions
                @info "architecture allocation profile: timing" profile stage iteration
                current = observe(profile, stage)
                current.fingerprint == reference || error("repetition state/queue/RNG differs for $profile at $stage")
                push!(row["measurements"], current.metrics)
                report["phase"] = "timing-complete"
                save(output, report)
            end
            row["warm_summary"] = warm_summary(row["measurements"])
            @info "architecture allocation profile: sampled allocations" profile stage rate
            row["allocations"] = profile_sample(profile, stage, rate, reference, roots)
            row["state_queue_rng_equal"] = true
            report["phase"] = "case-complete"
            save(output, report)
        end
        report["phase"] = "complete"
        save(output, report)
        return (; cases=length(report["cases"]), state_queue_rng_equal=true, output)
    finally
        Profile.Allocs.clear()
    end
end

end
