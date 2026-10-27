# Include after measure.jl in each warmed Kaimon arm; execute alternating arms.
# macOS arm64 _time.h: CLOCKS_PER_SEC=1000000; arm/_types.h: clock_t=unsigned long.
const ORGAN_CLOCKS_PER_SECOND = 1_000_000.0
function cpu_sample(profile, stage; arm, round)
    @assert Sys.isapple() && Sys.ARCH in (:aarch64, :arm64)
    @assert haskey(EXPECTED, profile) "Load baseline controls before paired timing"
    parameters = AMAPSim.read_parameters(joinpath(ROOT, getproperty(L.INPUTS, profile)))
    state = A.B.prepare(parameters)
    GC.gc()
    start_cpu = ccall(:clock, Culong, ())
    timing = @timed Base.invokelatest(A.B.grow!, state, stage)
    end_cpu = ccall(:clock, Culong, ())
    @assert start_cpu != typemax(Culong) && end_cpu != typemax(Culong)
    cpu_seconds = Float64(end_cpu - start_cpu) / ORGAN_CLOCKS_PER_SECOND
    fingerprint = A.fingerprints(state)
    @assert fingerprint == EXPECTED[profile] "Scientific/state/queue/RNG fingerprint changed"
    warm = iszero(timing.compile_time) && iszero(timing.recompile_time)
    row = Dict{String,Any}(
        "profile" => string(profile), "stage" => stage,
        "arm" => string(arm), "round" => round, "warm" => warm,
        "cpu_seconds" => cpu_seconds, "growth" => L.metric(timing),
        "fingerprint" => fingerprint, "counts" => counts(state),
        "state_queue_rng_equal" => true,
    )
    output = joinpath(OUT, "paired-cpu-$(arm).toml")
    report = isfile(output) ? TOML.parsefile(output) : Dict{String,Any}(
        "samples" => Any[], "clock_ticks_per_second" => ORGAN_CLOCKS_PER_SECOND,
        "clock_scope" => "Process CPU, all threads; parsing/init/explicit GC/fingerprints excluded",
        "clock_header" => "/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/usr/include/_time.h:93",
        "julia" => string(VERSION), "project" => Base.active_project(),
        "amapsim" => ROOT, "pse" => pkgdir(PlantSimEngine),
        "mtg" => pkgdir(MultiScaleTreeGraph), "threads" => Threads.nthreads(),
    )
    push!(report["samples"], row)
    open(output * ".partial", "w") do io
        TOML.print(io, L._toml(report); sorted=true)
    end
    mv(output * ".partial", output; force=true)
    warm || @info "Cold CPU sample recorded and excluded from warm summaries" profile
    return (; profile, round, cpu_seconds, wall_seconds=timing.time,
        compile_seconds=timing.compile_time, recompile_seconds=timing.recompile_time,
        allocated_bytes=timing.bytes, warm)
end
