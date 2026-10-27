"""Focused benchmark-backend checks. Run through Kaimon after loading arena.jl."""
module ArchitectureArenaPrototypeTests

using AMAPSim, Test
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
const Arena = Main.ArchitectureArenaPrototype

encoding(symbol, index=1) = MTG.NodeMTG(:+, symbol, index, 8)
ids(node) = MTG.node_id.(collect(MTG.children(node)))
function rows(root)
    return map(MTG.traverse(root, identity; type=typeof(root))) do node
        p = parent(node)
        (; id=MTG.node_id(node), parent=p === nothing ? nothing : MTG.node_id(p),
            encoding=(MTG.link(node), MTG.symbol(node), MTG.index(node), MTG.scale(node)),
            children=ids(node), attributes=Dict{Symbol,Any}(pairs(MTG.node_attributes(node))))
    end
end

function run_tests()
    return @testset "Experimental compact architecture backend" begin
        @testset "Import and projection retain preorder and attributes" begin
            topology = AMAPSim.build_initial_topology(; stage=0)
            # A new child of an earlier organ is visited before the older bud.
            samples = [1.0, 2.0]
            late = MTG.add_node!(topology.internode, MTG.new_id(topology.scene),
                encoding(:Probe), (; value=3.0, samples, absent=nothing))
            MTG.add_node!(topology.scene, MTG.new_id(topology.scene),
                encoding(:Probe, 2), (; value=4.0))
            preorder = MTG.traverse(topology.scene, MTG.node_id; type=Int)
            @test !issorted(preorder)
            expected = rows(topology.scene)
            converted = Arena.convert_topology(topology)
            @test rows(converted.scene) == expected
            for name in fieldnames(typeof(topology))
                old = getfield(topology, name)
                new = getfield(converted, name)
                @test old === nothing ? new === nothing : MTG.node_id(new) == MTG.node_id(old)
            end
            converted_late = MTG.get_node(converted.scene, MTG.node_id(late))
            @test converted_late[:samples] === samples
            projection = Arena.materialize(converted.scene)
            @test projection isa MTG.Node
            @test rows(projection) == expected
            @test MTG.get_node(projection, MTG.node_id(late))[:samples] === samples
        end

        @testset "Live refs survive layout changes and reject invalid owners" begin
            store = Arena.ArenaStore()
            root = Arena.add!(store, 1, 0, MTG.NodeMTG(:/, :Scene, 1, 0), (;))
            a = MTG.add_node!(root, 2, encoding(:Leaf, 1), (; value=1.0))
            b = MTG.add_node!(root, 3, encoding(:Leaf, 2), (; value=2.0))
            c = MTG.add_node!(root, 4, encoding(:Leaf, 3), (; value=3.0))
            bref = MTG.attribute_ref(b, :value, Float64)
            cref = MTG.attribute_ref(c, :value, Float64)
            aref = MTG.attribute_ref(a, :value, Float64)
            @test root[1] == a
            @test ids(root) == [2, 3, 4]
            @test cref[] === 3.0
            cref[] = 4
            @test c[:value] === 4.0
            c[:value] = 5.0
            @test cref[] === 5.0

            # Widen the shared value column on a different row and add a field.
            b[:value] = "incompatible"
            b[:new_field] = [7, 8]
            @test cref[] === 5.0
            @test_throws TypeError bref[]
            @test_throws TypeError setindex!(bref, 7.0)
            @test b[:value] == "incompatible"
            b[:value] = 2.5
            @test bref[] === 2.5
            delete!(MTG.node_attributes(c), :value)
            @test_throws KeyError cref[]
            @test_throws KeyError setindex!(cref, 8.0)
            @test !haskey(c, :value)
            c[:value] = 5.5
            @test cref[] === 5.5

            row_before = last(Arena.bucket(MTG.node_attributes(c)))
            MTG.delete_node!(a)
            @test last(Arena.bucket(MTG.node_attributes(c))) != row_before
            @test cref[] === 5.5
            @test bref[] === 2.5
            @test_throws ArgumentError aref[]
            @test_throws ArgumentError setindex!(aref, 9.0)
            @test ids(root) == [3, 4]

            MTG.reparent!(c, b)
            @test parent(c) == b
            @test ids(root) == [3]
            @test ids(b) == [4]
            @test cref[] === 5.5
            before_cycle = rows(root)
            @test_throws ArgumentError MTG.reparent!(b, c)
            @test rows(root) == before_cycle
            MTG.reparent!(c, nothing)
            @test MTG.get_root(c) == c
            @test MTG.get_node(root, 4) === nothing
            @test cref[] === 5.5
            MTG.reparent!(c, b)
            MTG.prune!(b)
            @test isempty(MTG.children(root))
            @test MTG.get_node(root, 3) === nothing
            @test MTG.get_node(root, 4) === nothing
            @test_throws ArgumentError bref[]
            @test_throws ArgumentError cref[]
            @test_throws ArgumentError MTG.node_attributes(c)
            @test MTG.new_id(root) == 5
            d = MTG.add_node!(root, 5, encoding(:Leaf, 4), (; value=10.0))
            @test MTG.attribute_ref(d, :value, Float64)[] === 10.0
            @test_throws ArgumentError MTG.add_node!(root, 3, encoding(:Leaf), (; value=11.0))
            @test_throws ArgumentError bref[]
        end

        @testset "Newborn status sharing preserves explicit ownership" begin
            store = Arena.ArenaStore()
            root = Arena.add!(store, 1, 0, MTG.NodeMTG(:/, :Scene, 1, 0), (;))
            node = MTG.add_node!(root, 2, encoding(:Leaf),
                (; length=1.0, samples=[1.0, 2.0], optional=nothing))
            adapted = PSE.Status((; length=node[:length], samples=node[:samples],
                runtime_counter=0, node))
            shared = Arena.shared_status(node, adapted, (;))
            @test shared.node === node
            @test PSE.refvalue(shared, :length) isa Arena.ArenaAttributeRef{Float64}
            @test PSE.refvalue(shared, :samples) isa Arena.ArenaAttributeRef
            @test shared.samples === node[:samples]
            shared.length = 2.0
            @test node[:length] === 2.0
            node[:length] = 3.0
            @test shared.length === 3.0
            shared.runtime_counter = 1
            @test !haskey(node, :runtime_counter)
            @test shared.optional === nothing

            # An equal mutable adapter override retains its separate object.
            separate = copy(node[:samples])
            @test separate == node[:samples] && separate !== node[:samples]
            private_adapter = Arena.shared_status(node, (; samples=separate), (;))
            @test !(PSE.refvalue(private_adapter, :samples) isa Arena.ArenaAttributeRef)
            @test private_adapter.samples === separate
            private_adapter.samples[1] = 99.0
            @test node[:samples] == [1.0, 2.0]

            # Even an identical scalar initial override remains a private cell.
            explicit_samples = copy(node[:samples])
            explicit = Arena.shared_status(node, adapted,
                (; length=node[:length], samples=explicit_samples))
            @test !(PSE.refvalue(explicit, :length) isa Arena.ArenaAttributeRef)
            @test explicit.samples === explicit_samples
            @test explicit.node === node
            explicit.length = 7.0
            explicit.samples[2] = 88.0
            @test node[:length] === 3.0
            @test node[:samples] == [1.0, 2.0]
        end
    end
end

end
