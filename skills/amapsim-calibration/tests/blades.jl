module TestCalibrationBlades
using AMAPSim, Test
import AMAPSim: MultiScaleTreeGraph as MTG, PlantGeom
include(joinpath(@__DIR__, "..", "scripts", "blades.jl"))
using .CalibrationBlades

@testset "Measure the exposed strip once" begin
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","maize.toml")
    plant = generate_plant(file; seed=2026)
    @test_throws ArgumentError measure_blades(nothing; samples_per_section=9, scale_m=0.)
    if isdefined(PlantGeom,:lamina_metrics)
        expanding = false
        for t in (1.0,1.1,1.2,1.3,1.4,1.5,4.0,8.0)
            advance_to!(plant,t)
            scene = profile_geometry(plant)
            parts = profile_parts(plant; scene)
            areas = Dict(r.node_id => r.area_m2 for r in parts if r.part === :Leaf)
            nodes = Dict(MTG.node_id(n)=>n for n in MTG.traverse(scene, identity))
            data = measure_blades(scene; samples_per_section=9, scale_m=0.01)
            @test length(data) == length(areas)
            for x in data
                @test x.area_m2 ≈ areas[x.node_id] rtol=1e-5
                @test x.length_m ≈ nodes[x.node_id][:Length] * x.expansion / 100 rtol=1e-5
                @test 0 <= x.green_area_m2 <= x.area_m2
                expanding |= 0 < x.expansion < 1
            end
        end
        @test expanding
    else
        @test_throws ArgumentError measure_blades(nothing; samples_per_section=9,scale_m=0.01)
    end
end
end
