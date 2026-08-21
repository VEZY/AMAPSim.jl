@testitem "Standard sampling validates and preserves deterministic RNG branches" begin
    using AMAPSim.Modeling
    using Random: rand
    using StableRNGs: StableRNG

    function next_after(f)
        rng = StableRNG(31)
        f(rng)
        return rand(rng)
    end

    baseline = rand(StableRNG(31))
    @test next_after(rng -> sample_bernoulli(rng, 0.0)) == baseline
    @test next_after(rng -> sample_bernoulli(rng, 1.0)) == baseline
    @test next_after(rng -> sample_binomial(rng, 0, 0.4)) == baseline
    @test next_after(rng -> sample_binomial(rng, 8, 0.0)) == baseline
    @test next_after(rng -> sample_binomial(rng, 8, 1.0)) == baseline
    @test next_after(rng -> sample_negative_binomial(rng, 0, 0.4)) == baseline
    @test next_after(rng -> sample_negative_binomial(rng, 8, 1.0)) == baseline
    @test next_after(rng -> sample_categorical(rng, [0.0, 2.0, 0.0])) == baseline

    @test sample_bernoulli(StableRNG(1), 0) === false
    @test sample_bernoulli(StableRNG(1), 1) === true
    @test sample_binomial(StableRNG(1), 8, 1) == 8
    @test sample_negative_binomial(StableRNG(1), 8, 1) == 0
    @test sample_negative_binomial(StableRNG(1), 2.5, 1) == 0
    @test sample_categorical(StableRNG(1), [0, 2, 0]) == 2

    @test_throws DomainError sample_bernoulli(StableRNG(1), -0.1)
    @test_throws DomainError sample_bernoulli(StableRNG(1), 1.1)
    @test_throws ArgumentError sample_bernoulli(StableRNG(1), Inf)
    @test_throws DomainError sample_binomial(StableRNG(1), -1, 0.5)
    @test_throws DomainError sample_negative_binomial(StableRNG(1), 2, 0.0)
    @test_throws ArgumentError sample_negative_binomial(StableRNG(1), NaN, 0.5)
    @test_throws ArgumentError sample_categorical(StableRNG(1), Float64[])
    @test_throws DomainError sample_categorical(StableRNG(1), [1.0, -1.0])
    @test_throws DomainError sample_categorical(StableRNG(1), [0.0, 0.0])
    @test_throws ArgumentError sample_categorical(StableRNG(1), [1.0, NaN])
end

@testitem "Standard sampling has the expected distribution properties" begin
    using AMAPSim.Modeling
    using StableRNGs: StableRNG

    sample_count = 20_000

    rng = StableRNG(101)
    bernoulli_probability = 0.27
    bernoulli_mean = sum(
        sample_bernoulli(rng, bernoulli_probability) for _ in 1:sample_count
    ) / sample_count
    bernoulli_se = sqrt(
        bernoulli_probability * (1 - bernoulli_probability) / sample_count,
    )
    @test abs(bernoulli_mean - bernoulli_probability) <= 6 * bernoulli_se

    rng = StableRNG(102)
    trials = 12
    binomial_probability = 0.35
    binomial_mean = sum(
        sample_binomial(rng, trials, binomial_probability) for _ in 1:sample_count
    ) / sample_count
    binomial_expected = trials * binomial_probability
    binomial_se = sqrt(
        trials * binomial_probability * (1 - binomial_probability) / sample_count,
    )
    @test abs(binomial_mean - binomial_expected) <= 6 * binomial_se

    rng = StableRNG(103)
    successes = 5
    success_probability = 0.4
    negative_binomial_mean = sum(
        sample_negative_binomial(rng, successes, success_probability) for
        _ in 1:sample_count
    ) / sample_count
    negative_binomial_expected = successes * (1 - success_probability) /
                                 success_probability
    negative_binomial_se = sqrt(
        successes * (1 - success_probability) /
        success_probability^2 / sample_count,
    )
    @test abs(negative_binomial_mean - negative_binomial_expected) <=
          6 * negative_binomial_se

    rng = StableRNG(104)
    categorical_probabilities = [0.1, 0.3, 0.6]
    counts = zeros(Int, length(categorical_probabilities))
    for _ in 1:sample_count
        counts[sample_categorical(rng, categorical_probabilities)] += 1
    end
    for index in eachindex(counts)
        observed = counts[index] / sample_count
        expected = categorical_probabilities[index]
        standard_error = sqrt(expected * (1 - expected) / sample_count)
        @test abs(observed - expected) <= 6 * standard_error
    end
end
