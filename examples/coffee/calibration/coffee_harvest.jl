"""Paired harvest inputs for the Julia calibration. Run in examples/ecophysiology."""
module CoffeeHarvest

using AMAPSim
import MultiScaleTreeGraph as MTG
include(joinpath(@__DIR__, "..", "..", "ecophysiology", "coffee_carbon.jl"))
import .CoffeeCarbon as C

function generate(folder)
    gallery = C.WoodConstruction()
    refit = C.WoodConstruction(branch_diameter=:rubi_s3)
    @assert gallery.density_g_cm3 == refit.density_g_cm3 == 0.608
    mkpath(folder)
    open(joinpath(folder, "paired.csv"), "w") do masses
        println(masses, "seed,trunk_cm3,old_mass_g,new_mass_g")
        open(joinpath(folder, "trunk_sim.csv"), "w") do stems
            println(stems, "seed,rank,length_cm,base_mm,tip_mm")
            for seed in C.Rubi.ENSEMBLE_SEEDS
                before = C.Rubi.grow_coffee(3; seed).result
                after = C.harvest_tree(refit; seed)
                original = C.wood_inventory(before, gallery)
                fitted = C.wood_inventory(after, refit)
                controls = Dict(r.organ_id => r for r in geometry_table(before)
                                if r.organ_symbol === :Internode)
                trunk = only(a for a in C.Rubi._axes(after) if C.Rubi._axis_order(a) == 0)
                stem_id = MTG.node_id(trunk)
                volume = 0.0
                rows = filter(r -> r.organ_symbol === :Internode, geometry_table(after))
                @assert length(rows) == length(controls)
                for r in sort!(rows; by=r -> r.axis_internode_index)
                    control = controls[r.organ_id]
                    @assert control.model_length == r.model_length
                    r.axis_id == stem_id || continue
                    @assert control.base_width == r.base_width && control.top_width == r.top_width
                    volume += C.volume_cm3(r.model_length, r.base_width, r.top_width)
                    println(stems, join((seed, r.axis_internode_index, r.model_length,
                                         10*r.base_width, 10*r.top_width), ','))
                end
                println(masses, join((seed, volume, original.dry_mass_g, fitted.dry_mass_g), ','))
            end
        end
    end
    return folder
end

end
