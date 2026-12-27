# Included by CoffeeCarbon. Positive x is east and positive y is north.
function planting_grid(side, spacing_m)
    side isa Integer && !(side isa Bool) && side > 0 ||
        throw(ArgumentError("side must be a positive number of trees"))
    spacing_m isa Real && !(spacing_m isa Bool) && isfinite(spacing_m) && spacing_m > 0 ||
        throw(ArgumentError("spacing_m must be a positive distance in metres"))
    offset(i) = (i - (side + 1) / 2) * Float64(spacing_m)
    # Number each row from west to east, starting in the south.
    return [(; stage=2, x_m=offset(x), y_m=offset(y)) for y in 1:side for x in 1:side]
end

function stand(plots; hours, pixel_size_m, leaf_executor, interception_backend=:raster_cpu,
               incremental=true, partial_mesh=isdefined(PG, :refresh_scene),
               threaded_growth::Bool=true, measure=FixedCanopy.untimed)
    # Leave room for crowns beyond the outer stems. The stand has open edges.
    radius = maximum(p -> max(abs(p.x_m), abs(p.y_m)), plots) + 2.0
    simulate(plots; par=fill(400., hours), temperature_C=fill(25., hours),
        reserves_gC=fill(0.50, length(plots)), clock=ACCELERATED_CLOCK,
        sensitivity=0.3, elongation=true, parameters=Rubi.coffee_parameters(),
        leaf_construction=nothing, wood_construction=nothing, leaf_executor,
        pixel_size_m, interception_backend, incremental, partial_mesh, threaded_growth, measure,
        domain=(-radius, -radius, radius, radius))
end

function tree_fluxes(frame)
    photons = zeros(length(frame.budgets))
    for leaf in frame.leaves
        photons[leaf.plant] += leaf.aPPFD * leaf.area_m2
    end
    return [(; b.plant, absorbed_umol_s=photons[b.plant], b.net_gC) for b in frame.budgets]
end

"""
    run_plantation(; side=5, spacing_m=0.5, hours=1, pixel_size_m=0.002,
                     leaf_executor=nothing, interception_backend=:raster_cpu, incremental=true)

Grow a square stand of stage-2 Rubi clones under the same westward sky
as `run_example`. Each tree pays for growth independently. The single tree
control keeps its own shadows. Compare the first hour before trees diverge.
`shade` is the fractional reduction in absorbed photons relative to that
control. `net_change_gC` is the signed difference in hourly net carbon.
Rounding and raster sampling can produce small negative shade values.
Use `interception_backend` for ArchimedLight projection and `leaf_executor`
for PlantBiophysics exchange. Both run on the CPU by default.
Set `incremental=false` to rebuild the coupled scene every hour.
Establishment and growth run on Julia CPU threads across trees, even when projection and
leaf exchange use a GPU. Set `threaded_growth=false` for the sequential reference.
The isolated control and single-thread sessions always run sequentially.
"""
function run_plantation(; side=5, spacing_m=0.5, hours=1, pixel_size_m=0.002,
                        leaf_executor=nothing, interception_backend=:raster_cpu, incremental=true,
                        threaded_growth::Bool=true)
    hours isa Integer && !(hours isa Bool) && hours > 0 ||
        throw(ArgumentError("hours must be a positive integer"))
    pixel_size_m isa Real && !(pixel_size_m isa Bool) && isfinite(pixel_size_m) &&
        pixel_size_m > 0 || throw(ArgumentError("pixel_size_m must be positive"))
    plots = planting_grid(side, spacing_m)
    control = stand(planting_grid(1, spacing_m); hours=1, pixel_size_m, leaf_executor, interception_backend)
    isolated = only(tree_fluxes(first(control.frames)))
    isolated.absorbed_umol_s > 0 || error("isolated tree absorbed no light")
    run = stand(plots; hours, pixel_size_m, leaf_executor, interception_backend, incremental,
                threaded_growth)
    competition = map(tree_fluxes(first(run.frames))) do row
        plot = plots[row.plant]
        (; row..., plot.x_m, plot.y_m,
            shade=1 - row.absorbed_umol_s / isolated.absorbed_umol_s,
            net_change_gC=row.net_gC - isolated.net_gC)
    end
    return (; run..., isolated, competition)
end
