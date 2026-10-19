@testmodule LegacyProjectionFixtures begin
    using AMAPSim

    function add_unit(axis; cycles=1, zones=1, realized=true)
        scales = AMAPSim.AMAPSIM_MTG_SCALES
        shoot = AMAPSim._amapsim_node(axis, :/, :AnnualShoot, 1, scales.annual_shoot)
        unit = AMAPSim._amapsim_node(
            shoot, :/, :GrowthUnit, 1, scales.growth_unit;
            attributes=(PhysiologicalAge=1,),
        )
        for cycle_index in 1:cycles
            cycle = AMAPSim._amapsim_node(
                unit, :/, :GrowthCycle, cycle_index, scales.growth_cycle,
            )
            for zone_index in 1:zones
                zone = AMAPSim._amapsim_node(
                    cycle, :/, :Zone, zone_index, scales.zone;
                    attributes=(DevelopmentSiteCount=realized ? 1 : 0,),
                )
                if realized
                    phytomer = AMAPSim._amapsim_node(
                        zone, :/, :Phytomer, 1, scales.phytomer,
                    )
                    AMAPSim._amapsim_node(phytomer, :/, :Internode, 1, scales.organ)
                end
            end
        end
        return unit
    end
end

@testitem "Legacy export suppresses single-child levels without changing native counts" begin
    using AMAPSim.Modeling

    topology = build_initial_topology(runtime_scaffold=true)
    empty_summary = only(summary_table(topology))
    @test !empty_summary.legacy_mtg_exports_growth_units
    @test !empty_summary.legacy_mtg_exports_growth_cycles
    @test !empty_summary.legacy_mtg_exports_zones
    @test all(level.maximum_children == 0 for level in
              AMAPSim._legacy_mtg_export_projection(topology.plant).levels)

    topology = build_initial_topology()
    topology.growth_unit[:PhysiologicalAge] = 1
    before = topology_signature(topology.scene)
    summary = only(summary_table(topology))
    @test summary.legacy_mtg_developed_growth_unit_count == 1
    @test summary.legacy_mtg_developed_zone_count == 1
    @test summary.legacy_mtg_axis_count == 1
    @test summary.legacy_mtg_element_count == 1
    @test summary.legacy_mtg_export_growth_unit_count == 0
    @test summary.legacy_mtg_export_growth_cycle_count == 0
    @test summary.legacy_mtg_export_zone_count == 0
    projection = AMAPSim._legacy_mtg_export_projection(topology.plant)
    @test all(level.maximum_children == 1 && !level.exported for level in projection.levels)
    @test only(projection.branch_orders)["element_count"] == 1
    @test only(projection.branch_orders)["growth_unit_count"] == 0
    @test only(projection.branch_orders)["growth_cycle_count"] == 0
    @test only(projection.branch_orders)["zone_count"] == 0
    @test topology_signature(topology.scene) == before
end

@testitem "Legacy export scans empty and hidden containers before visibility" setup=[LegacyProjectionFixtures] begin
    using AMAPSim.Modeling
    using MultiScaleTreeGraph: prune!

    topology = build_initial_topology()
    topology.growth_unit[:PhysiologicalAge] = 1
    LegacyProjectionFixtures.add_unit(topology.axis; realized=false)
    summary = only(summary_table(topology))
    @test summary.developed_growth_unit_count == 2
    @test summary.legacy_mtg_developed_growth_unit_count == 1
    @test summary.legacy_mtg_exports_growth_units
    @test summary.legacy_mtg_export_growth_unit_count == 1

    topology = build_initial_topology()
    topology.growth_unit[:PhysiologicalAge] = 1
    scales = AMAPSim.AMAPSIM_MTG_SCALES
    hidden = AMAPSim._amapsim_node(
        topology.phytomer, :+, :Axis, 1, scales.axis;
        attributes=(Nature=2, State="active"),
    )
    LegacyProjectionFixtures.add_unit(hidden; cycles=2, zones=2)
    LegacyProjectionFixtures.add_unit(hidden; realized=false)
    summary = only(summary_table(topology))
    @test summary.axis_count == 2
    @test summary.legacy_mtg_axis_count == 1
    @test summary.legacy_mtg_element_count == 1
    @test summary.legacy_mtg_export_growth_unit_count == 1
    @test summary.legacy_mtg_export_growth_cycle_count == 1
    @test summary.legacy_mtg_export_zone_count == 1
    projection = AMAPSim._legacy_mtg_export_projection(topology.plant)
    @test all(level.maximum_children == 2 && level.exported for level in projection.levels)
    @test length(projection.branch_orders) == 1
    @test only(projection.branch_orders)["axis_count"] == 1
    @test only(projection.branch_orders)["growth_cycle_count"] == 1
    prune!(hidden)
    @test all(!level.exported for level in
              AMAPSim._legacy_mtg_export_projection(topology.plant).levels)

    # Empty preformation is instantiated, even when only neoformation owns E.
    empty_preformed = AMAPSim._amapsim_node(
        topology.growth_cycle, :+, :Zone, 2, scales.zone;
        attributes=(DevelopmentSiteCount=0,),
    )
    @test only(summary_table(topology)).legacy_mtg_exports_zones
    @test only(summary_table(topology)).legacy_mtg_export_zone_count == 1
    prune!(empty_preformed)
    second = add_initial_plant!(topology.scene; plant_index=2)
    second.growth_unit[:PhysiologicalAge] = 1
    LegacyProjectionFixtures.add_unit(second.axis; realized=false)
    rows = summary_table(topology.scene)
    @test getfield.(rows, :legacy_mtg_exports_growth_units) == [false, true]
    @test getfield.(rows, :legacy_mtg_export_growth_unit_count) == [0, 1]
end

@testitem "Legacy export matches authenticated deterministic global U controls" begin
    using AMAPSim
    using SHA

    # Expectations are literal archived MTG rows, authenticated before this
    # projection existed; see dev/evidence/par3-2026-10-19/global-u-mask-*.
    for (name, hash, exported_units, elements) in (
        ("child_one_gu.fpa", "ef2e2ea266a8bc9bcce32b25c55234772028047f6a1be9c2559ad3c26c821943", 0, 2),
        ("child_two_gu.fpa", "de9c9608cdf62c6881ddda622caa47478ba024d828f2b451eff491e0f1f9df11", 3, 3),
    )
        path = joinpath(pkgdir(AMAPSim), "reference", "legacy", "cases", "authored", "global-level-mask", name)
        @test bytes2hex(sha256(read(path))) == hash
        result = generate_plant(path; stage=3, seed=1, outputs=:none)
        manifest = only(run_manifest(result)["plants"])
        summary = manifest["summary"]
        @test summary["legacy_mtg_axis_count"] == 2
        @test summary["legacy_mtg_element_count"] == elements
        @test summary["legacy_mtg_export_growth_unit_count"] == exported_units
        @test summary["legacy_mtg_export_growth_cycle_count"] == 0
        @test summary["legacy_mtg_export_zone_count"] == 0
        levels = manifest["legacy_mtg_export_levels"]
        @test levels["growth_unit"]["exported"] == (exported_units > 0)
        @test !levels["growth_cycle"]["exported"]
        @test !levels["zone"]["exported"]
        orders = manifest["legacy_mtg_export_branch_orders"]
        @test getindex.(orders, "axis_count") == [1, 1]
        @test getindex.(orders, "element_count") == [1, elements - 1]
        @test sum(row["growth_unit_count"] for row in orders) == exported_units
        @test getindex.(orders, "growth_cycle_count") == [0, 0]
        @test getindex.(orders, "zone_count") == [0, 0]
        @test manifest["legacy_mtg_observation_contract"]["export_level_projection"] ==
              "global_max_children_before_visibility_filter"
    end
end
