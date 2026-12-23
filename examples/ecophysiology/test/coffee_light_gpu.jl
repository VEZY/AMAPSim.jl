"""Optional device test for the Rubi example. See the coffee tutorial for setup."""
module CoffeeLightGPU

using LinearAlgebra: norm
using Test
import ArchimedLight as AL

include(joinpath(@__DIR__, "..", "coffee_light_model.jl"))
const M = CoffeeLightModel
const C = M.CoffeePhototropism

# Local organ IDs may coincide across plants. Solver row order is immaterial.
organ(row) = (row.plant, row.organ_id)
bud(row) = (row.plant, row.bud_id)

function pairs_by(key, expected, actual)
    index = Dict(key(row) => row for row in actual)
    @test length(index) == length(actual) == length(expected)
    @test Set(key.(expected)) == keys(index)
    return ((row, index[key(row)]) for row in expected)
end

function run_tests(device)
    gpu = AL.RasterGPUBackend(; backend=device, max_hits_per_pixel=64, tile_face_capacity=128)
    dark = merge(M.DEFAULT_FORCING, (Ri_PAR_f=0.,))
    forcing(step) = step in (3, 4) ? dark : M.DEFAULT_FORCING

    # First compare each receiver on exactly the same geometry, including
    # the dark intervals. Only the CPU readings drive this reference run.
    function compare_scene(plants, tips, step)
        scene = C.light_scene(plants, tips)
        cpu, accelerated = map((:raster_cpu, gpu)) do backend
            sim = M.light_simulation(scene, M.default_options(); interception_backend=backend)
            runtime = M.solve(sim, forcing(step))
            info = AL.cache_summary(sim)
            if backend === gpu
                @test info.resolved_backend isa AL.RasterGPUBackend
                @test info.device === device
            else
                @test info.resolved_backend isa AL.RasterCPUBackend
                @test isnothing(info.device)
            end
            M.readings(runtime, scene, tips)
        end
        @test !isempty(cpu.leaves) && !isempty(cpu.measurements)
        # Float32 raster accumulation can differ from the CPU in the low bits.
        for (a, b) in pairs_by(organ, cpu.leaves, accelerated.leaves)
            @test a.aPPFD ≈ b.aPPFD atol=1e-4 rtol=1e-4
        end
        for (a, b) in pairs_by(bud, cpu.measurements, accelerated.measurements)
            @test a.par_total ≈ b.par_total atol=1e-4 rtol=1e-5
            @test a.light_vector ≈ b.light_vector atol=1e-5
        end
        return cpu.measurements
    end

    @testset "Rubi light and growth on $(typeof(device))" begin
        reference = C.run_example(; steps=6, light_model=compare_scene)
        # Then let GPU measurements drive an independent stand. Differences in
        # orientation and length can propagate through subsequent shadows.
        actual = M.run_example(; steps=6, forcing, interception_backend=gpu)
        @test length(actual.frames) == length(reference.frames) == 6
        @test sum(length(f.growth) for f in reference.frames) > 0
        for (ref, frame) in zip(reference.frames, actual.frames)
            @test frame.ages == ref.ages
            for (a, b) in pairs_by(organ, ref.growth, frame.growth)
                @test (a.bud_id, a.axis_id, a.birth) == (b.bud_id, b.axis_id, b.birth)
                @test abs(a.length_cm - b.length_cm) <= 1e-5
                @test norm(a.heading - b.heading) <= 1e-5
                @test norm(collect(a.tip_cm) - collect(b.tip_cm)) <= 1e-5
            end
        end
    end
end

end # module
