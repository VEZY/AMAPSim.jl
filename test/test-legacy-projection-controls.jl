@testitem "Legacy export projection matches independent archived C and Z controls" begin
    using AMAPSim
    using SHA
    using TOML

    root = pkgdir(AMAPSim)
    fixture = TOML.parsefile(joinpath(root, "test", "fixtures", "legacy_projection", "index.toml"))
    @test fixture["schema_version"] == 1
    @test fixture["kind"] == "archived_cpp_legacy_projection"
    for name in ("protocol", "observations", "provenance")
        source = fixture[name]
        @test bytes2hex(sha256(read(joinpath(root, source["path"])))) == source["sha256"]
    end
    @test length(fixture["cases"]) == 5
    fields = Dict(
        "B" => "legacy_mtg_axis_count",
        "U" => "legacy_mtg_export_growth_unit_count",
        "C" => "legacy_mtg_export_growth_cycle_count",
        "Z" => "legacy_mtg_export_zone_count",
        "E" => "legacy_mtg_element_count",
    )
    order_fields = Dict(
        "B" => "axis_count", "U" => "growth_unit_count",
        "C" => "growth_cycle_count", "Z" => "zone_count", "E" => "element_count",
    )
    for case in fixture["cases"]
        @test case["gate_status"] == "qualified"
        @test length(case["captures"]) == 2
        @test length(unique(capture["canonical_mtg_sha256"] for capture in case["captures"])) == 1
        fpa = joinpath(root, case["fpa"])
        @test bytes2hex(sha256(read(fpa))) == case["fpa_sha256"]
        # Active laws are deterministic. Seed 2 is an additional Julia
        # mechanism check, not an independently captured C++ realization.
        for seed in (case["seed"], 2)
            result = generate_plant(fpa; stage=case["stage"], seed, outputs=:none)
            plant = only(run_manifest(result)["plants"])
            summary = plant["summary"]
            actual = Dict(symbol => summary[field] for (symbol, field) in fields)
            actual["P"] = 1
            @test actual == case["global_counts"]
            levels = plant["legacy_mtg_export_levels"]
            symbols = ["\$", "P", "B"]
            for name in ("growth_unit", "growth_cycle", "zone")
                level = levels[name]
                level["exported"] && push!(symbols, level["symbol"])
            end
            push!(symbols, "E")
            classes = [Dict("symbol" => symbol, "scale" => i - 1) for (i, symbol) in enumerate(symbols)]
            @test classes == case["declared_classes"]
            # Unlike the generic schema-5 summary, this independent fixture
            # retains the literal C rows by order from the raw MTG.
            orders = [Dict(
                "branching_order" => row["branching_order"],
                "counts" => Dict(symbol => row[field] for (symbol, field) in order_fields),
            ) for row in plant["legacy_mtg_export_branch_orders"]]
            @test orders == case["branch_orders"]
        end
    end
end
