@testitem "Historical E projection follows realized products independently of drawing support" begin
    using AMAPSim
    using SHA

    # Archived global-U control. There is one E on the primary axis and two
    # on the only child, each in its own growth unit. Change only the child's
    # product declaration. A custom symbol need not have a mesh to count.
    path = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases", "authored",
        "global-level-mask", "child_two_gu.fpa")
    @test bytes2hex(sha256(read(path))) ==
          "de9c9608cdf62c6881ddda622caa47478ba024d828f2b451eff491e0f1f9df11"
    for product in (:Leaf, :Sepal)
        parameters = read_parameters(path; product_symbols=Dict(1 => product))
        result = generate_plant(parameters; stage=3, seed=1)
        plant = only(run_manifest(result)["plants"])
        summary = plant["summary"]
        @test count(row -> row.symbol === product, snapshot_table(result; attributes=())) == 2
        @test summary["developed_internode_count"] == 1
        @test summary["legacy_mtg_axis_count"] == 2
        @test summary["legacy_mtg_export_growth_unit_count"] == 3
        @test summary["legacy_mtg_element_count"] == 3
        for field in ("legacy_mtg_branch_orders", "legacy_mtg_export_branch_orders")
            @test getindex.(plant[field], "element_count") == [1, 2]
        end
    end
end
