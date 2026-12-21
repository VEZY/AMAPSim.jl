module PhototropismExperiment

import AMAPSim
import ArchimedLight as AL
import GeometryBasics as GB
import PlantGeom as PG
using LinearAlgebra: norm
using Test

include(joinpath(pkgdir(AMAPSim), "examples", "environment", "responses.jl"))

# All lengths in metres. A horizontal virtual sensor at the apex receives
# two equal PAR beams. A higher opaque plate can mask either sector.
function plate(half_width)
    h = half_width
    return GB.Mesh(
        GB.Point{3,Float64}[(-h, -h, 0), (h, -h, 0), (h, h, 0), (-h, h, 0)],
        GB.TriangleFace{Int}[(1, 2, 3), (1, 3, 4)],
    )
end

function apex_response(screen_x)
    scene = PG.make_scene(domain=(-1.0, -1.0, 1.0, 1.0)) do builder
        PG.add_object!(builder, plate(0.1); group="apex", type="probe", id=1,
            at=(0.0, 0.0, 0.5))
        if !isnothing(screen_x)
            PG.add_object!(builder, plate(0.25); group="screen", type="plate", id=2,
                at=(screen_x, 0.0, 1.0))
        end
    end
    models = AL.models_for(
        "apex" => ("probe" => AL.virtual_sensor(),),
        "screen" => ("plate" => AL.translucent(par=0.0, nir=0.0, transparency=0.0),),
    )
    options = AL.LightOptions(; toricity=false, scattering=false,
        pixel_size=0.005, cache_pixel_table=false, cache_radiation=false)
    areas = PG.node_areas(scene)
    probe = only(id for (id, area) in areas if area ≈ 0.04)
    c = sqrt(0.5)
    directions = [(-c, 0.0, c), (c, 0.0, c)]
    # Separate first-order solves keep the incident flux by sky direction.
    irradiances = map(directions) do direction
        grid = AL.TurtleGrid([AL.TurtleSector(1, direction, 1.0, :sky)])
        fluxes = AL.DirectionalFluxes([1], [100.0], [0.0])
        light = AL.compute_first_order(scene, models, grid, fluxes, options)
        light.incident_power.par[probe] / areas[probe]
    end
    tangent = EnvironmentResponses.turn([0.0, 0.0, 1.0], directions, irradiances;
        sensitivity=0.3, max_turn=0.2)
    return (; irradiances, tangent)
end

@testset "Directional PAR at a virtual apex and next growth increment" begin
    # At 45° elevation each beam passes ±0.5 m from the vertical above
    # the probe at screen height. A 0.25 m shift shades half the probe.
    open_sky = apex_response(nothing)
    left = apex_response(-0.5)
    right = apex_response(0.5)
    half = apex_response(-0.75)

    # Incident PAR in W m⁻². The tolerance allows for rasterization.
    @test open_sky.irradiances ≈ [100.0, 100.0] atol=0.5
    @test left.irradiances ≈ [0.0, 100.0] atol=0.5
    @test right.irradiances ≈ [100.0, 0.0] atol=0.5
    @test half.irradiances ≈ [50.0, 100.0] atol=0.5

    @test open_sky.tangent ≈ [0.0, 0.0, 1.0] atol=1e-6
    @test left.tangent ≈ [sin(0.2), 0.0, cos(0.2)] atol=1e-6
    @test right.tangent ≈ [-sin(0.2), 0.0, cos(0.2)] atol=1e-6
    @test 0 < half.tangent[1] < left.tangent[1]
    @test acos(half.tangent[3]) ≈ 0.3 * sqrt(0.5) / 3 atol=0.002
    @test all(r -> norm(r.tangent) ≈ 1, (open_sky, left, right, half))
end

end
