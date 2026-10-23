module AMAPSimMaterializationCountProbe

const STARTED = time_ns()
const IMPORTS = @timed @eval using PlantGeom, TOML
const PG = PlantGeom

function fixed_count!(cache, name::Symbol)
    c = cache.last
    if name === :hits
        cache.last = (hits=c.hits + 1, misses=c.misses, fallbacks=c.fallbacks, evictions=c.evictions)
    elseif name === :misses
        cache.last = (hits=c.hits, misses=c.misses + 1, fallbacks=c.fallbacks, evictions=c.evictions)
    elseif name === :fallbacks
        cache.last = (hits=c.hits, misses=c.misses, fallbacks=c.fallbacks + 1, evictions=c.evictions)
    elseif name === :evictions
        cache.last = (hits=c.hits, misses=c.misses, fallbacks=c.fallbacks, evictions=c.evictions + 1)
    else
        error("unsupported test counter")
    end
    return nothing
end

Base.@noinline function hits_loop!(counter, cache, n)
    for _ in 1:n
        counter(cache, :hits)
    end
    return cache.last
end

Base.@noinline function all_counts_loop!(counter, cache, n)
    for _ in 1:n
        counter(cache, :hits)
        counter(cache, :misses)
        counter(cache, :fallbacks)
        counter(cache, :evictions)
    end
    return cache.last
end

Base.@noinline function signatures_loop(geometry, n)
    signature = nothing
    for _ in 1:n
        signature = PG._materialization_signature(geometry)
    end
    return signature
end

Base.@noinline function lookups_loop(cache, signature, n)
    matched = 0
    for _ in 1:n
        entry = get(cache.entries, 1, nothing)
        matched += entry !== nothing && isequal(entry.signature, signature)
    end
    return matched
end

Base.@noinline function hits_complete_loop(cache, kept, geometry, n)
    vertex_count = 0
    for _ in 1:n
        mesh = PG._cached_geometry_mesh!(cache, kept, 1, geometry)
        vertex_count += PG.nvertices(mesh)
    end
    return vertex_count
end

function record(t, n)
    return Dict{String,Any}(
        "iterations" => n,
        "seconds" => t.time,
        "allocated_bytes" => t.bytes,
        "gc_seconds" => t.gctime,
        "compile_seconds" => t.compile_time,
        "recompile_seconds" => t.recompile_time,
        "nanoseconds_per_iteration" => t.time * 1e9 / n,
        "bytes_per_iteration" => t.bytes / n,
    )
end

function run_probe()
    report = Dict{String,Any}(
        "status" => "running", "plantgeom_source" => pkgdir(PG),
        "opt_level" => Base.JLOptions().opt_level,
        "imports" => record(IMPORTS, 1), "samples" => Any[],
    )
    cache = PG.GeometryMaterializationCache()
    for counter in (PG._count_materialization!, fixed_count!)
        empty!(cache)
        hits_loop!(counter, cache, 100)
        @assert cache.last == (hits=100, misses=0, fallbacks=0, evictions=0)
        empty!(cache)
        all_counts_loop!(counter, cache, 100)
        @assert cache.last == (hits=100, misses=100, fallbacks=100, evictions=100)
    end
    geometry = PG.ExtrudedTubeGeometry(
        [(0.0, 0.0, 0.0), (1.0, 0.0, 0.0)];
        n_sides=8, radii=[0.7, 1.0], torsion=false,
        transformation=PG.AffineMap(
            [1.0 0.0 0.0; 0.0 1.0 0.0; 0.0 0.0 1.0], [0.1, 0.2, 0.3],
        ),
    )
    empty!(cache)
    kept = Set{Int}()
    PG._cached_geometry_mesh!(cache, kept, 1, geometry)
    signature = PG._materialization_signature(geometry)
    signatures_loop(geometry, 100)
    @assert lookups_loop(cache, signature, 100) == 100
    @assert hits_complete_loop(cache, kept, geometry, 100) == 100 * PG.nvertices(cache.entries[1].mesh)

    n = 100_000
    for repetition in 1:5
        # Alternate timing order to avoid a systematic first/last bias.
        counters = isodd(repetition) ?
            (("current", PG._count_materialization!), ("fixed", fixed_count!)) :
            (("fixed", fixed_count!), ("current", PG._count_materialization!))
        for (label, counter) in counters
            for (kind, loop) in (("hits", hits_loop!), ("all_four_counts", all_counts_loop!))
                empty!(cache)
                timing = @timed loop(counter, cache, n)
                @assert cache.last.hits == n
                if kind == "all_four_counts"
                    @assert all(==(n), values(cache.last))
                else
                    @assert cache.last.misses == cache.last.fallbacks == cache.last.evictions == 0
                end
                push!(report["samples"], merge(record(timing, n), Dict(
                    "kind" => "counter_" * kind, "variant" => label,
                    "repetition" => repetition,
                )))
            end
        end
        empty!(cache)
        PG._cached_geometry_mesh!(cache, kept, 1, geometry)
        for (kind, call) in (
            ("signature", () -> signatures_loop(geometry, n)),
            ("lookup_existing_signature", () -> lookups_loop(cache, signature, n)),
            ("complete_cache_hit", () -> hits_complete_loop(cache, kept, geometry, n)),
        )
            call() # Compile closure outside the measured repetition.
            timing = @timed call()
            push!(report["samples"], merge(record(timing, n), Dict(
                "kind" => kind, "variant" => "current", "repetition" => repetition,
            )))
        end
    end
    report["status"] = "passed_count_probe"
    report["elapsed_seconds_including_imports"] = (time_ns() - STARTED) / 1e9
    output = joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"], "count-probe.toml")
    open(output, "w") do io
        TOML.print(io, report; sorted=true)
    end
    return nothing
end

run_probe()
end
