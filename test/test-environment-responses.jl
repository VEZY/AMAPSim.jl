@testitem "Environmental response experiments on a frozen coffee scene" begin
    using LinearAlgebra: norm
    include(joinpath(pkgdir(AMAPSim), "examples", "environment", "coffee.jl"))

    @testset "Directional light and irradiance have separate effects" begin
        up = [0.,0.,1.]
        east = [1.,0.,0.]
        sectors = [east, -east]
        respond(weights; kwargs...) = ER.turn(up, sectors, weights;
            sensitivity=0.5, max_turn=0.2, kwargs...)
        @test respond([0.,0.]) == up
        @test respond([2.,2.]) == up
        @test respond([4.,1.]) ≈ respond([40.,10.])
        # A supplied first moment must preserve concentration and darkness.
        turn(v) = ER.turn(up, v; sensitivity=0.5, max_turn=0.2)
        @test turn(zeros(3)) == up
        @test turn(ER.light_vector(sectors, [1.01, 1.])) ≈ respond([1.01, 1.])
        @test_throws ArgumentError turn([1.1, 0., 0.])
        @test_throws ArgumentError turn([NaN, 0., 0.])
        @test respond([4.,1.])[1] ≈ -respond([1.,4.])[1]
        @test acos(respond([1.,0.])[3]) ≈ 0.2
        @test 0 < respond([1.01,1.])[1] < 0.01
        @test norm(respond([3.,1.])) ≈ 1
        @test respond([0.,0.]; target=east, restoring=0.1)[1] > 0
        @test respond([0.,0.]; previous_turn=east, straightening=0.1)[1] < 0
        @test 0 == ER.vigor(0, 10) < ER.vigor(1, 10) < ER.vigor(10, 10) == 0.5
        @test ER.shoot_response(0) == (vigor=0., factor=0.25)
        @test ER.shoot_response(100) == (vigor=0.5, factor=0.625)
        @test ER.shoot_response(400) == ER.shoot_response(800) == (vigor=1., factor=1.)
        @test ER.shoot_response(100; residual=1).factor == 1.
        @test_throws DomainError ER.shoot_response(-1)
        @test_throws DomainError ER.shoot_response(100; reference_par=0)
        @test_throws DomainError ER.shoot_response(100; half_saturation=Inf)
        @test_throws DomainError ER.shoot_response(100; residual=0)
        @test_throws DomainError respond([-1.,1.])
        @test_throws DimensionMismatch respond([1.])
    end

    @testset "Two crowns observe the same scene" begin
        stem = (plant=1, base=[0.,0.,0.], tip=[0.,0.,1.], radius=0.01)
        bud = (plant=2, point=[0.02,0.,0.5], state=:active, waits=0)
        # Both endpoints lie outside the threshold. Only the segment intersects.
        @test ER.clearance(bud.point, stem) ≈ 0.01
        shifted = merge(stem, (plant=2, base=[0.02,0.,0.], tip=[0.02,0.,1.]))
        stems = [stem, shifted]
        buds = [bud, merge(bud, (plant=1, point=[0.,0.,0.5]))]
        step(b, s) = ER.compete(b, s; gap=0.015, max_wait=2)
        waiting = step(buds, stems)
        @test all(b -> b.state === :waiting, waiting)
        @test reverse(step(reverse(buds), reverse(stems))) == waiting
        @test step(waiting, []) == buds
        @test step([bud], [shifted]) == [bud]
        dead = step(waiting, stems)
        @test all(b -> b.state === :dead, dead)
        @test step(dead, []) == dead
    end

    @testset "Reversible deflection and accumulated exposure" begin
        up = [0.,0.,1.]
        force = ER.drag([2.,0.,0.], 0.01; density=1.2)
        @test force ≈ [0.024,0,0]
        beam(f, d=0.01) = ER.bend(f, up, 0.2, d, 1.e9)
        bent = beam(force)
        @test bent.displacement[1] > 0 && bent.strain > 0
        @test beam(-force).displacement ≈ -bent.displacement
        @test beam(force, 0.02).displacement ≈ bent.displacement / 16
        @test iszero(beam(zeros(3)).displacement)
        @test iszero(beam(up).strain)
        @test_throws DomainError beam(10000 * force)
        response(m, s) = ER.acclimate(m, s; retention=0.8, scale=1e-4, axial=0.2, radial=0.3)
        once = response(0, bent.strain)
        twice = response(once.memory, bent.strain)
        @test twice.elongation < once.elongation < 1
        @test twice.thickening > once.thickening > 1
        @test 0 < response(twice.memory, 0).memory < twice.memory
    end

    @testset "Generated Rubi canopy" begin
        scene = coffee_snapshot()
        before = geometry_table(scene.tree)
        result = experiment(scene)
        @test result.leaves > 0 && result.stems > 0
        @test result.turn_degrees[1] < 0 == result.turn_degrees[2] < result.turn_degrees[3]
        @test result.competition == (:waiting, :active, :dead)
        calm, slow, fast, reversed = result.winds
        @test iszero(calm.force) && iszero(calm.moment)
        @test norm(slow.force) > 0 && norm(slow.moment) > 0
        @test fast.force ≈ 4 * slow.force
        @test fast.moment ≈ 4 * slow.moment
        @test reversed.moment ≈ -slow.moment
        @test isequal(geometry_table(scene.tree), before)
    end
end

@testitem "Cohort, cut and conducting ring experiments" begin
    include(joinpath(pkgdir(AMAPSim), "examples", "environment", "coffee.jl"))
    path = joinpath(pkgdir(AMAPSim), "examples", "coffee", "input", "coffee_demo.fpa")
    tree() = generate_plant(path; stage=0, seed=2026, product_symbols=Dict(3 => :Leaf))
    first_plant, later_plant = tree(), tree()
    @test isnothing(cohort!(later_plant, 1, 2))
    @test isempty(event_table(later_plant))
    early = cohort!(first_plant, 1, 0)
    @test !isempty(early)
    @test isempty(cohort!(later_plant, 2, 2))
    @test isequal(early, cohort!(later_plant, 3, 2))
    @test isequal(event_table(first_plant), event_table(later_plant))

    # Shorten only the declared calculation horizon, in memory. An older
    # calendar date at the same local age must not trigger the warning.
    lines = readlines(path)
    lines[3] = "1"
    parameters = read_parameters(IOBuffer(join(lines, "\n")))
    @test parameters.initialization.maximum_age == 1
    short = generate_plant(parameters; stage=0, seed=2026, product_symbols=Dict(3 => :Leaf))
    @test_logs cohort!(short, 101, 100)
    @test_logs (:warn, r"Cohort age exceeds") cohort!(short, 102, 100)
    @test length(event_table(short)) > length(event_table(first_plant))

    vertical = (base=zeros(3), tip=[0.,0.,1.])
    diagonal = (base=vertical.tip, tip=[1.,0.,2.])
    cuts(date, height) = cut_points([vertical,diagonal]; date, treatment=3, height)
    @test isempty(cuts(2, 1.5))
    @test cuts(3, 1.5) == [[0.5,0.,1.5]]
    @test cuts(3, 1.0) == [vertical.tip]
    @test isempty(cuts(3, 2.5))

    @test conducting_area([0.01,0.02,0.03], 2) ≈ π * (0.03^2 - 0.01^2)
    @test conducting_area([0.01,0.02,0.03], 3) ≈ π * 0.03^2
    @test conducting_area([0.01,0.02,0.02], 1) == 0
    @test_throws ArgumentError conducting_area([0.02,0.01], 1)
end
