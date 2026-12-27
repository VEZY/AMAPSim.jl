"""
Compare optical scene lifetimes on two consecutive Rubi canopies.

From the repository root in the ecophysiology environment with Metal loaded:

    import Metal
    include("examples/ecophysiology/coffee_carbon.jl")
    include("benchmark/rubi_scene.jl")
    RubiScene.growing()
    device = Metal.MetalBackend()
    backend = RubiScene.AL.RasterGPUBackend(; backend=device, tile_size=1,
        max_hits_per_pixel=128, tile_face_capacity=128)
    RubiScene.growing(backend, RubiScene.PSE.GPU(device; strict=true); synchronize=Metal.synchronize)
    stands = RubiScene.snapshots(mktempdir())
    RubiScene.compare(stands, Metal.MetalBackend())
    RubiScene.compare(stands, Metal.MetalBackend(); cache_radiation=true)
    RubiScene.compare(stands, Metal.MetalBackend(); fixed=true)

The snapshot comparison times optical scene preparation or refresh, radiation,
leaf exchange and collection. Tree establishment and growth are profiled separately.
The fixed control changes PAR only, so the directional cache can be reused.
"""
module RubiScene

import ..CoffeeCarbon as Coffee
import ArchimedLight as AL
import PlantSimEngine as PSE
using LinearAlgebra: norm
using Statistics: median
using Profile

const DOMAIN = (-3., -3., 3., 3.)
const PIXEL = 0.002
tips(plants) = Coffee.canopy_tips(plants)
leaf_id(r) = (r.plant, r.organ_id)
bud_id(r) = (r.plant, r.bud_id)

function plant(side)
    plots = Coffee.planting_grid(side, 0.5)
    params = Coffee.Rubi.coffee_parameters()
    allocators = [Coffee.PhotosyntheticReserveAllocation(initial_reserve_gC=0.5) for _ in plots]
    trees = map(eachindex(plots)) do i
        p = plots[i]
        Coffee.establish(p.stage, p.x_m, allocators[i], params, nothing; y_m=p.y_m)
    end
    return (; trees, allocators)
end

function grow!(stand, frame, hour; threaded_growth=false)
    Coffee.map_growth(eachindex(stand.trees), threaded_growth) do i
        Coffee.grow!(stand.trees[i], i, 2.0 + hour/16, frame, 0.3, true,
            nothing, stand.allocators[i])
    end
end

function prepare(plants, weather, backend, executor; cache_radiation=false)
    return Coffee.prepare_canopy(plants, weather; pixel_size_m=PIXEL, domain=DOMAIN,
        interception_backend=backend, leaf_executor=executor, cache_radiation)
end

advance!(state) = Coffee.FixedCanopy.step!(state)
refresh!(state, plants) = Coffee.refresh_canopy!(state, plants)

function compare_frames(a, b)
    function match(rows, other, key)
        index = Dict(key(r) => r for r in other)
        @assert length(rows) == length(index) == length(other)
        @assert Set(key.(rows)) == keys(index)
        return [(r, index[key(r)]) for r in rows]
    end
    leaves = match(a.leaves, b.leaves, leaf_id)
    buds = match(a.measurements, b.measurements, bud_id)
    @assert all(isapprox(x.d, y.d) && isapprox(x.area_m2, y.area_m2) for (x,y) in leaves)
    @assert all(x.tip_cm == y.tip_cm for (x,y) in buds)
    # Match the per-organ tolerances in the device light tests. A single
    # absolute threshold on the brightest leaf rejects Float32 accumulation.
    @assert all(isapprox(x.aPPFD, y.aPPFD; atol=1e-4, rtol=1e-4) for (x,y) in leaves)
    @assert all(isapprox(x.par_total, y.par_total; atol=1e-4, rtol=1e-5) for (x,y) in buds)
    @assert all(isapprox(x.light_vector, y.light_vector; atol=1e-5) for (x,y) in buds)
    err(rows, key) = maximum(norm(getproperty(x,key) - getproperty(y,key)) for (x,y) in rows)
    by_plant = Dict{Int,Float64}()
    for (x,y) in leaves
        by_plant[x.plant] = get(by_plant, x.plant, 0.) + (y.carbon_step_gC - x.carbon_step_gC)
    end
    return (; leaves=length(leaves), buds=length(buds), aPPFD=err(leaves,:aPPFD),
        sw=err(leaves,:Ra_SW_f), sky=err(leaves,:sky_fraction), A=err(leaves,:A),
        temperature=err(leaves,:Tₗ), bud_par=err(buds,:par_total), direction=err(buds,:light_vector),
        carbon_gC=maximum(abs, values(by_plant)))
end

# Exclude error checks, statistics and profile formatting from the measured work.
function timed(f, label)
    stats = @timed f()
    row = (; label, seconds=stats.time, allocated_GB=stats.bytes/1e9, gc_s=stats.gctime,
           compilation_s=stats.compile_time)
    println(row)
    flush(stdout)
    return stats.value, row
end

function checked_backend(state, backend)
    info = AL.cache_summary(state.light)
    if backend isa AL.RasterGPUBackend
        @assert info.resolved_backend isa AL.RasterGPUBackend
        @assert info.device === backend.config.backend
    else
        @assert info.resolved_backend isa AL.RasterCPUBackend
    end
    if state.light.options.cache_radiation
        println((; info.mode, info.cached_sector_count, info.resident_bytes))
    end
    return info
end

# End-to-end timing uses the actual plantation loop. Split at the end of
# the first growth call, including establishment in first_s and both frame
# summaries in second_s. The host readouts already materialize device results.
function two_hours(side, backend, executor, incremental; synchronize=()->nothing,
                   threaded_growth=false,
                   partial_mesh=isdefined(Coffee.PG, :refresh_scene))
    plots = Coffee.planting_grid(side, 0.5)
    phases = Dict{Symbol,Vector{Float64}}()
    split = Ref(UInt64(0))
    changes = Ref{Any}(nothing)
    trajectory = Ref{Any}(nothing)
    function measure(f, phase)
        phase_start = time_ns()
        value = f()
        stop = time_ns()
        push!(get!(phases, phase, Float64[]), (stop - phase_start) / 1e9)
        if phase === :growth && iszero(split[])
            split[] = stop
        elseif phase === :refresh
            trajectory[], changes[] = value
        end
        return value
    end
    GC.gc()
    synchronize()
    start = time_ns()
    stats = @timed begin
        result = Coffee.stand(plots; hours=2, pixel_size_m=PIXEL, leaf_executor=executor,
            interception_backend=backend, incremental, partial_mesh, threaded_growth, measure)
        synchronize()
        result.frames
    end
    finish = time_ns()
    incremental && checked_backend(trajectory[], backend)
    times = (; incremental, partial_mesh=incremental && partial_mesh, threaded_growth,
        first_s=(split[]-start)/1e9, second_s=(finish-split[])/1e9,
        total_s=stats.time, compilation_s=stats.compile_time, gc_s=stats.gctime,
        establishment_s=only(phases[:establishment]),
        allocated_GB=stats.bytes/1e9, exchange_s=last(phases[:exchange]),
        solve_s=incremental ? last(phases[:solve]) : nothing,
        readout_s=incremental ? last(phases[:readout]) : nothing,
        growth_s=last(phases[:growth]), growth_total_s=sum(phases[:growth]),
        refresh_s=incremental ? only(phases[:refresh]) : 0.)
    println((; side, times, changes=changes[]))
    flush(stdout)
    return (; times, frames=stats.value)
end

function growing_pair(side, backend, executor; reverse_order=false, synchronize=()->nothing,
                      mesh_only=false)
    if mesh_only && !isdefined(Coffee.PG, :refresh_scene)
        error("mesh_only requires PlantGeom.refresh_scene")
    end
    run(mode) = mesh_only ?
        two_hours(side, backend, executor, true; synchronize, partial_mesh=mode) :
        two_hours(side, backend, executor, mode; synchronize)
    first, second = run(reverse_order), run(!reverse_order)
    rebuilt, updated = reverse_order ? (second, first) : (first, second)
    errors = check_pair(rebuilt, updated)
    return (; rebuild=rebuilt.times, incremental=updated.times, errors)
end

function check_pair(rebuilt, updated)
    @assert length(rebuilt.frames) == length(updated.frames) == 2
    errors = map(rebuilt.frames, updated.frames) do a, b
        deltas = compare_frames(a,b)
        @assert length(a.budgets) == length(b.budgets)
        carbon = maximum(abs(x.net_gC-y.net_gC) for (x,y) in zip(a.budgets,b.budgets))
        @assert carbon < 1e-6
        @assert deltas.carbon_gC < 1e-6
        @assert length(a.growth) == length(b.growth)
        for (x, y) in zip(a.growth, b.growth)
            @assert (x.plant,x.bud_id,x.axis_id,x.organ_id,x.birth) ==
                    (y.plant,y.bud_id,y.axis_id,y.organ_id,y.birth)
            @assert isapprox(x.length_cm, y.length_cm; atol=1e-6, rtol=1e-5)
            @assert all(isapprox.(x.tip_cm, y.tip_cm; atol=1e-5, rtol=1e-5))
        end
        merge(deltas, (; carbon))
    end
    println((; errors))
    flush(stdout)
    return errors
end

function growth_pair(side, backend, executor; synchronize, reverse_order)
    run(threaded_growth) = two_hours(side, backend, executor, true;
        synchronize, threaded_growth)
    a, b = run(reverse_order), run(!reverse_order)
    serial, threaded = reverse_order ? (b, a) : (a, b)
    errors = check_pair(serial, threaded)
    return (; serial=serial.times, threaded=threaded.times, errors)
end

"""Compare only growth scheduling. Both runs keep the optical MTG and backend."""
function growth_scaling(backend=:raster_cpu, executor=nothing;
                        side=5, repeats=3, synchronize=()->nothing)
    Threads.nthreads(:default) > 1 || error("Start Julia with multiple worker threads")
    side >= 2 && repeats > 0 || throw(ArgumentError("provide side ≥ 2 and repeats > 0"))
    # A single tree would skip the threaded path and leave it uncompiled.
    growth_pair(2, backend, executor; synchronize, reverse_order=false)
    return [growth_pair(side, backend, executor; synchronize, reverse_order=iseven(i))
            for i in 1:repeats]
end

"""Measure both hours including both growth calls. Warm up both paths on one tree."""
function growing(backend=:raster_cpu, executor=nothing; side=5, repeats=3, synchronize=()->nothing,
                 mesh_only=false)
    repeats > 0 || throw(ArgumentError("provide a positive repeat count"))
    growing_pair(1, backend, executor; synchronize, mesh_only)
    return [growing_pair(side, backend, executor; reverse_order=iseven(i), synchronize, mesh_only)
            for i in 1:repeats]
end

function fresh(plants, weather, backend, executor, label; cache_radiation=false)
    state, prep = timed(label * "_prepare") do
        prepare(plants, weather, backend, executor; cache_radiation)
    end
    frame, solve = timed(() -> advance!(state), label * "_step")
    checked_backend(state, backend)
    return (; frame, state, seconds=prep.seconds+solve.seconds)
end

function reused(before, after, weather, backend, executor, label; fixed=false, cache_radiation=fixed)
    first = fresh(before, weather, backend, executor, label * "_first"; cache_radiation)
    state = first.state
    prep_s = 0.0
    if !fixed
        original_mtg = state.light.scene.mtg
        (state, delta), prep = timed(() -> refresh!(state, after), label * "_refresh")
        @assert state.light.scene.mtg === original_mtg && state.simulation === first.state.simulation
        println(delta)
        flush(stdout)
        prep_s = prep.seconds
    end
    frame, solve = timed(() -> advance!(state), label * "_second")
    checked_backend(state, backend)
    return (; frame, initial=first.frame, first_s=first.seconds, seconds=prep_s+solve.seconds)
end

function profile_stage(f, folder, name)
    Profile.clear()
    value, _ = timed(() -> (Profile.@profile f()), name)
    data, stacks = Profile.retrieve()
    # Rendering specialized Julia signatures can take much longer than the simulation.
    # Preserve function, source line and inlining information in both reports.
    for frames in values(stacks)
        map!(frames, frames) do f
            Base.StackTraces.StackFrame(f.func, f.file, f.line, nothing, f.from_c, f.inlined, f.pointer)
        end
    end
    for format in (:flat, :tree)
        open(joinpath(folder, "$name-$format.txt"), "w") do io
            Profile.print(IOContext(io, :displaysize=>(500,200)), data, stacks;
                format, sortedby=:count, mincount=10, maxdepth=90)
        end
    end
    return value
end

"""Profile a warm CPU hour, and return the two matched geometries for the comparison."""
function snapshots(folder; side=5)
    mkpath(folder)
    radiation(s) = Coffee.sample(s.trees, Coffee.weather(1,400.,25.);
        pixel_size_m=PIXEL, domain=DOMAIN)
    warm = plant(1)
    grow!(warm, radiation(warm), 1)
    stand = profile_stage(() -> plant(side), folder, "plant")
    frame = profile_stage(() -> radiation(stand), folder, "light")
    events = profile_stage(() -> grow!(stand, frame, 1), folder, "growth")
    # Recreate the initial canopy from the same deterministic seed. No copies
    # of mutable execution plans are shared between the two hours.
    return (; before=plant(side).trees, after=stand.trees, frame, events)
end

function pair(stands, backend, executor, label; fixed=false, cache_radiation=fixed, reverse_order=false)
    # The same two input geometries drive every path, regardless of earlier
    # Float32 differences. The fixed control changes flux but keeps the sun angle.
    weather = [Coffee.weather(1,400.,25.), Coffee.weather(2,fixed ? 280. : 400.,25.)]
    after = fixed ? stands.before : stands.after
    start_over() = fresh(after, weather[2:2], backend, executor,
        label * "_rebuild"; cache_radiation)
    keep() = reused(stands.before, after, weather, backend, executor, label; fixed, cache_radiation)
    if reverse_order
        updated = keep()
        GC.gc()
        rebuilt = start_over()
    else
        rebuilt = start_over()
        # Don't retain the rebuilt scene's device workspace through the next solve.
        rebuilt = (; rebuilt.frame, rebuilt.seconds)
        GC.gc()
        updated = keep()
    end
    if fixed
        absorbed(frame) = sum(l.aPPFD * l.area_m2 for l in frame.leaves)
        @assert isapprox(absorbed(updated.frame), 0.7 * absorbed(updated.initial); rtol=1e-5)
    end
    errors = compare_frames(rebuilt.frame, updated.frame)
    first_errors = compare_frames(stands.frame, updated.initial)
    times = (; label, first_s=updated.first_s, rebuild_s=rebuilt.seconds, keep_s=updated.seconds)
    println((; times, errors, first_errors))
    flush(stdout)
    return (; times, frame=updated.frame, errors, first_errors)
end

function trial(stands, backend, executor, label; fixed=false, cache_radiation=fixed, reverse_order=false)
    GC.gc()
    result = pair(stands, backend, executor, label; fixed, cache_radiation, reverse_order)
    @assert result.errors.carbon_gC < 1e-6
    @assert result.first_errors.carbon_gC < 1e-6
    return result
end

function compare(stands, device; repeats=3, fixed=false, cache_radiation=fixed, capacity=128)
    @assert repeats > 0
    backend = AL.RasterGPUBackend(; backend=device, tile_size=1,
        max_hits_per_pixel=capacity, tile_face_capacity=capacity)
    executor = PSE.GPU(device; strict=true)
    # Compile both paths on one tree, including object insertion when growing.
    warm = plant(1)
    frame = Coffee.sample(warm.trees, Coffee.weather(1,400.,25.);
        pixel_size_m=PIXEL, domain=DOMAIN)
    grow!(warm, frame, 1)
    small = (; before=plant(1).trees, after=warm.trees, frame)
    trial(small, :raster_cpu, nothing, "warm_cpu"; fixed, cache_radiation)
    trial(small, backend, executor, "warm_gpu"; fixed, cache_radiation)
    results = map(1:repeats) do i
        cpu() = trial(stands, :raster_cpu, nothing, "cpu_$i"; fixed, cache_radiation, reverse_order=iseven(i))
        gpu() = trial(stands, backend, executor, "gpu_$i"; fixed, cache_radiation, reverse_order=isodd(i))
        if isodd(i)
            a, b = cpu(), gpu()
        else
            b, a = gpu(), cpu()
        end
        errors = compare_frames(a.frame, b.frame)
        @assert errors.carbon_gC < 1e-6
        println((; i, errors))
        flush(stdout)
        (; cpu=a.times, gpu=b.times, errors)
    end
    times = map((:cpu,:gpu)) do mode
        paths = getproperty.(results, mode)
        (; mode, first=median(r.first_s for r in paths),
            rebuild=median(r.rebuild_s for r in paths), keep=median(r.keep_s for r in paths))
    end
    return (; times, results)
end

end
