"""CPU comparison for the ecophysiology project. See benchmark/README.md."""
module FixedCanopyProfile

using Dates: DateTime, Hour
using PlantMeteo: Atmosphere
import ..CoffeeCarbon as Coffee
import ..CoffeeFixedCanopy as Adapter
import ..FixedCanopy as Fixed
import ArchimedLight as AL
import PlantSimEngine as PSE

function stand(side)
    side isa Integer && side > 0 || throw(ArgumentError("positive grid size required"))
    offset(i) = 0.5 * (i - (side + 1) / 2)
    return [Coffee.C.coffee(2, offset(x); y_m=offset(y)) for y in 1:side for x in 1:side]
end

function weather()
    # Change flux at constant direction, direction at constant flux, then
    # darkness and a return to the original illumination at a later date.
    sky = ((400., 270.), (280., 270.), (280., 90.), (0., 90.), (400., 270.))
    return map(collect(enumerate(sky))) do (i, (par, azimuth))
        row = Atmosphere(date=DateTime(2023, 6, 21, 10) + Hour(i-1), duration=Hour(1),
            T=25., Wind=2., P=101.3, Rh=0.65, Cₐ=400., Ri_PAR_f=par, Ri_NIR_f=0.55 * par,
            sun_azimuth_deg=azimuth, sun_elevation_deg=iszero(par) ? -10. : 45.,
            direct_fraction=iszero(par) ? 0. : 0.65)
        merge(NamedTuple(row), (; duration_seconds=3600.))
    end
end

function match_records(check, reference, actual, key)
    index = Dict(key(r) => r for r in actual)
    length(index) == length(actual) == length(reference) || error("changed record count")
    for a in reference
        id = key(a)
        b = pop!(index, id)
        check(a, b) || error("mismatch for $id: $a vs $b")
    end
end

function check_frame(reference, actual)
    carbon_error = Dict{Int,Float64}()
    match_records(reference.leaves, actual.leaves, r -> (r.plant, r.organ_id)) do a, b
        carbon_error[a.plant] = get(carbon_error, a.plant, 0.) + b.carbon_step_gC - a.carbon_step_gC
        a.iterations == b.iterations && all(k -> isapprox(a[k], b[k]; atol=1e-8, rtol=1e-7),
            (:aPPFD, :area_m2, :sky_fraction, :Ra_SW_f, :d, :Tₗ, :A, :Rn, :H, :λE, :carbon_step_gC))
    end
    match_records(reference.measurements, actual.measurements, r -> (r.plant, r.bud_id)) do a, b
        a.tip_cm == b.tip_cm && isapprox(a.par_total, b.par_total; atol=1e-8) &&
            isapprox(a.light_vector, b.light_vector; atol=1e-8)
    end
    err = maximum(abs, values(carbon_error))
    err < 1e-6 || error("per-tree carbon difference $err g C")
    return err
end

stats(t) = (; seconds=t.time, bytes=t.bytes, gc_s=t.gctime, compile_s=t.compile_time)

# Measure preparation plus hour one separately from the remaining hours.
function trial(rebuild, prepare, rows, mode)
    local run
    first_hour = @timed begin
        run = mode === :rebuild ? nothing :
            prepare(rows; cache_radiation=mode === :cached)
        isnothing(run) ? rebuild(first(rows)) : Fixed.step!(run)
    end
    subsequent = @timed map(2:length(rows)) do i
        isnothing(run) ? rebuild(rows[i]) : Fixed.step!(run)
    end
    frames = [first_hour.value, subsequent.value...]
    return (; frames, first=stats(first_hour), subsequent=stats(subsequent))
end

"""Collect phase timings and engine counters in a separate instrumented pass."""
function profile(prepare, rows; cache_radiation=false)
    phases = NamedTuple[]
    function measure(f, phase)
        t = @timed f()
        push!(phases, (; phase, stats(t)...))
        return t.value
    end
    run = prepare(rows; cache_radiation, measure, performance=true)
    for _ in rows
        Fixed.step!(run; measure)
    end
    cache = AL.cache_summary(run.light)
    return (; phases, cache_radiation, cache.cached_sector_count, cache.resident_bytes,
        performance=PSE.Advanced.runtime_performance(run.simulation))
end

"""
    compare(plants; rows=weather(), repeats=5, pixel_size_m=0.002, domain=...)

Return individual paired samples. Each arm starts from a fresh optical scene
and composition. The source plants are read-only. Exclude validation and the
separate diagnostic runs from timed samples.
"""
function compare(plants; rows=weather(), repeats=5, pixel_size_m=0.002,
                 domain=(-3., -3., 3., 3.))
    rebuild(row) = Coffee.sample(plants, row; pixel_size_m, domain)
    prepare(series; kwargs...) = Adapter.prepare(plants, series; pixel_size_m, domain, kwargs...)
    return compare(rebuild, prepare, check_frame, rows; repeats)
end

"""Compare fresh and persistent trajectories with a user-supplied frame check."""
function compare(rebuild, prepare, check, rows; repeats)
    repeats > 0 && length(rows) > 1 || throw(ArgumentError("need repeats and multiple rows"))
    modes = [:rebuild, :persistent, :cached]
    samples = NamedTuple[]
    for pair in 0:repeats
        order = circshift(modes, pair)
        trials = Dict(mode => trial(rebuild, prepare, rows, mode) for mode in order)
        reference = trials[:rebuild].frames
        for mode in order
            t = trials[mode]
            max_error = maximum(map(check, reference, t.frames))
            push!(samples, (; pair, mode, t.first, t.subsequent, max_error))
        end
    end
    diagnostics = [profile(prepare, rows; cache_radiation) for cache_radiation in (false, true)]
    return (; warmup=samples[1:3], samples=samples[4:end], diagnostics)
end

function benchmark(; side=2, repeats=5)
    setup = @timed stand(side)
    radius = 2.0 + (side - 1) * 0.25
    domain = (-radius, -radius, radius, radius)
    result = compare(setup.value; repeats, domain)
    return (; establishment=stats(setup), result...)
end

end # module
