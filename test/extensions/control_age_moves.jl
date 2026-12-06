using AMAPSim, Test

@testset "Merisier control age moves" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim),"test/fixtures/native_originals/merisier")
    original = ext._axis_import_cfg(ext.AxisDraft(read(path*".fpa"),"merisier.fpa"),read(path*".cfg"))
    jump(d) = ext._lateral_parameter(d,1,1,:delayed_type_1_minimum_jump)
    slice(d,a) = jump(d).curves[only(findall(==(a),jump(d).source_physiological_ages))]
    moved = ext._move_control_ages(original,60,60,13)
    @test 60 ∉ jump(moved).source_physiological_ages
    @test slice(moved,73).source_positions == [1,6,35]
    @test slice(moved,73).source_values == [414,418,418]
    @test slice(moved,73).interpolation == slice(original,73).interpolation
    @test slice(original,60).source_positions == [1,35]
    collision = ext._move_control_ages(original,201,201,104)
    prob(d) = ext._lateral_parameter(d,1,0,:axillary_probability)
    @test prob(collision).source_values[only(findall(==(305),prob(collision).source_positions))] ==
          prob(original).source_values[only(findall(==(201),prob(original).source_positions))]
    for (lo,hi,delta) in ((73,74,1),(73,74,-1))
        shifted = ext._move_control_ages(original,lo,hi,delta)
        @test slice(shifted,73+delta).source_values == [418,418]
        @test slice(shifted,74+delta).source_values == [418]
        @test shifted.parameters.legacy[5].source_value == original.parameters.legacy[5].source_value
        reopened = ext.AxisDraft(copy(shifted.bytes),"shifted.fpa")
        @test jump(reopened).source_physiological_ages == jump(shifted).source_physiological_ages
    end
    retargeted = ext._move_control_ages(original,414,414,2)
    @test slice(retargeted,60).source_values == [416,418]
    for i in (11,43,82)
        @test retargeted.parameters.legacy[i].provenance.raw_line == original.parameters.legacy[i].provenance.raw_line
    end
    @test_throws ArgumentError ext._move_control_ages(original,1,3,-1)
end
