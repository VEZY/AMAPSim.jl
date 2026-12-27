@testitem "Single-template profiles validate models, roles, units and sources before growth" begin
    using TOML
    dir = joinpath(pkgdir(AMAPSim),"examples","profiles")
    path = joinpath(dir,"pb121.toml")
    bytes = read(joinpath(dir,"coconut.fpa"))
    initial = read_profile(path)
    @test initial.template isa PlantTemplate
    @test initial.template.species == :cocos_nucifera
    @test validate_profile(path)
    @test "AMAPSim.PinnateLeaf@1" in available_models(:Leaf)
    @test isempty(available_models(:Fruit))
    @test describe_model(:PinnateLeaf).slot == "shape"
    @test_throws ArgumentError describe_model("Missing.Model@1")
    info = inspect_profile(initial)
    @test info.architecture.fpa_sha256 == info.architecture.sha256
    @test any(r -> r.name == "Lamina" && r.role == "Leaf", info.architecture.products)
    key = "organs.Leaf.shape.rachis_length_m"
    row = only(filter(r -> r.path == key, info.parameters))
    @test (row.unit,row.origin,row.value) == ("m","measured",3.972)
    changed = with_parameter(initial, key, 3.2)
    @test changed.models.shape.rachis_length_m == 3.2
    @test initial.models.shape.rachis_length_m == 3.972
    @test only(filter(r -> r.path == key, inspect_profile(changed).parameters)).origin == "user"
    @test_throws DomainError with_parameter(initial, key, -1.0)
    @test_throws ArgumentError with_parameter(initial, key, true)
    @test_throws ArgumentError with_parameter(initial, key, Inf)
    @test_throws ArgumentError with_parameter(initial, key * "x", 3)
    @test_throws ArgumentError with_parameter(initial, "organs.Leaf.rachis.mode", "unknown")
    @test with_parameter(initial, "organs.Leaf.rachis.mode", :planar).models.rachis.mode == :planar

    source = read(path,String)
    for (before,after) in (
        "schema_version = 2"=>"schema_version = 3",
        "coconut.fpa"=>"missing.fpa",
        "AMAPSim.PinnateLeaf@1"=>"Unknown.Leaf@1",
        "AMAPSim.PinnateLeaf@1"=>"AMAPSim.Expansion@1",
        "Lamina = \"Leaf\""=>"Lamina = \"Fruit\"",
        "Lamina = \"Leaf\""=>"Unknown = \"Leaf\"",
        "taper = -"=>"unexpected = -",
        "measured"=>"not-a-provenance",
    )
        @test occursin(before, source)
        @test_throws ArgumentError read_profile(IOBuffer(replace(source,before=>after)); source=path)
    end
    mktempdir() do tmp
        target = joinpath(tmp, "copy.toml")
        @test_throws ArgumentError write_profile(target, changed)
        file = joinpath(tmp, "coconut.fpa")
        write(file, bytes)
        write_profile(target, changed)
        @test_throws ArgumentError write_profile(target, changed)
        @test_throws ArgumentError write_profile(file, changed; overwrite=true)
        @test read(file) == bytes
        moved = read_profile(target)
        @test inspect_profile(moved) == inspect_profile(changed)
        @test read(target,String) == sprint(io -> write_profile(io,moved))
        write(file, [bytes; 0x0a])
        @test_throws ArgumentError validate_profile(target)

        workshop = Dict("format"=>"AMAPSim.reference-axis","version"=>2,
            "filename"=>"coconut.fpa","fpa_hex"=>bytes2hex(bytes),"labels"=>Dict(),
            "product_symbols"=>Dict("3"=>"Leaf"))
        open(io->TOML.print(io,workshop),joinpath(tmp,"palm.axis.toml"),"w")
        doc = TOML.parse(source)
        arch = only(doc["templates"])["architecture"]
        arch["source"] = "palm.axis.toml"
        parse_document() = read_profile(IOBuffer(sprint(io->TOML.print(io,doc))); source=target)
        @test_throws ArgumentError parse_document()
        delete!(arch,"products")
        @test inspect_profile(parse_document()).architecture.fpa_sha256 == info.architecture.sha256
        arch["source"] = joinpath(dir,"coconut.fpa")
        @test_throws ArgumentError parse_document()
    end
    @test bytes == read(joinpath(dir,"coconut.fpa"))
end

@testitem "FPA and profile histories agree, leaf dimensions stay detached" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    dir = joinpath(pkgdir(AMAPSim),"examples","profiles")
    fpa = joinpath(dir,"maize.fpa")
    path = joinpath(dir,"maize.toml")
    direct = generate_plant(fpa; stage=10, seed=2026, product_symbols=Dict("Lamina"=>:Leaf))
    p = generate_plant(path; stage=10, seed=2026)
    @test isequal(event_table(direct),event_table(p))
    @test isequal(snapshot_table(direct),snapshot_table(p))
    @test only(summary_table(p)).leaf_count == 17
    @test_throws ArgumentError generate_plant(p.profile; product_symbols=Dict())
    @test_throws ArgumentError profile_geometry(p; bending=:planar)
    field = "organs.Leaf.shape.lengths_m"
    @test_throws ArgumentError with_parameter(p.profile,field,[0.3])
    @test_throws ArgumentError with_parameter(p.profile,field,fill(NaN,17))
    @test_throws ArgumentError with_parameter(p.profile,field,fill(-1.,17))
    dims = copy(p.profile.models.shape.lengths_m)
    dims[3] = 0.30
    variant = with_parameter(p,field,dims)
    @test variant.result === p.result
    function lengths(plant)
        tree = profile_geometry(plant)
        nodes = filter(n -> MTG.symbol(n) === :Leaf, collect(MTG.traverse(tree,identity)))
        return [n[:Length] for n in sort!(nodes; by=n -> n[:BearerAxisInternodeIndex])]
    end
    @test lengths(p) ≈ 100 .* p.profile.models.shape.lengths_m
    @test lengths(variant) ≈ 100 .* dims
    @test lengths(p)[3] != 30.0
    @test isequal(snapshot_table(direct),snapshot_table(p))
    @test length(geometry_table(p)) == 34
    @test run_manifest(p; include_geometry=true)["profile"]["schema_version"] == 2
    @test_throws ArgumentError run_manifest(p; include_mesh_summary=true)

    # A shared simulation invalidates geometry cached by another view.
    fresh = generate_plant(path;seed=2026)
    advance_to!(fresh, 1.5)
    @test isnothing(only(summary_table(fresh)).stage)
    @test advance_to!(fresh, 5.) === fresh
    @test only(summary_table(fresh)).stage === 5
    second = with_parameter(fresh,field,dims)
    n = length(geometry_table(second))
    advance_to!(fresh,10.)
    @test length(geometry_table(second)) > n
    @test second.result.requested_stage === 0
    @test isequal(event_table(second),event_table(direct))
    @test isequal(summary_table(second),summary_table(direct))
    @test isequal(snapshot_table(second; attributes=(:Stage, :EmissionTime, :OrganState)),
                  snapshot_table(direct; attributes=(:Stage, :EmissionTime, :OrganState)))
end

@testitem "Compound and simple leaves use existing botanical owners" begin
    using TOML
    import PlantGeom
    import MultiScaleTreeGraph as MTG
    dir = joinpath(pkgdir(AMAPSim),"examples","profiles")
    p = generate_plant(joinpath(dir,"pb121.toml");stage=10,seed=2026)
    before = snapshot_table(p)
    @test only(summary_table(p)).leaf_count == 98
    for mode in (:prescribed,:planar,:vpalm,:balanced)
        if mode in (:vpalm,:balanced) && !isdefined(PlantGeom,:bend_axis)
            @test_throws ArgumentError profile_geometry(p; bending=mode)
            continue
        end
        root = profile_geometry(p; bending=mode)
        nodes = collect(MTG.traverse(root,identity))
        @test count(PlantGeom.has_geometry,nodes) == 58
        live = filter(n -> MTG.symbol(n) === :Leaf, nodes)
        @test length(live) == 19
        @test sort([n[:Rank] for n in live]) == 1:19
        @test Set(n[:SourceID] for n in live) ⊆ Set(r.node_id for r in before if r.symbol === :Leaf)
        @test all(n -> all(c -> c[:SourceID] == n[:SourceID], MTG.children(n)), live)
    end
    @test isequal(snapshot_table(p), before)
    @test_throws ArgumentError profile_geometry(p; bending=:invalid)
    @test_throws ArgumentError build_geometry!(p)

    # Synthetic age-table measurements, independent of any local data.
    path = joinpath(dir,"maize.toml")
    doc = TOML.parsefile(path)
    t = only(doc["templates"])
    delete!(t,"provenance")
    t["organs"] = Dict("Leaf" => t["organs"]["Leaf"])
    t["organs"]["Leaf"]["shape"] = Dict(
        "model"=>"AMAPSim.SimpleLeaf@1", "blade_cm"=>[[10.0,12.0]],
        "areas_cm2"=>[[30.0,36.0]], "retention"=>[[0.0,1.0]],
        "length_ratio"=>1.1, "area_factor"=>0.6, "seed_offset"=>42, "stage"=>10,
        "bend_deg"=>20.0)
    simple = read_profile(IOBuffer(sprint(io->TOML.print(io,doc))); source=path)
    @test_throws ArgumentError with_parameter(simple,"organs.Leaf.shape.retention",[[1.1,1.]])
    @test_throws ArgumentError with_parameter(simple,"organs.Leaf.shape.areas_cm2",[[30.]])
    tree = generate_plant(simple; seed=2026)
    @test_throws ArgumentError profile_geometry(tree)
    advance_to!(tree,10.)
    root = profile_geometry(tree)
    leaves = filter(n -> MTG.symbol(n) === :Leaf, collect(MTG.traverse(root,identity)))
    @test count(n -> n[:CrownRetained],leaves) == 16
    @test sum(n[:EstimatedLeafAreaCm2] for n in leaves) ≈ 16 * 36.0
end
