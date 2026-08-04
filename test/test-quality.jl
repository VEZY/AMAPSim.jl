@testitem "Package quality checks" begin
    using Aqua

    Aqua.test_all(
        AMAPSim;
        stale_deps=(;
            ignore=[
                :PlantSimEngine,
                :TOML,
                :Tables,
            ],
        ),
    )
end
