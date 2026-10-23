@testmodule NativeGeometryComparatorFixtures begin
    using AMAPSim
    include(joinpath(pkgdir(AMAPSim), "dev", "parity", "test_geometry_parity.jl"))
    const Comparator = AMAPSimGeometryParity
    const Contracts = AMAPSimGeometryParityTests
end

@testitem "Native geometry comparator and independent fixture integrity" setup=[NativeGeometryComparatorFixtures] begin
    using AMAPSim
    NativeGeometryComparatorFixtures.Contracts.run_tests()
    for (profile, organs, uniforms) in (("rauh", 195, 414), ("merisier", 105, 229))
        root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "geometry_profiles_replay", profile)
        reference = NativeGeometryComparatorFixtures.Comparator.load_reference(joinpath(root, "reference.toml"))
        @test reference["profile"] == profile
        @test reference["stage"] == 2
        @test reference["expected_data_origin"] == "native_cpp_geometry_profile_source"
        @test length(reference["organs"]) == organs
        @test reference["architecture_uniform_count"] == uniforms
        @test reference["provenance"]["architecture_prefix_byteidentical"]
        @test !reference["provenance"]["geometry_equations_changed"]
        @test !reference["provenance"]["geometry_effective_inputs_imposed"]
    end
end
