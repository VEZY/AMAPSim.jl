"""A Rubi adapter for the species-independent fixed-scene loop."""
module CoffeeFixedCanopy

using Dates: Millisecond, value
import ..CoffeeCarbon as Coffee
import ..FixedCanopy
using ..FixedCanopy: step!

"""
    prepare(plants, weather; pixel_size_m=0.002, cache_radiation=false, ...)

Freeze the current plants and bud probes into one shared optical scene.
Call `step!` once per row. Rebuild after growth, placement or width changes.
No reserves or growth clocks are updated by this experiment.
"""
function prepare(plants, weather; pixel_size_m=0.002, domain=(-2., -2., 2., 2.),
                 cache_radiation=false, measure=FixedCanopy.untimed, performance=false)
    # ArchimedLight reads duration while LeafNetCarbon uses seconds.
    for row in weather
        seconds = row.duration isa Real ? row.duration : value(Millisecond(row.duration)) / 1000
        isfinite(seconds) && seconds > 0 && seconds == row.duration_seconds ||
            throw(ArgumentError("duration and duration_seconds must agree and be positive"))
    end
    tips = measure(:apices) do
        [tip for (i, tree) in enumerate(plants) for tip in Coffee.C.apices(tree, i)]
    end
    scene = measure(:scene) do
        Coffee.C.light_scene(plants, tips; domain)
    end
    light = measure(:light) do
        options = Coffee.optical_options(pixel_size_m; cache_radiation)
        Coffee.Light.light_simulation(scene, options)
    end
    return FixedCanopy.prepare(light, weather; measure, performance) do sim, rows
        model, widths = Coffee.exchange_model(sim, plants, rows)
        readout(runtime) = Coffee.collect_exchange(runtime, scene, tips, widths)
        return model, readout
    end
end

end # module
