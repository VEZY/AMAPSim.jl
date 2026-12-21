@testitem "DTA symbol tables travel with the FPA and survive geometry replay" begin
    using MultiScaleTreeGraph
    import PlantGeom
    using SHA
    path = joinpath(@__DIR__, "fixtures", "native_originals", "mod_Rauh.fpa")
    root = pkgdir(AMAPSim)
    declarations = joinpath(root, "examples", "organs", "rauh.toml")
    # Same six local IDs as mod_Rauh.dta, with the flower and leaf replaced
    # by the two Cecropia shapes. Neither the FPA digest nor the DTA labels
    # are reliable identifiers for these two drawings.
    table = raw"""
    6 symbole(s)
    entre-noeud 1 entn105 6
    entre-noeud 2 nentn105 6
    entre-noeud 3 fentn105 6
    entre-noeud 4 entn106.smb 6
    entre-noeud 5 /archive/symbols/fleulau.smb 6
    entre-noeud 6 C:\library\feucecro.SMB 6
    Symbole 1
    EMISSION 0 0 0
    """
    mktempdir() do dir
        fpa = cp(path, joinpath(dir, "plant.fpa"))
        dta = joinpath(dir, "plant.dta")
        write(dta, replace(table, "\n" => "\r\n"))
        p = read_parameters(fpa; product_symbols=declarations)
        d = p.source.drawings
        @test d.path == dta
        @test d.sha256 == bytes2hex(sha256(read(dta)))
        @test d.procedural == [1,2,3,4]
        @test d.symbols[5] == (kind=:flower, name="fleulau")
        @test d.symbols[6] == (kind=:leaf, name="feucecro")
        @test isempty(d.unresolved) && isempty(d.undeclared)
        @test AMAPSim._drawing_profile(read_parameters(fpa; drawings=nothing)) === :rauh
        @test read_parameters(IOBuffer(read(fpa)); source=fpa).source.drawings === nothing
        @test read_parameters(IOBuffer(read(fpa)); drawings=dta).source.drawings.symbols == d.symbols
        @test all(q -> q.organ_symbol === :Internode, read_parameters(fpa).lateral_productions)
        @test generate_plant(fpa; stage=0, drawings=dta).parameters.source.drawings.sha256 == d.sha256
        @test isnothing(generate_plant(fpa; stage=0, drawings=nothing).parameters.source.drawings)

        # A second table can use the same local ID for a different drawing.
        # Preserve its original alias even when grouped for display.
        write(dta, replace(table, "feucecro" => "milfcocog"))
        @test read_parameters(fpa).source.drawings.symbols[6] == (kind=:leaf, name="milfcocog")
        @test p.source.drawings.symbols[6].name == "feucecro"
        tree = generate_plant(p; stage=2, seed=1)
        build_geometry!(tree)
        source = only(run_manifest(tree)["plants"])["parameters"]
        @test source["drawings"] == Dict("path"=>dta, "sha256"=>d.sha256)
        function counts(plant)
            nodes = traverse(plant, identity)
            return (count(n -> symbol(n) === :Leaf && n[:GeometryPrototype] === :feucecro, nodes),
                    count(n -> symbol(n) === :Inflorescence && n[:GeometryPrototype] === :fleulau, nodes))
        end
        @test counts(tree.topology.plant) == (54, 5)
        file = joinpath(dir, "test.mtg")
        write_plant(file, tree)
        restored = read_plant(file)
        build_geometry!(restored)
        @test counts(restored) == (54, 5)
        build_geometry!(tree; organ_prototypes=Dict(:Leaf => PlantGeom.organ_prototype(:broadleaf)))
        @test counts(tree.topology.plant) == (0, 5)
    end
end

@testitem "DTA diagnostics distinguish missing IDs, unavailable shapes and invalid files" begin
    path = joinpath(@__DIR__, "fixtures", "native_originals", "mod_Rauh.fpa")
    mktempdir() do dir
        fpa = cp(path, joinpath(dir, "test.fpa"))
        dta = joinpath(dir, "test.DTA")
        write(dta, "3 symbole(s)\norgan 1 entn105\norgan 6 feucafe\norgan 5 unknown.smb\n")
        p = @test_logs (:warn, r"Missing DTA drawings") read_parameters(fpa)
        @test p.source.drawings.undeclared == [2,3,4]
        @test p.source.drawings.unresolved == Dict(5 => "unknown")
        @test p.source.drawings.symbols[6].name == "feucafe"
        @test isnothing(AMAPSim._drawing_at_age(p, 77))

        for invalid in ("not a table", "3 symbole(s)\norgan 1 entn105",
                        "1 symbole(s)\norgan 0 feucafe", "1 symbole(s)\norgan 2",
                        "2 symbole(s)\norgan 1 entn105\norgan 1 feucafe")
            write(dta, invalid)
            @test_throws ArgumentError read_parameters(fpa; drawings=dta)
        end
        p = @test_logs (:warn, r"Ignoring unreadable DTA") read_parameters(fpa)
        @test AMAPSim._drawing_profile(p) === :rauh
        @test_throws ArgumentError read_parameters(fpa; drawings=joinpath(dir, "missing.dta"))
        @test_throws ArgumentError read_parameters(IOBuffer(read(fpa)); source=fpa, drawings=:auto)
    end
end
