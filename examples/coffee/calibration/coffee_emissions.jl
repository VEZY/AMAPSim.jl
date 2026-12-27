"""Export the Rubi emission histories from the examples/ecophysiology environment."""
module CoffeeEmissions

include(joinpath(@__DIR__, "..", "run.jl"))

# Every metamer provides two positions. Keep the unoccupied ones in the
# denominator. Use the supporting metamer as the earliest possible date
# of a visible pair, even when the leaf program starts before its bearer.
function write_history(io, tree, seed)
    leaves = _coffee_leaves(tree)
    groups = Dict{Tuple{Int,Int},Vector{eltype(leaves)}}()
    for leaf in leaves
        key = (Int(leaf[:BearerAxisID]), Int(leaf[:BearerAxisInternodeIndex]))
        push!(get!(groups, key, eltype(leaves)[]), leaf)
    end
    for axis in _axes(tree)
        nodes = AMAPSim._pipe_model_axis_internodes(axis)
        isempty(nodes) && continue
        order = _axis_order(axis)
        for (rank, node) in enumerate(nodes)
            pair = pop!(groups, (node_id(axis), rank), eltype(leaves)[])
            @assert length(pair) <= 2 && all(AMAPSim.organ_is_active, pair)
            for slot in 1:2
                leaf = slot <= length(pair) ? pair[slot] : nothing
                time = Float64(node[:EmissionTime])
                if !isnothing(leaf)
                    time = max(time, Float64(leaf[:EmissionTime]))
                end
                area = isnothing(leaf) ? 0.0 : Float64(leaf[:EstimatedLeafAreaCm2])
                offset = isnothing(leaf) ? 0.0 : time - Float64(leaf[:BirthTime])
                mature = isnothing(leaf) ? 0.0 :
                         COFFEE_LEAF_BLADE_LENGTH_CM * Float64(leaf[:MatureLengthScale])
                length_cm = mature * clamp((FINAL_HORIZON - time + offset) /
                                           LEAF_EXPANSION_HORIZON, 0.35, 1.0)
                @assert rubi_leaf_area_cm2(length_cm) ≈ area
                @assert 0 <= time <= FINAL_HORIZON + 1e-8
                println(io, join((seed, node_id(axis), order, length(nodes), rank, slot,
                                  time, area, offset, mature), ','))
            end
        end
    end
    @assert isempty(groups)
end

function generate(folder)
    mkpath(folder)
    path = joinpath(folder, "emissions.csv")
    open(path, "w") do io
        println(io, "seed,axis,order,size,rank,slot,time,area,offset,mature")
        for seed in ENSEMBLE_SEEDS
            tree = grow_coffee(FINAL_HORIZON; seed, reconstruct_geometry=false).result
            write_history(io, tree, seed)
            flush(io)
        end
    end
    return path
end

end
