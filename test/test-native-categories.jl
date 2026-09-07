@testitem "Axis categories are stable user-defined botanical identities" begin
    orthotropic = AxisCategory(:orthotropic; initial_physiological_age=1)
    plagiotropic = AxisCategory("plagiotropic"; initial_physiological_age=2)
    short_shoot = AxisCategory(:short_shoot; initial_physiological_age=2)

    @test orthotropic.id === :orthotropic
    @test orthotropic.initial_physiological_age == 1
    @test plagiotropic.id === :plagiotropic
    @test plagiotropic.initial_physiological_age ==
          short_shoot.initial_physiological_age
    @test AMAPSim._validated_axis_categories((
        orthotropic,
        plagiotropic,
        short_shoot,
    )) === (orthotropic, plagiotropic, short_shoot)
    @test sprint(show, short_shoot) ==
          "AxisCategory(:short_shoot; initial_physiological_age=2)"

    user_names = AMAPSim._validated_axis_categories((
        AxisCategory(:trunk; initial_physiological_age=1),
        AxisCategory(:primary; initial_physiological_age=3),
        AxisCategory(:secondary; initial_physiological_age=3),
    ))
    @test getfield.(user_names, :id) == (:trunk, :primary, :secondary)
    @test all(category -> category isa AxisCategory, user_names)
end

@testitem "Axis category definitions reject ambiguous catalogs and ages" begin
    @test_throws ArgumentError AxisCategory(Symbol(""); initial_physiological_age=1)
    @test_throws ArgumentError AxisCategory(:invalid; initial_physiological_age=1.0)
    @test_throws ArgumentError AxisCategory(:invalid; initial_physiological_age=true)
    @test_throws DomainError AxisCategory(:invalid; initial_physiological_age=0)
    @test_throws DomainError AxisCategory(:invalid; initial_physiological_age=-1)
    @test_throws ArgumentError AMAPSim._validated_axis_categories(())
    @test_throws ArgumentError AMAPSim._validated_axis_categories((
        AxisCategory(:same; initial_physiological_age=1),
        AxisCategory(:same; initial_physiological_age=2),
    ))
    @test_throws ArgumentError AMAPSim._validated_axis_categories((
        AxisCategory(:valid; initial_physiological_age=1),
        :not_a_category,
    ))
end
