@testitem "PlantGeom generates the default AMAPSim internode" begin
    import PlantGeom
    gb = PlantGeom.GeometryBasics
    shoot = build_initial_topology(internode_length=4.0, internode_width=0.3)
    for (sides, capped) in ((5, false), (9, true))
        build_geometry!(shoot; internode_sides=sides, cap_ends=capped)
        implicit = PlantGeom.geometry_to_mesh(shoot.internode[:geometry])
        prototype = PlantGeom.organ_prototype(:internode; n_sides=sides, cap_ends=capped)
        build_geometry!(shoot; organ_prototypes=Dict(:Internode => prototype))
        explicit = PlantGeom.geometry_to_mesh(shoot.internode[:geometry])
        @test gb.coordinates(implicit) == gb.coordinates(explicit)
        @test gb.faces(implicit) == gb.faces(explicit)
    end
end

@testitem "Original FPA drawings survive PlantSimEngine reconstruction and topology replay" begin
    using MultiScaleTreeGraph
    import PlantGeom
    gb = PlantGeom.GeometryBasics
    # In the original .dta files the same number has different meanings in
    # different profiles. Woody symbols are generated procedurally.
    cases = (
        ("mod_Rauh.fpa", :rauh, 5:6, ["fleu101", "feulit2"],
            (Internode=136, fleu101=5, feulit2=54)),
        ("merisier.fpa", :merisier, 2:11,
            ["feumeri", "feumeri1", "feumeri2", "fleumeri", "fleumeri1", "fleumeri2",
             "fleumeri3", "frumeri", "frumeri1", "apexpisum"],
            (Internode=46, feumeri2=25)),
    )
    for (filename, profile, ids, names, expected) in cases
        path = joinpath(@__DIR__, "fixtures", "native_originals", filename)
        result = generate_plant(path; stage=2, seed=1, outputs=:none)
        @test AMAPSim._drawing_profile(result.parameters) === profile
        refs = AMAPSim._drawing_references(profile)
        @test sort!(collect(keys(refs))) == collect(ids)
        @test [refs[id].name for id in ids] == names

        build_geometry!(result)
        rows = geometry_table(result)
        nodes = Dict(node_id(n) => n for n in traverse(result.topology.plant, identity))
        organs = [nodes[row.organ_id] for row in rows]
        prototypes = [n[:GeometryPrototype] for n in organs]
        @test length(rows) == sum(values(expected))
        @test all(r -> r.organ_symbol === :Internode && r.organ_kind === :wood, rows)
        @test all(r -> isapprox(r.geometric_length, r.model_length; atol=1e-8), rows)
        for (name, number) in pairs(expected)
            group = organs[prototypes .== name]
            @test length(group) == number
            if name === :Internode
                @test all(n -> n[:geometry] isa PlantGeom.ExtrudedTubeGeometry, group)
                continue
            end
            ref = first(group)[:geometry].ref_mesh
            @test ref.name == String(name)
            @test all(n -> n[:geometry].ref_mesh === ref, group)
            # LineTree stores the normal before the secondary axis. Swapping
            # them also reverses the winding of every authored triangle.
            raw = PlantGeom.reference_mesh(name).mesh
            @test gb.coordinates(ref.mesh) == [gb.Point3d(x,z,y) for (x,y,z) in gb.coordinates(raw)]
            @test Tuple.(gb.faces(ref.mesh)) == [(f[1],f[3],f[2]) for f in gb.faces(raw)]
        end

        # A topology has only its growth-unit drawing names for replay.
        build_geometry!(result.topology)
        @test [n[:GeometryPrototype] for n in organs] == prototypes
        if profile === :rauh
            mktempdir() do directory
                opf = joinpath(directory, "rauh.opf")
                write_plant(opf, result)
                restored = read_plant(opf)
                @test count(PlantGeom.has_geometry, traverse(restored, identity)) == length(rows)
                # The MTG carries no mesh buffers. The saved growth-unit keys
                # must suffice to pick the same drawings after reloading.
                mtg = joinpath(directory, "rauh.mtg")
                write_plant(mtg, result)
                replay = read_plant(mtg)
                build_geometry!(replay)
                keys = [n[:GeometryPrototype] for n in traverse(replay, identity)
                        if PlantGeom.has_geometry(n)]
                @test count(==(:feulit2), keys) == expected.feulit2
                @test count(==(:fleu101), keys) == expected.fleu101
            end
            blade = PlantGeom.organ_prototype(:cereal)
            build_geometry!(result; organ_prototypes=Dict(:Leaf => blade))
            @test all(n -> n[:geometry].ref_mesh === blade.ref_mesh, organs[prototypes .== :feulit2])
            @test all(n -> n[:geometry].ref_mesh.name == "fleu101", organs[prototypes .== :fleu101])
        end
    end
end

@testitem "Archive drawing tables resolve in the pinned PlantGeom catalogue" begin
    import PlantGeom
    @test AMAPSim._drawing_references(:pine)[11].name == "aigu101"
    @test AMAPSim._drawing_references(:fagus)[2].name == "feuipopulus"
    palm = AMAPSim._drawing_references(:coco)
    @test [palm[id].name for id in 2:11] == [
        "rachcoco", "debfcocog", "milfcocog", "finfcocog",
        "debfcocod", "milfcocod", "finfcocod", "coconut", "coconut", "mifg003",
    ]
    @test isempty(AMAPSim._drawing_references(nothing))
    for profile in unique(values(AMAPSim._DRAWING_PROFILES))
        for (_, drawing) in AMAPSim._drawing_symbols(profile)
            @test AMAPSim._DRAWING_NAMES[Symbol(drawing.name)] == drawing
            @test !isempty(PlantGeom.GeometryBasics.faces(PlantGeom.reference_mesh(drawing.name).mesh))
        end
    end
end

@testitem "PlantGeom SMB reader preserves point order and triangle winding" begin
    using TOML
    import PlantGeom
    gb = PlantGeom.GeometryBasics
    # The same authored coordinates and polygon loops are also exercised
    # by the C++ symbol observer. No installation of AMAPstudio is required.
    function encode(input)
        io = IOBuffer()
        i32(x) = write(io, hton(Int32(x)))
        i32(length(input["polygons"]))
        i32(length(input["vertices"]))
        for face in input["polygons"]
            i32(length(face))
            write(io, hton(UInt16(1)), hton(UInt16(2)))
            for id in face
                i32(0)
                i32(id)
                write(io, UInt16(0))
            end
        end
        for p in input["vertices"]
            write(io, zeros(UInt8, 12))
            for x in p
                write(io, hton(reinterpret(UInt32, Float32(x))))
            end
            write(io, zeros(UInt8, 12))
        end
        return take!(io)
    end
    shapes = TOML.parsefile(joinpath(@__DIR__, "fixtures", "authored_symbol_meshes",
                                     "authored_inputs.toml"))["shapes"]
    for input in shapes
        bytes = encode(input)
        shape = PlantGeom._read_smb_mesh(bytes)
        @test gb.coordinates(shape) == gb.Point3f[gb.Point3f(p...) for p in input["vertices"]]
        @test Tuple.(gb.faces(shape)) == [(p[1]+1,p[i-1]+1,p[i]+1)
            for p in input["polygons"] for i in 3:length(p)]
        @test_throws ArgumentError PlantGeom._read_smb_mesh(bytes[1:end-1])
        @test_throws ArgumentError PlantGeom._read_smb_mesh([bytes; 0x07])
        bad = copy(bytes)
        bad[21:24] .= 0x70
        @test_throws ArgumentError PlantGeom._read_smb_mesh(bad)
    end
    @test_throws ArgumentError PlantGeom._read_smb_mesh(fill(0x7f, 8))
end
