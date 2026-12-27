"""Time a fresh Rubi stand and replay the actual leaf microclimates separately."""
module RubiPlantationBenchmark

import ..CoffeeCarbon as Coffee
import PlantSimEngine as PSE
using Statistics: median

function replay(frame, executor; performance=false)
    objects = map(eachindex(frame.leaves)) do i
        r = frame.leaves[i]
        PSE.Object(i; scale=:Leaf, parent=:stand,
            status=PSE.Status(; r.aPPFD, r.Ra_SW_f, r.sky_fraction, r.d))
    end
    models = Coffee.leaf_models()
    template = PSE.CompositeModelTemplate((
        PSE.ModelSpec(models.energy_balance; on=PSE.Many(scale=:Leaf)),
        PSE.ModelSpec(models.photosynthesis; on=PSE.Many(scale=:Leaf)),
        PSE.ModelSpec(models.stomatal_conductance; on=PSE.Many(scale=:Leaf)),
    ))
    model = PSE.CompositeModel(template; root=PSE.Object(:stand; scale=:Scene),
        objects, environment=frame.forcing)
    return PSE.run!(model; outputs=:none, executor, performance)
end

function paired(cpu, gpu; repeats)
    repeats > 0 || throw(ArgumentError("repeats must be positive"))
    cpu_ms, gpu_ms = Float64[], Float64[]
    cpu()
    gpu()
    for i in 1:repeats
        isodd(i) && push!(cpu_ms, cpu())
        push!(gpu_ms, gpu())
        iseven(i) && push!(cpu_ms, cpu())
    end
    return (; cpu_ms, gpu_ms, cpu_median_ms=median(cpu_ms), gpu_median_ms=median(gpu_ms))
end

function check_replay(frame, simulation)
    for i in eachindex(frame.leaves)
        leaf = frame.leaves[i]
        state = PSE.final_state(simulation, i)
        @assert state.iter < Coffee.MAX_ITERATIONS
        @assert isapprox(state.A, leaf.A; atol=1e-4, rtol=1e-5)
        @assert isapprox(state.Tₗ, leaf.Tₗ; atol=1e-4)
    end
end

"""Replay a fixed canopy. Include transfers and write-back in each measured step."""
function exchanges(frame, device; repeats=9, steps=4)
    steps > 0 || throw(ArgumentError("steps must be positive"))
    executor = PSE.GPU(device; strict=true)
    probe = replay(frame, executor; performance=true)
    counts = PSE.Advanced.runtime_performance(probe).counts
    batches = get(counts, :scheduled_gpu_batches, 0)
    @assert batches > 0
    cpu, gpu = replay(frame, nothing), replay(frame, executor)
    check_replay(frame, cpu)
    check_replay(frame, gpu)
    step_ms(sim) = 1000 * (@elapsed PSE.continue!(sim; steps)) / steps
    times = paired(() -> step_ms(cpu), () -> step_ms(gpu); repeats)
    check_replay(frame, cpu)
    check_replay(frame, gpu)
    return (; leaves=length(frame.leaves), batches, steps, times...)
end

function check_step(reference, frame)
    @assert frame.ages == reference.ages
    key(r) = (r.plant, r.organ_id)
    @assert key.(frame.growth) == key.(reference.growth)
    by_id = Dict(key(l) => l for l in frame.leaves)
    @assert length(by_id) == length(frame.leaves) == length(reference.leaves)
    for a in reference.leaves
        b = by_id[key(a)]
        @assert isapprox(a.aPPFD, b.aPPFD)
        @assert isapprox(a.A, b.A; atol=1e-4, rtol=1e-5)
        @assert isapprox(a.Tₗ, b.Tₗ; atol=1e-4)
    end
    @assert length(frame.budgets) == length(reference.budgets)
    for (a, b) in zip(reference.budgets, frame.budgets)
        @assert (a.plant, a.new_leaves, a.new_internodes) == (b.plant, b.new_leaves, b.new_internodes)
        @assert abs(a.net_gC - b.net_gC) < 1e-6
        @assert abs(a.reserve_gC - b.reserve_gC) < 1e-6
    end
end

"""Time one hour including tree construction, light, exchange and growth. Exclude the isolated control."""
function full_step(device; side=5, spacing_m=0.5, pixel_size_m=0.002, repeats=3)
    plots = Coffee.planting_grid(side, spacing_m)
    executor = PSE.GPU(device; strict=true)
    simulate(ex) = Coffee.stand(plots; hours=1, pixel_size_m, leaf_executor=ex)
    reference = Ref{NamedTuple}()
    function measure(ex)
        elapsed = @elapsed run = simulate(ex)
        frame = only(run.frames)
        if !isassigned(reference)
            reference[] = frame  # first CPU warm-up
        else
            check_step(reference[], frame)
        end
        @info "Plantation step" executor=typeof(ex) seconds=elapsed
        return 1000 * elapsed
    end
    times = paired(() -> measure(nothing), () -> measure(executor); repeats)
    return (; plants=length(plots), leaves=length(reference[].leaves), spacing_m, pixel_size_m, times...)
end

end
