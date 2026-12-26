module RubiGroupedTests

using Test
include("grouped.jl")
using .RubiGrouped: RubiDiameters

@testset "Rubi grouped diameters" begin
    x, y, w = RubiGrouped.read_groups(RubiGrouped.EXAMPLE)
    @test length(x) == 20
    @test sum(w) == 237
    fit = RubiGrouped.fit()
    @test fit.proportional.coefficient ≈ 4.07965 atol=5e-6
    @test fit.proportional.exponent == 1
    @test fit.proportional.group_rmse_mm ≈ 0.71567 atol=5e-6
    @test fit.section.coefficient ≈ 10.64633 atol=5e-6
    @test fit.section.exponent ≈ 0.51655 atol=5e-6
    @test fit.section.group_rmse_mm ≈ 0.16841 atol=5e-6
    @test fit.floor.coefficient ≈ 3.62678 atol=5e-6
    @test fit.floor.exponent ≈ 0.22239 atol=5e-6
    @test fit.floor.group_rmse_mm ≈ 0.17233 atol=5e-6

    # Uniformly rescaling the weights cannot change the fitted curve.
    for factor in (1e-250, 1e250)
        p = RubiDiameters.fit(:section, x, y, factor .* w)
        @test p ≈ [fit.section.coefficient, fit.section.exponent] rtol=1e-6
    end
    for factor in (1e-8, 1e8), law in (:proportional, :section, :floor)
        p = RubiDiameters.fit(law, factor .* x, y, w)
        predicted = RubiDiameters.predict.(law, factor .* x, Ref(p))
        @test sqrt(sum(w .* (predicted .- y).^2) / sum(w)) ≈ fit[law].group_rmse_mm
    end
    @test_throws ArgumentError RubiDiameters.fit(:section, x, y, zeros(length(w)))
    @test_throws ArgumentError RubiDiameters.fit(:section, x, -y, w)
    @test_throws DimensionMismatch RubiDiameters.fit(:section, x, y[2:end], w)

    # Recover known coefficients for the free-intercept fits used in validation.
    for (law, p) in ((:linear, [2.4, 3.1]), (:power, [1.2, 11.0, 0.48]))
        measured = RubiDiameters.predict.(law, x, Ref(p))
        @test RubiDiameters.fit(law, x, measured, w) ≈ p rtol=1e-6
    end
    @test RubiDiameters.predict(:floor, 0, [3.5, 0.25]) == 1.45
    @test RubiDiameters.predict(:gallery, 0, []) == 4.5
    @test RubiDiameters.predict(:term, 0, []) == 0

    mktempdir() do directory
        file = joinpath(directory, "custom.csv")
        header = "branches,mean_area_cm2,mean_diameter_mm\n"
        write(file, header * "3,100,3\n2,200,4\n1,400,5\n")
        @test isfinite(RubiGrouped.fit(file).section.coefficient)
        for invalid in ("", "1,3,2\n1,3,4\n", "0,60,2\n1,90,3\n",
                        "1,3,NaN\n2,15,3\n", "1,2\n", "1,3,2\n1,Inf,4\n")
            write(file, header * invalid)
            @test_throws ArgumentError RubiGrouped.fit(file)
        end
        write(file, "area,diameter,count\n")
        @test_throws ArgumentError RubiGrouped.fit(file)
    end
end

end
