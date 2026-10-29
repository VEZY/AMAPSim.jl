"""Bounded measurements of the native coupled comparison, through Kaimon.

The measured call includes both carbon scenarios and their detached closing
display meshes. Source/package loading is outside the clocks. OpenGL publication
and framebuffer readback are measured separately by the graphical validation.
"""
module NativeCoupledViewerBenchmark

using AMAPSim, SHA, TOML
include(joinpath(pkgdir(AMAPSim), "examples", "interactive_growth", "coupled.jl"))
const C = AMAPSimCoupledGrowth
const GB = C.GB

function measured(f)
    ticks = ccall(:clock, Culong, ())
    result = @timed Base.invokelatest(f)
    cpu = Float64(ccall(:clock, Culong, ()) - ticks) /
        (Sys.iswindows() ? 1_000.0 : 1_000_000.0)
    return result.value, Dict("wall_seconds" => result.time,
        "cpu_seconds" => cpu, "compile_seconds" => result.compile_time,
        "recompile_seconds" => result.recompile_time,
        "allocated_bytes" => result.bytes, "gc_seconds" => result.gctime)
end

function frame_fingerprint(frame)
    # Dense primitive columns and boxed ownership tuples avoid encoding native
    # struct alignment padding as though it were observable geometry/state.
    vertices = Float32[value for point in GB.coordinates(frame.mesh) for value in point]
    indices = Int[convert(Int,index) for face in GB.faces(frame.mesh) for index in face]
    payload = (step=frame.step, horizon=frame.horizon,
        physical_seconds=frame.physical_seconds, vertices=vertices,
        indices=indices, native_slots=frame.face_to_node,
        owners=Any[owner.value for owner in frame.face_owners], ledger=frame.ledger)
    return bytes2hex(sha256(C._serialized_bytes(payload)))
end

function middle(values)
    ordered = sort!(collect(values))
    count = length(ordered)
    return isodd(count) ? ordered[(count+1)÷2] :
        (ordered[count÷2] + ordered[count÷2+1])/2
end

"""
    run_case(profile; warm_samples=3, output_path=nothing)

Measure one first observation and fresh warm comparisons. Each comparison owns
five endpoints per carbon case for the default four intervals to virtual age 2.
The scientific assertions and display fingerprints are outside measured calls.
Warm observations must contain no compilation or recompilation.
"""
function run_case(profile; warm_samples=3, output_path=nothing)
    warm_samples isa Integer && !(warm_samples isa Bool) && warm_samples > 0 ||
        throw(ArgumentError("warm_samples must be a positive integer"))
    settings = C.Settings(profile)
    rows = Dict{String,Any}[]
    accepted_fingerprints = nothing
    botanical_fingerprint = ""
    for sample in 1:(warm_samples+1)
        comparison, metrics = measured(() -> C.run_comparison(settings))
        fingerprints = (frame_fingerprint.(comparison.abundant.frames),
            frame_fingerprint.(comparison.limited.frames))
        accepted_fingerprints === nothing && (accepted_fingerprints = fingerprints)
        @assert fingerprints == accepted_fingerprints
        @assert comparison.abundant.architecture_rng == comparison.limited.architecture_rng
        @assert comparison.abundant.botanical_fingerprint == comparison.limited.botanical_fingerprint
        botanical_fingerprint = comparison.abundant.botanical_fingerprint
        if sample > 1
            @assert iszero(metrics["compile_seconds"])
            @assert iszero(metrics["recompile_seconds"])
        end
        for run in (comparison.abundant, comparison.limited), frame in run.frames
            @assert abs(frame.ledger.balance_residual_gC) <= 1e-10
            @assert length(frame.face_owners) == length(GB.faces(frame.mesh))
        end
        push!(rows, Dict("sample" => sample, "warm" => sample > 1,
            "metrics" => metrics,
            "retained_frames" => length(comparison.abundant.frames) + length(comparison.limited.frames),
            "abundant_final_faces" => length(GB.faces(last(comparison.abundant.frames).mesh)),
            "limited_final_faces" => length(GB.faces(last(comparison.limited.frames).mesh)),
            "abundant_construction_gC" => last(comparison.abundant.frames).ledger.construction_gC,
            "limited_construction_gC" => last(comparison.limited.frames).ledger.construction_gC))
    end
    warm = filter(row -> row["warm"], rows)
    medians = Dict(key => middle(row["metrics"][key] for row in warm)
        for key in keys(first(warm)["metrics"]))
    report = Dict("complete" => true, "profile" => string(profile),
        "steps" => settings.steps, "horizon" => settings.horizon,
        "botanical_fingerprint" => botanical_fingerprint,
        "samples" => rows, "warm_medians" => medians,
        "scope" => "Both abundant/limited native physiological runs and detached closing geometry captures. " *
            "Initial source/package loading excluded. First observation excluded from warm medians; " *
            "profiles share compiler caches and are not independent cold starts. " *
            "All comparisons use fresh native arenas/banks. No display or readback included. " *
            "Cumulative allocations are not peak or retained memory. Exact observable display/state " *
            "fingerprints and carbon invariants checked outside measured calls.")
    if output_path !== nothing
        open(output_path, "w") do io
            TOML.print(io, report; sorted=true)
        end
    end
    return report
end

end # module NativeCoupledViewerBenchmark
