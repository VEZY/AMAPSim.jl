module FixedCanopyTests

using Test
import ArchimedLight as AL
import GeometryBasics as GB
import MultiScaleTreeGraph as MTG
import PlantGeom as PG
import PlantSimEngine as PSE

include(joinpath(@__DIR__, "..", "coffee_carbon.jl"))
include(joinpath(@__DIR__, "..", "fixed_canopy.jl"))
include(joinpath(@__DIR__, "..", "coffee_fixed_canopy.jl"))
include(joinpath(@__DIR__, "..", "..", "..", "benchmark", "fixed_canopy.jl"))
const Fixed = FixedCanopy
const Profile = FixedCanopyProfile

# No tree, plant scale, physiology, or Rubi metadata in this composition.
function sensor(; cache_radiation=false)
    mesh = GB.Mesh(GB.Point{3,Float64}[(-.1,-.1,0), (.1,-.1,0), (.1,.1,0), (-.1,.1,0)],
        GB.TriangleFace{Int}[(1,2,3), (1,3,4)])
    scene = PG.make_scene(domain=(-1., -1., 1., 1.)) do builder
        PG.add_object!(builder, mesh; group="station", type="Sensor", id=1)
    end
    models = AL.models_for("station" => ("Sensor" => AL.virtual_sensor(),))
    options = AL.LightOptions(; turtle_sectors=6, all_in_turtle=false, pixel_size=0.005,
        toricity=false, scattering=false, cache_radiation, cache_pixel_table=false)
    return AL.LightSimulation(scene, models; options)
end

function instrument(light, weather)
    vars = (:Ri_PAR_0_f,)
    model = AL.ArchimedLightModel(light; output_schema=vars)
    writer = PSE.ModelSpec(model; name=:archimed_light, on=PSE.One(scale=:Scene),
        outputs_to=(PSE.OutputTo(PSE.Many(scale=:Sensor, within=PSE.SceneScope()); vars),))
    mtg = light.scene.mtg
    runtime = PSE.CompositeModel(mtg; applications=(writer,), environment=weather)
    probe = only(MTG.children(only(MTG.children(mtg))))
    return runtime, m -> PSE.model_status(m, probe).Ri_PAR_0_f
end

@testset "Fixed optical scene without plant-specific assumptions" begin
    rows = Profile.weather()
    @test_throws ArgumentError Fixed.prepare(instrument, sensor(), empty(rows))
    run = Fixed.prepare(instrument, sensor(), rows)
    @test Fixed.step!(run) > Fixed.step!(run) > 0
    PG.bump_scene_version!(run.scene.mtg)
    @test_throws "scene changed" Fixed.step!(run)
    @test PSE.current_step(run.simulation) == 2

    remeshed = Fixed.prepare(instrument, sensor(), rows)
    remeshed.scene.face2node = copy(remeshed.scene.face2node)
    @test_throws "scene changed" Fixed.step!(remeshed)
    @test PSE.current_step(remeshed.simulation) == 0

    prepare(series; cache_radiation=false, kwargs...) =
        Fixed.prepare(instrument, sensor(; cache_radiation), series; kwargs...)
    rebuild(row) = Fixed.step!(prepare([row]))
    result = Profile.compare(rebuild, prepare, (a, b) -> abs(a-b), rows[1:2]; repeats=1)
    @test length(result.warmup) == length(result.samples) == 3
    @test all(r -> r.max_error < 1e-8, result.samples)
    @test all(d -> d.performance.counts[:steps_executed] == 2, result.diagnostics)
end

@testset "One shared scene, moving sun and signed carbon" begin
    plants = [CoffeeCarbon.C.coffee(1, x) for x in (0., 0.20)]
    initial = [PSE.current_step(p.simulation) for p in plants]
    rows = Profile.weather()
    bad = merge(first(rows), (; duration_seconds=1800.))
    @test_throws "duration" CoffeeFixedCanopy.prepare(plants, [bad])
    reference = [CoffeeCarbon.sample(plants, row; pixel_size_m=0.002) for row in rows]
    for cache_radiation in (false, true)
        phases = Symbol[]
        measure(f, phase) = (push!(phases, phase); f())
        run = CoffeeFixedCanopy.prepare(plants, rows; cache_radiation, measure)
        frames = [Fixed.step!(run; measure) for _ in rows]
        @test phases == [:apices, :scene, :light, :composition, :bindings,
                         repeat([:solve, :readout], length(rows))...]
        @test_throws "weather exhausted" Fixed.step!(run)
        @test PSE.current_step(run.simulation) == length(rows)
        @test all(Profile.check_frame.(reference, frames) .< 1e-6)
        start, dim, east, night, again = frames
        @test any(a.aPPFD != b.aPPFD for (a, b) in zip(dim.leaves, east.leaves))
        @test all(x -> x.aPPFD == 0 && x.A < 0 && x.carbon_step_gC < 0, night.leaves)
        @test all(x -> x.par_total == 0 && iszero(x.light_vector), night.measurements)
        @test Profile.check_frame(start, again) < 1e-6
        @test start.leaves !== again.leaves
        @test start.measurements !== again.measurements

        reordered = merge(start, (; measurements=reverse(start.measurements)))
        @test Profile.check_frame(start, reordered) == 0
        changed = copy(start.leaves)
        changed[1] = merge(first(changed), (; organ_id=-1))
        @test_throws KeyError Profile.check_frame(start, merge(start, (; leaves=changed)))
    end
    @test [PSE.current_step(p.simulation) for p in plants] == initial
end

end # module
