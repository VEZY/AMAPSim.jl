module CalibrationSamples
using Statistics

"""Give each plant the same mass, then give each organ the same mass within its plant.
Values with no eligible organ must be counted separately by the caller."""
function plant_distribution(groups; probabilities=(.1,.5,.9))
    samples = collect(groups)
    isempty(samples) && throw(ArgumentError("no plants"))
    all(g -> !isempty(g) && all(isfinite,g),samples) ||
        throw(ArgumentError("plants require finite, nonempty observations"))
    all(x -> isfinite(x) && 0 <= x <= 1,probabilities) || throw(ArgumentError("bad quantile"))
    μ = mean(mean(g) for g in samples)
    variance = mean(mean(abs2(v-μ) for v in g) for g in samples)
    within = mean(var(g;corrected=false) for g in samples)
    between = var(mean.(samples);corrected=false)
    mass = sort([(Float64(x),1.0/length(g)/length(samples)) for g in samples for x in g])
    cumulative = cumsum(last.(mass))
    q = [mass[clamp(searchsortedfirst(cumulative,p-32eps()),1,length(mass))][1] for p in probabilities]
    (;plants=length(samples),organs=length(mass),center=μ,dispersion=sqrt(variance),
      within=sqrt(within),between=sqrt(between),quantiles=q)
end

"""Assert that an individual (or cluster) belongs to one named partition only."""
function check_partitions(groups...)
    seen=Set()
    for part in groups
        ids=Set(part)
        isempty(ids) && throw(ArgumentError("empty partition"))
        isdisjoint(seen,ids) || throw(ArgumentError("a group appears in multiple partitions"))
        union!(seen,ids)
    end
    return length(seen)
end
end
