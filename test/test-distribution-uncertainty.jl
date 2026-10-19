@testmodule DistributionUncertaintySupport begin
    using AMAPSim
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "distribution_uncertainty.jl"))
    const Uncertainty = DistributionUncertainty
    const ORACLES = TOML.parsefile(joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "distribution_uncertainty", "oracles.toml",
    ))
end

@testitem "Welch ratio contrasts match independent coefficient-specific R oracles" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty, ORACLES

    @test ORACLES["schema_version"] == 1
    for oracle in ORACLES["welch"]
        report = Uncertainty.welch_ratio_tost(
            oracle["cpp"], oracle["julia"];
            iid_samples=true, independent_streams=true,
        )
        @test report["equivalent"] === oracle["equivalent"]
        for key in ("mean_cpp", "mean_julia", "point_ratio")
            @test report[key] ≈ oracle[key] rtol=5e-12 atol=1e-13
        end
        for side in ("lower_test", "upper_test")
            for key in ("contrast", "t", "df", "standard_error", "pvalue")
                @test report[side][key] ≈ oracle[side][key] rtol=5e-11 atol=5e-14
            end
        end
    end
    # The .95/1.05 contrasts have different variance weights and Welch df.
    # A shared standard error/df, or a CI of the observed ratio, fails these values.
    oracle = first(ORACLES["welch"])
    @test oracle["lower_test"]["df"] != oracle["upper_test"]["df"]
    @test oracle["lower_test"]["standard_error"] != oracle["upper_test"]["standard_error"]
end

@testitem "Welch inference is invariant to common positive scale and observation order" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty, ORACLES

    oracle = first(ORACLES["welch"])
    for factor in (1e-150, 1.0, 1e150)
        report = Uncertainty.welch_ratio_tost(
            reverse(oracle["cpp"]) .* factor,
            reverse(oracle["julia"]) .* factor;
            iid_samples=true, independent_streams=true,
        )
        @test report["point_ratio"] ≈ oracle["point_ratio"] rtol=5e-12
        @test report["equivalent"] === false
        for side in ("lower_test", "upper_test")
            for key in ("t", "df", "pvalue")
                @test report[side][key] ≈ oracle[side][key] rtol=5e-11 atol=5e-14
            end
            @test report[side]["standard_error"] ≈ oracle[side]["standard_error"] * factor rtol=5e-11
            @test report[side]["contrast"] ≈ oracle[side]["contrast"] * factor rtol=5e-11
        end
    end
end

@testitem "Empirical CDF handles ties symmetrically and DKW has known finite-N radii" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty, ORACLES

    cpp, julia = [0, 0, 1, 3], [0, 1, 1, 4]
    @test Uncertainty.empirical_cdf_distance(cpp, julia) == 0.25
    @test Uncertainty.empirical_cdf_distance(julia, cpp) == 0.25
    @test Uncertainty.empirical_cdf_distance(reverse(cpp), julia) == 0.25
    @test Uncertainty.empirical_cdf_distance(cpp .* 100, julia .* 100) == 0.25
    @test Uncertainty.empirical_cdf_distance([0, 0, 1], [0, 0, 1]) == 0.0
    @test Uncertainty.empirical_cdf_distance([1, 2], [3, 4]) == 1.0
    @test Uncertainty.empirical_cdf_distance([1, 2, 3], [0, 2, 4]) ≈ 1 / 3

    for oracle in ORACLES["dkw"]
        values = repeat([100, 101], oracle["n"] ÷ 2)
        report = Uncertainty.dkw_comparison(values, values; iid_samples=true)
        @test report["distance"] == 0.0
        @test report["epsilon_cpp"] ≈ oracle["epsilon"] rtol=5e-14
        @test report["epsilon_julia"] ≈ oracle["epsilon"] rtol=5e-14
        @test report["upper_bound"] ≈ oracle["joint_penalty"] rtol=5e-14
        @test report["lower_bound"] == 0.0
        @test report["equivalent"] === oracle["equivalent_at_distance_zero"]
    end
    disjoint = Uncertainty.dkw_comparison([1, 2], [3, 4]; iid_samples=true)
    @test disjoint["distance"] == 1.0
    @test disjoint["upper_bound"] == 1.0
    @test disjoint["equivalent"] === false
end

@testitem "Quantile bands use the left empirical inverse with honest support and tail bounds" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty, ORACLES

    oracle = ORACLES["type1"]
    for (probability, point) in zip(oracle["probabilities"], oracle["points"])
        band = Uncertainty.quantile_band(oracle["values"], probability; epsilon=0.0)
        @test band["point"] == point
        @test band["lower"] == point
        @test band["upper"] == point
        @test band["upper_unbounded"] === false
    end
    for oracle in ORACLES["bands_n100"]
        band = Uncertainty.quantile_band(collect(1:100), oracle["probability"]; epsilon=oracle["epsilon"])
        @test band["point"] == oracle["point"]
        @test band["lower"] == oracle["lower"]
        @test band["lower_support_bound"] === oracle["lower_support_bound"]
        @test band["upper_unbounded"] === oracle["upper_unbounded"]
        if !oracle["upper_unbounded"]
            @test band["upper"] == oracle["upper"]
        else
            @test get(band, "upper", nothing) === nothing
        end
    end
    # p+epsilon==1 has a finite max; crossing that boundary is unbounded.
    boundary = Uncertainty.quantile_band([1, 2, 7, 9], 0.75; epsilon=0.25)
    @test boundary["lower"] == 2
    @test boundary["upper"] == 9
    @test boundary["upper_unbounded"] === false
    beyond = Uncertainty.quantile_band([1, 2, 7, 9], 0.75; epsilon=0.250001)
    @test beyond["upper_unbounded"] === true
    support = Uncertainty.quantile_band([1, 2, 7, 9], 0.25; epsilon=0.25)
    @test support["lower"] == 0
    @test support["lower_support_bound"] === true
    @test support["upper"] == 2
    # F_n(7)=7/100 and the supplied Float64 p=.07 have the same value.
    # The left inverse is7; ceil(100p) incorrectly gives8 after multiplication.
    decimal_rank = Uncertainty.quantile_band(collect(1:100), 0.07; epsilon=0.0)
    @test decimal_rank["point"] == 7
    @test decimal_rank["lower"] == 7
    @test decimal_rank["upper"] == 7
end

@testitem "Quantile ratio bounds retain discrete uncertainty and reject zero reference denominators" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty

    # At N100,p=.5 the independently inverted bands are [36,65].
    # Identical point quantiles do not imply an equivalent population quantile.
    for factor in (1.0, 1000.0)
        values = collect(1:100) .* factor
        report = Uncertainty.quantile_ratio_comparison(values, values; probabilities=(0.5,), iid_samples=true)
        @test report["equivalent"] === false
        row = only(report["rows"])
        @test row["probability"] == 0.5
        @test row["cpp"]["lower"] == 36 * factor
        @test row["cpp"]["upper"] == 65 * factor
        @test row["band_ratio_lower"] ≈ 36 / 65
        @test row["band_ratio_upper"] ≈ 65 / 36
        @test row["equivalent"] === false
    end
    tails = Uncertainty.quantile_ratio_comparison(collect(1:100), collect(1:100); probabilities=(0.1, 0.9), iid_samples=true)
    @test tails["equivalent"] === false
    @test all(row["equivalent"] === false for row in tails["rows"])
    zeros = repeat([0, 1], 256)
    zero_reference = Uncertainty.quantile_ratio_comparison(zeros, zeros; probabilities=(0.1,), iid_samples=true)
    @test zero_reference["equivalent"] === false
    @test only(zero_reference["rows"])["cpp"]["lower"] == 0
end

@testitem "Uncertainty decisions require declared assumptions and every gate" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty

    values = repeat([100, 101], 256)
    @test Uncertainty.welch_ratio_tost(values, values)["equivalent"] === false
    @test Uncertainty.welch_ratio_tost(values, values; iid_samples=true)["equivalent"] === false
    @test Uncertainty.dkw_comparison(values, values)["equivalent"] === false
    @test Uncertainty.quantile_ratio_comparison(values, values)["equivalent"] === false
    @test Uncertainty.evaluate_metric(values, values)["equivalent"] === false
    accepted = Uncertainty.evaluate_metric(values, values; iid_samples=true, independent_streams=true)
    @test accepted["equivalent"] === true
    @test accepted["status"] == "equivalent_within_proposed_margins"

    # Positive constant samples cannot establish a deterministic population.
    constant = fill(100, 512)
    @test Uncertainty.welch_ratio_tost(constant, constant; iid_samples=true, independent_streams=true)["equivalent"] === false
    @test Uncertainty.evaluate_metric(constant, constant; iid_samples=true, independent_streams=true)["equivalent"] === false
    # Normalizing constants before a rounded mean can invent variance:
    # (.99+.99+.99)/3 differs from .99 by one ulp, although Var(fill(99,3))=0.
    # Distinct constants inside the ratio margins must remain inconclusive.
    for n in (3, 7), value in (97, 99)
        cpp_constant, julia_constant = fill(value, n), fill(100, n)
        report = Uncertainty.welch_ratio_tost(cpp_constant, julia_constant; iid_samples=true, independent_streams=true)
        @test report["equivalent"] === false
        @test report["status"] == "inconclusive_uncertainty"
        @test Uncertainty.evaluate_metric(cpp_constant, julia_constant; iid_samples=true, independent_streams=true)["equivalent"] === false
    end
    zero_reference = Uncertainty.welch_ratio_tost([0, 0, 0], [1, 2, 3]; iid_samples=true, independent_streams=true)
    @test zero_reference["equivalent"] === false
    @test get(zero_reference, "point_ratio", nothing) === nothing
    @test Uncertainty.evaluate_metric(zeros(512), zeros(512); iid_samples=true, independent_streams=true)["equivalent"] === false
    for (cpp, julia) in ((Int[], Int[]), ([1], [1]), ([1, 2], [1]))
        report = Uncertainty.welch_ratio_tost(cpp, julia; iid_samples=true, independent_streams=true)
        @test report["equivalent"] === false
        @test report["status"] == "inconclusive_uncertainty"
        aggregate = Uncertainty.evaluate_metric(cpp, julia; iid_samples=true, independent_streams=true)
        @test aggregate["equivalent"] === false
        @test aggregate["status"] == "inconclusive_uncertainty"
    end
end

@testitem "Uncertainty inputs cannot drop invalid samples or accept invalid criteria" setup=[DistributionUncertaintySupport] begin
    using .DistributionUncertaintySupport: Uncertainty

    valid = [1, 2, 3]
    for invalid in ([-1, 2, 3], [1, NaN, 3], [1, Inf, 3], Any[1, missing, 3], Any[1, true, 3], Any[1, "2", 3])
        @test_throws ArgumentError Uncertainty.welch_ratio_tost(invalid, valid)
        @test_throws ArgumentError Uncertainty.empirical_cdf_distance(valid, invalid)
        @test_throws ArgumentError Uncertainty.dkw_comparison(invalid, valid)
        @test_throws ArgumentError Uncertainty.quantile_band(invalid, 0.5; epsilon=0.1)
        @test_throws ArgumentError Uncertainty.quantile_ratio_comparison(invalid, valid)
        @test_throws ArgumentError Uncertainty.evaluate_metric(valid, invalid)
    end
    # Collapsing adjacent large integer counts into one Float64 value would
    # change CDF ties; reject values outside the exact integer range instead.
    @test_throws ArgumentError Uncertainty.empirical_cdf_distance([2^53 + 1, 2^53 + 2], valid)
    @test Uncertainty.empirical_cdf_distance([2^53 - 1, 2^53], [2^53, 2^53 - 1]) == 0.0
    # Exact Real inputs must not acquire false ties during conversion.
    rational_above_one = (10^18 + 1) // 10^18
    @test_throws ArgumentError Uncertainty.empirical_cdf_distance([rational_above_one, 2 // 1], [1 // 1, 2 // 1])
    @test Uncertainty.empirical_cdf_distance([1 // 2, 1 // 1], [0.5, 1.0]) == 0.0
    setprecision(BigFloat, 256) do
        above_one = BigFloat(1) + BigFloat(2)^(-100)
        @test_throws ArgumentError Uncertainty.empirical_cdf_distance([above_one, BigFloat(2)], [1.0, 2.0])
        @test Uncertainty.empirical_cdf_distance(BigFloat[0.5, 1.0], [0.5, 1.0]) == 0.0
    end
    for alpha in (0.0, 1.0, NaN, Inf)
        @test_throws ArgumentError Uncertainty.welch_ratio_tost(valid, valid; alpha)
        @test_throws ArgumentError Uncertainty.dkw_comparison(valid, valid; alpha)
        @test_throws ArgumentError Uncertainty.quantile_ratio_comparison(valid, valid; alpha)
    end
    @test_throws ArgumentError Uncertainty.welch_ratio_tost(valid, valid; lower=1.1, upper=0.9)
    @test_throws ArgumentError Uncertainty.welch_ratio_tost(valid, valid; lower=-1.0)
    @test_throws ArgumentError Uncertainty.dkw_comparison(valid, valid; margin=-0.1)
    @test_throws ArgumentError Uncertainty.quantile_ratio_comparison(valid, valid; lower=1.1, upper=0.9)
    for probability in (-0.1, 1.1, NaN)
        @test_throws ArgumentError Uncertainty.quantile_band(valid, probability; epsilon=0.1)
        @test_throws ArgumentError Uncertainty.quantile_ratio_comparison(valid, valid; probabilities=(probability,))
    end
    for epsilon in (-0.1, NaN, Inf)
        @test_throws ArgumentError Uncertainty.quantile_band(valid, 0.5; epsilon)
    end
end
