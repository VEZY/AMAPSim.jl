"""Offline uncertainty calculations for the prospective PAR-3 study.

No model, random stream or process is started. Statistical conclusions are
conditional on the explicitly supplied sampling assumptions and margins.
"""
module DistributionUncertainty

using Distributions: TDist, cdf, ccdf

export welch_ratio_tost, empirical_cdf_distance, dkw_comparison,
       quantile_band, quantile_ratio_comparison, evaluate_metric

check(condition, message) = condition || throw(ArgumentError(message))

function sample(values, label)
    check(values isa AbstractVector || values isa Tuple, "$label must be a vector or tuple")
    result = Float64[]
    for value in values
        check(value isa Real && !(value isa Bool) && isfinite(value) && value >= 0,
              "$label requires finite nonnegative real observations, without missing values")
        check(!(value isa Integer) || value <= 2^53, "$label integer exceeds exact Float64 range")
        converted = Float64(value)
        check(isfinite(converted), "$label observation overflows Float64")
        check(converted == value, "$label observation is not exactly representable as Float64")
        push!(result, converted)
    end
    return result
end

function configuration(alpha, lower=nothing, upper=nothing)
    check(alpha isa Real && !(alpha isa Bool) && isfinite(alpha) && 0 < alpha < 0.5,
          "alpha must lie strictly between zero and one half")
    if lower !== nothing || upper !== nothing
        check(lower isa Real && !(lower isa Bool) && isfinite(lower) &&
              upper isa Real && !(upper isa Bool) && isfinite(upper) && 0 < lower < upper,
              "ratio bounds must be finite, positive and strictly ordered")
    end
    return nothing
end

function report_base(cpp, julia)
    return Dict{String,Any}(
        "equivalent" => false, "status" => "inconclusive_uncertainty",
        "n_cpp" => length(cpp), "n_julia" => length(julia),
    )
end

function moments(values, scale)
    # Summing repeated normalized values can round the mean away from that
    # value. Preserve exactly zero variance for truly constant observations.
    all(==(first(values)), values) && return first(values) / scale, 0.0
    normalized = values ./ scale
    mean = sum(normalized) / length(normalized)
    variance = sum(x -> abs2(x - mean), normalized) / (length(normalized) - 1)
    return mean, variance
end

function welch_contrast(mc, vc, nc, mj, vj, nj, coefficient, scale; alpha)
    # Normalize before squaring. Ratio contrasts have different variances
    # and degrees of freedom at the lower and upper coefficients.
    sj, sc = sqrt(vj / nj), coefficient * sqrt(vc / nc)
    se = hypot(sj, sc)
    result = Dict{String,Any}("coefficient" => coefficient, "scale" => scale,
                            "normalized_standard_error" => se)
    if se == 0 || !isfinite(se)
        result["usable"] = false
        return result
    end
    weight_j, weight_c = abs2(sj / se), abs2(sc / se)
    df = 1 / (abs2(weight_j) / (nj - 1) + abs2(weight_c) / (nc - 1))
    contrast = mj - coefficient * mc
    t = contrast / se
    result["usable"] = isfinite(df) && df > 0 && isfinite(t)
    result["normalized_contrast"] = contrast
    result["df"] = df
    result["t"] = t
    isfinite(se * scale) && (result["standard_error"] = se * scale)
    isfinite(contrast * scale) && (result["contrast"] = contrast * scale)
    if result["usable"]
        result["p_greater"] = ccdf(TDist(df), t)
        result["p_less"] = cdf(TDist(df), t)
    end
    return result
end

"""Coefficient-specific independent Welch TOST for a ratio of population means.

Tests mean(Julia)-lower*mean(C++) > 0 and
mean(Julia)-upper*mean(C++) < 0. This is an approximate Welch inference,
not a confidence interval formed by dividing two sample-mean intervals.
"""
function welch_ratio_tost(cpp, julia; lower=0.95, upper=1.05, alpha=0.05,
                          iid_samples=false, independent_streams=false)
    configuration(alpha, lower, upper)
    check(iid_samples isa Bool && independent_streams isa Bool, "sampling declarations must be Boolean")
    x, y = sample(cpp, "C++"), sample(julia, "Julia")
    result = report_base(x, y)
    result["method"] = "coefficient_specific_welch_tost"
    result["iid_samples"] = iid_samples
    result["independent_streams"] = independent_streams
    result["alpha"] = alpha
    if min(length(x), length(y)) < 2
        result["reason"] = "insufficient_samples"
        return result
    end
    scale = max(maximum(x), maximum(y))
    scale == 0 && (scale = 1.0)
    mc, vc = moments(x, scale)
    mj, vj = moments(y, scale)
    result["mean_cpp"], result["mean_julia"] = mc * scale, mj * scale
    if mc <= 0
        result["reason"] = "nonpositive_reference_mean"
        return result
    end
    ratio = mj / mc
    result["point_ratio"] = ratio
    result["point_outside_margin"] = !(lower <= ratio <= upper)
    lower_test = welch_contrast(mc, vc, length(x), mj, vj, length(y), lower, scale; alpha)
    upper_test = welch_contrast(mc, vc, length(x), mj, vj, length(y), upper, scale; alpha)
    result["lower_test"], result["upper_test"] = lower_test, upper_test
    if !(lower_test["usable"] && upper_test["usable"])
        result["reason"] = "zero_standard_error_or_numerical_limit"
        return result
    end
    lower_test["pvalue"] = lower_test["p_greater"]
    upper_test["pvalue"] = upper_test["p_less"]
    numerical = lower_test["pvalue"] <= alpha && upper_test["pvalue"] <= alpha
    result["conditional_criteria_satisfied"] = numerical
    if !(iid_samples && independent_streams)
        result["reason"] = "unconfirmed_sampling_assumptions"
    elseif numerical
        result["equivalent"] = true
        result["status"] = "equivalent_within_proposed_margins"
    elseif result["point_outside_margin"]
        result["status"] = "outside_point_margin"
    end
    return result
end

"""Exact empirical sup-CDF distance, advancing all ties together."""
function empirical_cdf_distance(cpp, julia)
    x, y = sort!(sample(cpp, "C++")), sort!(sample(julia, "Julia"))
    check(!isempty(x) && !isempty(y), "empirical CDFs require nonempty samples")
    i, j, distance = 1, 1, 0.0
    while i <= length(x) || j <= length(y)
        value = min(i <= length(x) ? x[i] : Inf, j <= length(y) ? y[j] : Inf)
        while i <= length(x) && x[i] <= value
            i += 1
        end
        while j <= length(y) && y[j] <= value
            j += 1
        end
        distance = max(distance, abs((i - 1) / length(x) - (j - 1) / length(y)))
    end
    return distance
end

radius(n, alpha) = sqrt((log(4.0) - log(alpha)) / (2n))

"""Two marginal one-sample DKW bands, combined by a union bound.

No independence between engines is needed for the union bound. Each engine's
sampling units must still be iid. Bounds are per metric, not simultaneous
coverage across every metric and profile in the study.
"""
function dkw_comparison(cpp, julia; alpha=0.05, margin=0.2, iid_samples=false)
    configuration(alpha)
    check(margin isa Real && !(margin isa Bool) && isfinite(margin) && 0 <= margin <= 1,
          "CDF margin must lie between zero and one")
    check(iid_samples isa Bool, "iid_samples must be Boolean")
    x, y = sample(cpp, "C++"), sample(julia, "Julia")
    result = report_base(x, y)
    result["method"] = "marginal_dkw_union_bound"
    result["iid_samples"], result["alpha"] = iid_samples, alpha
    if min(length(x), length(y)) < 2
        result["reason"] = "insufficient_samples"
        return result
    end
    distance = empirical_cdf_distance(x, y)
    ec, ej = radius(length(x), alpha), radius(length(y), alpha)
    result["distance"] = distance
    result["epsilon_cpp"], result["epsilon_julia"] = ec, ej
    result["upper_bound"], result["lower_bound"] = min(1.0, distance + ec + ej), max(0.0, distance - ec - ej)
    result["margin"] = margin
    result["point_outside_margin"] = distance > margin
    result["conditional_criteria_satisfied"] = result["upper_bound"] <= margin
    if !iid_samples
        result["reason"] = "unconfirmed_sampling_assumptions"
    elseif result["conditional_criteria_satisfied"]
        result["equivalent"] = true
        result["status"] = "equivalent_within_proposed_margins"
    elseif result["point_outside_margin"]
        result["status"] = "outside_point_margin"
    end
    return result
end

function inverse_ecdf(sorted, probability)
    # Compare i/n directly to p: ceil(n*p) can select the next order statistic
    # solely because a product such as 100*0.07 rounds above seven.
    lo, hi = 1, length(sorted)
    while lo < hi
        mid = lo + (hi - lo) ÷ 2
        if mid / length(sorted) >= probability
            hi = mid
        else
            lo = mid + 1
        end
    end
    return sorted[lo]
end

"""Invert a DKW CDF band using the left empirical inverse (type 1).

The nonnegative support gives lower=0 when p-epsilon<=0. A tail beyond
p+epsilon>1 has no finite upper bound: the upper key is deliberately absent.
At p+epsilon==1, the maximum observed value is the finite bound.
"""
function quantile_band(values, probability; epsilon)
    sorted = sort!(sample(values, "quantile"))
    check(!isempty(sorted), "quantile requires nonempty observations")
    check(probability isa Real && !(probability isa Bool) && isfinite(probability) && 0 < probability <= 1,
          "quantile probability must lie in (0,1]")
    check(epsilon isa Real && !(epsilon isa Bool) && isfinite(epsilon) && epsilon >= 0,
          "epsilon must be finite and nonnegative")
    low, high = probability - epsilon, probability + epsilon
    result = Dict{String,Any}(
        "probability" => probability, "epsilon" => epsilon,
        "point" => inverse_ecdf(sorted, probability),
        "lower" => low <= 0 ? 0.0 : inverse_ecdf(sorted, low),
        "lower_support_bound" => low <= 0, "upper_unbounded" => high > 1,
    )
    high <= 1 && (result["upper"] = inverse_ecdf(sorted, high))
    return result
end

function quantile_ratio_comparison(cpp, julia; probabilities=(0.1, 0.5, 0.9),
                                    lower=0.9, upper=1.1, alpha=0.05, iid_samples=false)
    configuration(alpha, lower, upper)
    check(iid_samples isa Bool, "iid_samples must be Boolean")
    check(probabilities isa AbstractVector || probabilities isa Tuple, "probabilities must be a vector or tuple")
    check(!isempty(probabilities) && all(p -> p isa Real && !(p isa Bool) && isfinite(p) && 0 < p < 1, probabilities),
          "probabilities must be nonempty and lie strictly in (0,1)")
    check(length(unique(probabilities)) == length(probabilities), "duplicate probabilities")
    x, y = sample(cpp, "C++"), sample(julia, "Julia")
    result = report_base(x, y)
    result["method"] = "dkw_type1_quantile_ratio_bands"
    result["iid_samples"], result["alpha"] = iid_samples, alpha
    result["rows"] = Dict{String,Any}[]
    if min(length(x), length(y)) < 2
        result["reason"] = "insufficient_samples"
        return result
    end
    for probability in probabilities
        cb = quantile_band(x, probability; epsilon=radius(length(x), alpha))
        jb = quantile_band(y, probability; epsilon=radius(length(y), alpha))
        row = Dict{String,Any}("probability" => probability, "cpp" => cb, "julia" => jb,
                               "equivalent" => false, "status" => "inconclusive_uncertainty")
        if cb["point"] > 0
            row["point_ratio"] = jb["point"] / cb["point"]
            row["point_outside_margin"] = !(lower <= row["point_ratio"] <= upper)
        end
        if cb["upper_unbounded"] || jb["upper_unbounded"] || cb["lower"] <= 0
            row["reason"] = "unbounded_or_nonpositive_reference_band"
        else
            row["band_ratio_lower"] = jb["lower"] / cb["upper"]
            row["band_ratio_upper"] = jb["upper"] / cb["lower"]
            numerical = lower <= row["band_ratio_lower"] <= row["band_ratio_upper"] <= upper
            row["conditional_criteria_satisfied"] = numerical
            if !iid_samples
                row["reason"] = "unconfirmed_sampling_assumptions"
            elseif numerical
                row["equivalent"] = true
                row["status"] = "equivalent_within_proposed_margins"
            elseif get(row, "point_outside_margin", false)
                row["status"] = "outside_point_margin"
            end
        end
        push!(result["rows"], row)
    end
    result["equivalent"] = all(row["equivalent"] for row in result["rows"])
    result["point_outside_margin"] = any(get(row, "point_outside_margin", false) for row in result["rows"])
    if result["equivalent"]
        result["status"] = "equivalent_within_proposed_margins"
    elseif any(row["status"] == "outside_point_margin" for row in result["rows"])
        result["status"] = "outside_point_margin"
    end
    return result
end

"""Combine all prespecified mean, CDF and quantile gates without fitting.

An equivalence result is conditional on the supplied assumptions and margins.
It does not approve a study, open its holdout, or establish biological parity.
"""
function evaluate_metric(cpp, julia; alpha=0.05, mean_ratio_bounds=(0.95, 1.05),
                         cdf_margin=0.2, quantile_ratio_bounds=(0.9, 1.1),
                         probabilities=(0.1, 0.5, 0.9), iid_samples=false, independent_streams=false)
    check((mean_ratio_bounds isa AbstractVector || mean_ratio_bounds isa Tuple) &&
          (quantile_ratio_bounds isa AbstractVector || quantile_ratio_bounds isa Tuple) &&
          length(mean_ratio_bounds) == 2 && length(quantile_ratio_bounds) == 2,
          "two ratio bounds are required")
    mean = welch_ratio_tost(cpp, julia; lower=mean_ratio_bounds[1], upper=mean_ratio_bounds[2],
                           alpha, iid_samples, independent_streams)
    cdf_result = dkw_comparison(cpp, julia; alpha, margin=cdf_margin, iid_samples)
    quantiles = quantile_ratio_comparison(cpp, julia; lower=quantile_ratio_bounds[1],
        upper=quantile_ratio_bounds[2], probabilities, alpha, iid_samples)
    gates = (mean, cdf_result, quantiles)
    equivalent = all(gate["equivalent"] for gate in gates)
    status = equivalent ? "equivalent_within_proposed_margins" :
             any(gate["status"] == "outside_point_margin" for gate in gates) ?
             "outside_point_margin" : "inconclusive_uncertainty"
    return Dict{String,Any}(
        "schema_version" => 1, "status" => status, "equivalent" => equivalent,
        "mean" => mean, "cdf" => cdf_result, "quantiles" => quantiles,
        "scope" => "conditional per-metric engineering equivalence; no biological or study approval",
    )
end

end # module
