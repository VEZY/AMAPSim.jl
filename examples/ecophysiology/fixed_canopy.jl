"""Step one coupled optical scene through a finite weather series."""
module FixedCanopy

import PlantGeom as PG
import PlantSimEngine as PSE

struct Trajectory{L,S,F,M,R,C}
    light::L
    scene::S
    faces::F
    version::Int
    model::M
    simulation::R
    readout::C
    steps::Int
end

untimed(f, phase) = f()

"""
    prepare(compose, light, weather; measure=untimed, performance=false, executor=nothing)

Bind a fresh light simulation to a nonempty vector of equally spaced weather
rows. `compose(light, weather)` returns a new PSE CompositeModel on
`light.scene.mtg` and a function `readout(model)` that snapshots one step.
The model owns its evolving state for the whole trajectory. Keep the scene,
optical properties, source geometry and weather fixed until the last step.

An optional `measure(f, phase)` must call `f()` once and return its value.
Enable `performance` for PlantSimEngine's separate runtime counters.
"""
function prepare(compose, light, weather::AbstractVector; measure=untimed, performance=false, executor=nothing)
    isempty(weather) && throw(ArgumentError("provide at least one weather row"))
    scene = light.scene
    model, readout = measure(:composition) do
        compose(light, weather)
    end
    simulation = measure(:bindings) do
        PSE.run!(model; steps=0, outputs=:none, performance, executor)
    end
    return Trajectory(light, scene, scene.face2node, PG.scene_version(scene),
        model, simulation, readout, length(weather))
end

"""
Advance one row and snapshot the outputs before their statuses are reused.
A readout error occurs after PSE has consumed the row. Prepare a fresh
trajectory to retry from its initial conditions.
"""
function step!(run::Trajectory; measure=untimed)
    check_next(run)
    measure(:solve) do
        PSE.step!(run.simulation)
    end
    return measure(:readout) do
        run.readout(run.model)
    end
end

function check_next(run::Trajectory)
    PSE.current_step(run.simulation) < run.steps || throw(ArgumentError("weather exhausted"))
    scene = run.light.scene
    scene === run.scene && scene.face2node === run.faces && PG.scene_version(scene) == run.version ||
        throw(ArgumentError("scene changed; prepare a new trajectory"))
    return nothing
end

end # module
