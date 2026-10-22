@testitem "Geometry attribute copies isolate containers while retaining payload identity" begin
    using AMAPSim, MultiScaleTreeGraph

    source = Node(NodeMTG(:/, :Scene, 1, 0), Dict{Symbol,Any}())
    payload = Ref(:custom_geometry_payload)
    first_organ = Node(source, NodeMTG(:/, :Internode, 1, 8), Dict{Symbol,Any}(
        :CustomScalar => 1.25,
        :CustomPayload => payload,
        :CustomMissing => missing,
        :CustomNothing => nothing,
        :CustomText => "retained arbitrary attribute",
    ))
    second_organ = Node(source, NodeMTG(:+, :Internode, 2, 8), Dict{Symbol,Any}(
        :CustomScalar => 2.5,
        :CustomPayload => payload,
        :CustomText => "second organ",
    ))
    before = [Dict(pairs(node_attributes(organ))) for organ in (first_organ, second_organ)]
    first_copy = AMAPSim._geometry_attribute_copy(first_organ)
    another_copy = AMAPSim._geometry_attribute_copy(first_organ)
    second_copy = AMAPSim._geometry_attribute_copy(second_organ)

    @test first_copy !== another_copy
    @test first_copy[:CustomPayload] === payload
    @test second_copy[:CustomPayload] === payload
    @test ismissing(first_copy[:CustomMissing])
    @test first_copy[:CustomText] == "retained arbitrary attribute"
    @test !haskey(first_copy, :CustomNothing)
    @test !haskey(second_copy, :CustomMissing)

    # Remove keys before attaching the disposable attributes. On an attached
    # columnar node, pop! instead removes the whole symbol bucket's column.
    @test pop!(first_copy, :CustomScalar) == 1.25
    first_copy[:CustomText] = "view preparation"
    first_copy[:PreparedOnly] = 7
    @test another_copy[:CustomScalar] == 1.25
    @test another_copy[:CustomText] == "retained arbitrary attribute"
    @test !haskey(another_copy, :PreparedOnly)
    @test isequal(
        [Dict(pairs(node_attributes(organ))) for organ in (first_organ, second_organ)],
        before)

    view = Node(NodeMTG(:/, :GeometryView, 1, 0), Dict{Symbol,Any}())
    first_view = Node(view, NodeMTG(:/, :Internode, 1, 1), first_copy)
    second_view = Node(view, NodeMTG(:/, :Internode, 2, 1), second_copy)
    @test [node_id(node) for node in traverse(view, identity)] == [1, 2, 3]
    @test first_view[:CustomPayload] === payload
    @test second_view[:CustomPayload] === payload
    @test ismissing(first_view[:CustomMissing])
    @test first_view[:PreparedOnly] == 7

    # Binding a disposable copy must not rebind a source node's attribute row.
    @test isequal(
        [Dict(pairs(node_attributes(organ))) for organ in (first_organ, second_organ)],
        before)
    first_view[:CustomScalar] = 40.0
    first_view[:ViewOnly] = :temporary
    @test first_organ[:CustomScalar] == 1.25
    @test second_organ[:CustomScalar] == 2.5
    @test !haskey(node_attributes(first_organ), :ViewOnly)
    @test second_view[:CustomScalar] == 2.5

    second_organ[:CustomScalar] = 80.0
    second_organ[:SourceOnly] = :botanical
    @test second_view[:CustomScalar] == 2.5
    @test !haskey(node_attributes(second_view), :SourceOnly)
    @test first_view[:CustomScalar] == 40.0
    @test another_copy[:CustomScalar] == 1.25
    @test another_copy[:CustomPayload] === payload
    @test payload[] === :custom_geometry_payload
end

@testitem "Disposable geometry views assign fresh contiguous IDs independently of source IDs" begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom
    using Random: Xoshiro
    using Serialization: serialize

    first_plant = build_initial_topology(internode_length=1.3, internode_width=0.2)
    second_plant = add_initial_plant!(first_plant.scene;
        plant_index=2, position=(2.0, 0.0, 0.0),
        internode_length=0.9, internode_width=0.15)
    first_plant.internode[:CustomPayload] = Ref(:retained)
    # Creating a lowercase Euler column only on the later organ exercises
    # construction in a shared columnar store without neutral-Euler insertion.
    second_plant.internode[:z_euler] = 0.23
    source_ids = [node_id(first_plant.internode), node_id(second_plant.internode)]
    @test source_ids != [2, 3]
    @test last(source_ids) - first(source_ids) > 1
    source_before = [Dict(pairs(node_attributes(node)))
        for node in traverse(first_plant.scene, identity)]

    rng_bytes(rng) = (io = IOBuffer(); serialize(io, copy(rng)); take!(io))
    function view_record(scene)
        rng = Xoshiro(17)
        before = rng_bytes(rng)
        view, source_by_view, _, _, _, _ = AMAPSim._build_geometry_view(
            scene, 6, true, rng, StandardSampling(), nothing, nothing, nothing)
        @test rng_bytes(rng) == before
        nodes = traverse(view, identity)
        @test [node_id(node) for node in nodes] == collect(1:length(nodes))
        owners = sort!(collect(keys(source_by_view)); by=node_id)
        @test [node_id(source_by_view[organ]) for organ in owners] == source_ids
        @test [organ[:SourceNodeID] for organ in owners] == source_ids
        return map(owners) do organ
            mesh = PlantGeom.refmesh_to_mesh(organ)
            (node_id(organ), node_id(parent(organ)), organ[:SourceNodeID],
                PlantGeom.get_transformation_matrix(organ[:geometry].transformation;
                    coordinate_scale=1.0),
                collect(PlantGeom.GeometryBasics.coordinates(mesh)),
                collect(PlantGeom.GeometryBasics.faces(mesh)))
        end
    end
    original = view_record(first_plant.scene)
    @test isequal(original, view_record(deepcopy(first_plant.scene)))
    @test isequal(original, view_record(first_plant.scene))
    @test isequal([Dict(pairs(node_attributes(node)))
        for node in traverse(first_plant.scene, identity)], source_before)
end
