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
