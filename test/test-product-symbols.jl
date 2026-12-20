@testitem "FPA product declarations are explicit and preserve positional records" begin
    using AMAPSim
    dir = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals")
    path = joinpath(dir, "mod_Rauh.fpa")
    profile = joinpath(pkgdir(AMAPSim), "examples", "organs", "rauh.toml")
    raw = read_parameters(path)
    typed = read_parameters(path; product_symbols=profile)
    symbols(p) = getfield.(p.lateral_productions, :organ_symbol)
    @test symbols(typed) == [:Internode, :Inflorescence, :Leaf]
    @test symbols(raw) == fill(:Internode, 3)
    @test raw.source == typed.source
    @test read_parameters(IOBuffer(read(path)); product_symbols=profile).source.sha256 ==
          raw.source.sha256
    as_fpa(p) = sprint(io -> AMAPSim._write_legacy_parameters(io, p))
    @test as_fpa(typed) == as_fpa(raw)
    template = import_fpa(raw; id=:rauh, product_symbols=Dict(2 => :Inflorescence, 3 => :Leaf),
        warn_on_neutral_categories=false)
    @test symbols(template.parameters) == symbols(typed)
    @test template.parameters.legacy === raw.legacy
    @test symbols(raw) == fill(:Internode, 3)
    @test symbols(read_parameters(path; product_symbols=Dict("feuille" => :Leaf))) ==
          [:Internode, :Internode, :Leaf]
    @test_throws ArgumentError read_parameters(joinpath(dir, "merisier.fpa"); product_symbols=profile)
    for product_symbols in (
        Dict(0 => :Leaf), Dict(true => :Leaf), Dict(4 => :Leaf), Dict(2 => :Bud),
        Dict(3 => :Axis), Dict("inflo" => " "), Dict(2 => :Leaf, "inflo" => :Flower),
        Dict("inflo" => Dict("by_initial_age" => Dict("0" => "Leaf"))),
        Dict("inflo" => Dict("organ_symbl" => "Leaf")),
    )
        @test_throws ArgumentError read_parameters(path; product_symbols)
    end
    mktempdir() do directory
        copy = cp(path, joinpath(directory, "renamed.fpa"))
        cp(profile, joinpath(directory, "renamed.toml"))
        @test symbols(read_parameters(copy)) == symbols(raw)
        @test symbols(read_parameters(copy; product_symbols=profile)) == symbols(typed)
    end
end

@testitem "Botanical MTG and historical E agree on the same simulated plant" begin
    using MultiScaleTreeGraph
    import PlantSimEngine as PSE
    import PlantGeom
    root = pkgdir(AMAPSim)
    legacy(d) = Dict(k => v for (k,v) in d if startswith(k, "legacy_mtg_"))
    strip_role(row) = merge(row, (organ_symbol=nothing,))
    strip_kind(row) = merge(strip_role(row), (organ_kind=nothing, axis_internode_index=nothing))
    manifest(tree) = only(run_manifest(tree; include_geometry=true,
        include_lateral_geometry=true, include_mesh_summary=true)["plants"])
    prototypes(tree) = [n[:GeometryPrototype] for n in traverse(tree.topology.plant, identity)
                        if PlantGeom.has_geometry(n)]
    for (name, profile, counts) in (
        ("mod_Rauh", "rauh", (Internode=136, Leaf=54, Inflorescence=5)),
        ("merisier", "merisier", (Internode=46, Leaf=25)),
    )
        file = joinpath(root, "test", "fixtures", "native_originals", name * ".fpa")
        product_symbols = joinpath(root, "examples", "organs", profile * ".toml")
        raw = generate_plant(file; stage=2, seed=1)
        tree = generate_plant(file; stage=2, seed=1, product_symbols)
        @test isequal(strip_role.(event_table(raw)), strip_role.(event_table(tree)))
        build_geometry!(raw)
        build_geometry!(tree)
        rows = geometry_table(tree)
        @test length(rows) == sum(counts)
        for (role, n) in pairs(counts)
            @test count(row -> row.organ_symbol === role, rows) == n
            role === :Internode && continue # The initial scaffold is also an Internode.
            objects = PSE.model_objects(tree.model; scale=role)
            @test length(objects) == n
            @test all(obj -> symbol(PSE.source_node(tree.model, obj)) === role, objects)
        end
        @test isequal(strip_kind.(geometry_table(raw)), strip_kind.(rows))
        @test prototypes(raw) == prototypes(tree)
        a, b = manifest(raw), manifest(tree)
        @test legacy(a) == legacy(b)
        @test legacy(a["summary"]) == legacy(b["summary"])
        for key in ("legacy_mtg", "axis_internodes", "mesh_summary", "ranges")
            @test a["geometry"][key] == b["geometry"][key]
        end
        name == "mod_Rauh" || continue
        @test b["summary"]["legacy_mtg_element_count"] == 141
        @test b["geometry"]["legacy_mtg"]["complete_internode_rows"] == 141
        @test b["geometry"]["complete_internode_rows"] == 136
        @test b["geometry"]["complete_leaf_rows"] == 54
        mktempdir() do directory
            path = joinpath(directory, "typed.mtg")
            write_plant(path, tree)
            restored = read_plant(path)
            build_geometry!(restored)
            organs = traverse(restored, identity)
            @test count(n -> symbol(n) === :Leaf && n[:GeometryPrototype] === :feulit2, organs) == 54
            @test count(n -> symbol(n) === :Inflorescence && n[:GeometryPrototype] === :fleu101, organs) == 5
            @test only(summary_table(restored)).legacy_mtg_element_count == 141
        end
    end
end

@testitem "The child's initial physiological age selects the product once at birth" begin
    using MultiScaleTreeGraph
    import PlantSimEngine as PSE
    file = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "mod_Rauh.fpa")
    mktempdir() do directory
        path = joinpath(directory, "ages.toml")
        write(path, """
        [productions.inflo.by_initial_age]
        78 = "Inflorescence"

        [productions.feuille.by_initial_age]
        79 = "Flower"
        """)
        tree = generate_plant(file; stage=2, product_symbols=path)
        # Rauh inflorescences start at PA78. Leaves start at PA80, so the
        # deliberately nonmatching second rule retains the original symbol.
        objects = PSE.model_objects(tree.model; scale=:Inflorescence)
        @test length(objects) == 5
        @test all(obj -> PSE.source_node(tree.model, obj)[:PhysiologicalAge] == 78, objects)
        @test isempty(PSE.model_objects(tree.model; scale=:Flower))
        # The event trace also includes products since shed. Count the
        # retained products on PA80 axes directly in the current MTG.
        nodes = traverse(tree.topology.plant, identity)
        @test count(n -> symbol(n) === :Internode && n[:PhysiologicalAge] == 80, nodes) == 54
        programs = only(run_manifest(tree)["plants"])["parameters"]["effective_lateral_productions"]
        @test programs[2]["by_initial_age"] == Dict("78" => "Inflorescence")
        @test programs[2]["organ_symbol"] == "Internode"
        @test !haskey(programs[1], "by_initial_age")
    end
end
