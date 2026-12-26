"""Compare scalar and device leaf exchange on two growing Rubi coffee trees."""
module CoffeeCarbonGPU

using Test
import PlantSimEngine as PSE
include(joinpath(@__DIR__, "..", "coffee_carbon.jl"))

organ(row) = (row.plant, row.organ_id)

function run_tests(device)
    forcing = (; par=(400., 400., 0., 0., 400., 400.), reserves_gC=(0.50, 0.50))
    cpu = CoffeeCarbon.run_example(; forcing...)
    # Require an actual device batch at every step, including both dark hours.
    gpu = CoffeeCarbon.run_example(; forcing..., leaf_executor=PSE.GPU(device; strict=true))
    @testset "Rubi leaf exchange on $(typeof(device))" begin
        @test length(cpu.frames) == length(gpu.frames) == length(forcing.par)
        @test length(last(cpu.frames).leaves) > length(first(cpu.frames).leaves)
        for (reference, actual) in zip(cpu.frames, gpu.frames)
            @test actual.ages == reference.ages
            @test organ.(actual.growth) == organ.(reference.growth)
            leaves = Dict(organ(row) => row for row in actual.leaves)
            @test length(leaves) == length(actual.leaves) == length(reference.leaves)
            for leaf in reference.leaves
                other = leaves[organ(leaf)]
                # Light stays on the CPU. The device computes exchange in Float32.
                @test other.aPPFD ≈ leaf.aPPFD
                @test other.A ≈ leaf.A atol=1e-4 rtol=1e-5
                @test other.Tₗ ≈ leaf.Tₗ atol=1e-4
                @test other.carbon_step_gC ≈ leaf.carbon_step_gC atol=1e-8 rtol=1e-5
            end
            @test length(actual.budgets) == length(reference.budgets) == 2
            for (a, b) in zip(actual.budgets, reference.budgets)
                @test a.net_gC ≈ b.net_gC atol=1e-6
                @test a.reserve_gC ≈ b.reserve_gC atol=1e-6
            end
        end
    end
end

end
