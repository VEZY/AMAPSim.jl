@testitem "Reference drawings work without the historical artifact" begin
    import PlantGeom
    gb = PlantGeom.GeometryBasics
    rows = mesh_catalogue(; historical=false)
    @test length(rows) == 6
    @test all(r -> r.source === :builtin, rows)
    @test allunique(getproperty.(rows, :name))
    for row in rows
        ref = reference_mesh(row.name)
        @test ref isa PlantGeom.RefMesh
        @test ref.name == row.name
        pts = gb.coordinates(ref.mesh)
        @test all(p -> all(isfinite, p), pts)
        @test !isempty(gb.faces(ref.mesh))
        @test all(f -> all(i -> 1 <= Int(i) <= length(pts), f), gb.faces(ref.mesh))
        @test pts !== gb.coordinates(reference_mesh(row.name).mesh)
    end
    for name in ("", "absent-drawing", "../outside", "/tmp/input", "a\\b", "a\0")
        @test_throws ArgumentError reference_mesh(name)
    end
    plant = build_initial_topology(internode_length=4.0, internode_width=0.3)
    prototype = PlantGeom.RefMeshPrototype(reference_mesh("internode"); warn=false)
    build_geometry!(plant; organ_prototypes=Dict(:Internode => prototype))
    @test plant.internode[:geometry].ref_mesh.name == "internode"
end

@testitem "SMB reader preserves point order and triangle winding" begin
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
        shape = AMAPSim._read_smb_mesh(bytes)
        @test gb.coordinates(shape) == gb.Point3f[gb.Point3f(p...) for p in input["vertices"]]
        @test Tuple.(gb.faces(shape)) == [(p[1]+1,p[i-1]+1,p[i]+1)
            for p in input["polygons"] for i in 3:length(p)]
        @test_throws ArgumentError AMAPSim._read_smb_mesh(bytes[1:end-1])
        @test_throws ArgumentError AMAPSim._read_smb_mesh([bytes; 0x07])
        bad = copy(bytes)
        bad[21:24] .= 0x70
        @test_throws ArgumentError AMAPSim._read_smb_mesh(bad)
    end
    @test_throws ArgumentError AMAPSim._read_smb_mesh(fill(0x7f, 8))
end
