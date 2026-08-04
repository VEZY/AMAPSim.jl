@testitem "Package quality checks" begin
    using Aqua

    Aqua.test_all(
        AMAPSim;
        stale_deps=(;
            ignore=[
                :MultiScaleTreeGraph,
                :PlantGeom,
                :PlantSimEngine,
                :TOML,
                :Tables,
            ],
        ),
    )
end
