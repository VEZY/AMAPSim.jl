@testitem "Package quality checks" begin
    using Aqua

    Aqua.test_all(
        AMAPSim;
        stale_deps=(;
            ignore=[
                :DataStructures,
                :Distributions,
                :MultiScaleTreeGraph,
                :PlantGeom,
                :PlantSimEngine,
                :Random,
                :TOML,
                :Tables,
            ],
        ),
    )
end
