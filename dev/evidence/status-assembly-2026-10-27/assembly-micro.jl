# Include through Kaimon; requires the candidate PSE revision.
using PlantSimEngine, MultiScaleTreeGraph, TOML
module OrganStatusMicro
using PlantSimEngine, MultiScaleTreeGraph
const P = PlantSimEngine
# Same overlay sequence as the historical assembler; only construction differs.
function former(adapter, node, initial_status; use_status_adapter=true)
    adapted_status = use_status_adapter ? adapter.status(node) : nothing
    data = Dict{Symbol,Any}()
    P._status_data!(data, node_attributes(node))
    P._status_data!(data, adapted_status)
    data[:node] = node
    P._status_data!(data, initial_status)
    data[:node] = node
    names = Tuple(keys(data))
    return Status{names}(Tuple(values(data)))
end
function batch(f, adapter, node, n)
    output = Vector{Any}(undef, n)
    for i in eachindex(output)
        output[i] = f(adapter, node, NamedTuple(); use_status_adapter=false)
    end
    output
end
function run()
    rows = Any[]
    for width in (8, 36, 64)
        root = Node(NodeMTG(:/, :Scene, 1, 0))
        model = CompositeModel(root)
        names = ntuple(i -> Symbol("x", i), width)
        attrs = merge(NamedTuple{names}(ntuple(i -> Float64(i)/4, width)),
                      (payload=[1.0], marker=Ref(3)))
        node = Node(root, NodeMTG(:+, :Leaf, 1, 1), attrs)
        expected = former(model.source_adapter, node, NamedTuple(); use_status_adapter=false)
        for (variant, f) in (("baseline", former), ("plainval", P._organ_status))
            batch(f, model.source_adapter, node, 4)
            observed = f(model.source_adapter, node, NamedTuple(); use_status_adapter=false)
            @assert keys(observed) == keys(expected)
            @assert isequal(NamedTuple(observed), NamedTuple(expected))
            for iteration in 1:3
                GC.gc()
                t = @timed batch(f, model.source_adapter, node, 3000)
                push!(rows, Dict("variant"=>variant, "width"=>width,
                    "iteration"=>iteration, "seconds"=>t.time, "bytes"=>t.bytes,
                    "compile_seconds"=>t.compile_time,
                    "recompile_seconds"=>t.recompile_time))
            end
        end
    end
    rows
end
end
micro_rows = OrganStatusMicro.run()
open(joinpath(OUT, "assembly-production-micro.toml"), "w") do io
    TOML.print(io, Dict("rows"=>micro_rows); sorted=true)
end
nothing
