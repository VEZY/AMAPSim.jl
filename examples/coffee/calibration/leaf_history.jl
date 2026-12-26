# At S3 both potential leaves are recorded, even where one or both have
# zero area. Each row represents a pair on a single measured metamer.
struct _LeafSite
    tree::Int
    branch::Int       # supporting primary, or zero on the stem
    order::Int
    rank::Int
    apex::Int
    time::Float64
    age::Float64
    mature::Float64
    mature2::Float64
    positive::Int
    area::Float64
    weight::Float64
end

function _leaf_profiles(sim)
    @assert length(sim) == 12_512 && count(r -> r.area > 0, sim) == 12_290
    @assert Set(r.seed for r in sim) == Set(2026:2045)
    @assert allunique((r.seed, r.axis, r.rank, r.slot) for r in sim)
    groups = Dict{NTuple{3,Int},Vector{eltype(sim)}}()
    for r in sim
        @assert 0 <= r.time <= 3 + 1e-8 && r.area >= 0
        r.area > 0 || continue
        push!(get!(groups, (r.order, r.size, r.rank), eltype(sim)[]), r)
    end
    # The quadratic blade allometry needs E[length²], not E[length]².
    moments = Dict(key => (Statistics.mean(r -> r.time, rows),
                           Statistics.mean(r -> r.offset, rows),
                           Statistics.mean(r -> r.mature, rows),
                           Statistics.mean(r -> r.mature^2, rows))
                   for (key, rows) in groups)
    return moments
end

# Interpolate at equivalent relative ranks on the nearest simulated size.
# Prefer the longer axis in a tie, and hold the profile flat at its ends.
function _leaf_trajectory(profiles, order, n)
    sizes = unique(k[2] for k in keys(profiles) if k[1] == order)
    m = argmin(size -> (abs(size - n), -size), sizes)
    return map(1:n) do rank
        x = clamp(rank * m / n, 1, m)
        a, b = floor(Int, x), ceil(Int, x)
        left, right = profiles[order, m, a], profiles[order, m, b]
        return left .+ (x - a) .* (right .- left)
    end
end

function _leaf_sites(axes, primary, census, sim, records)
    profiles = _leaf_profiles(sim)
    trees = Dict(c.id => i for (i, c) in enumerate(census))
    sites = _LeafSite[]
    record = Dict((r.tree, r.axis, r.rank) => r for r in records)
    @assert length(record) == length(records) == 3190
    @assert length(trees) == length(census) == 10
    # In the OPFs, the prefix of 9NE-1B*_123 identifies the primary 9NE
    # and the first digits of the suffix give the insertion rank (1).
    name(a) = first(split(a.axe, '_'))
    key(a) = (a.plante, name(a))
    index = Dict(key(a) => i for (i, a) in enumerate(axes))
    branches = Dict(key(a) => i for (i, a) in enumerate(primary))
    @assert length(index) == length(axes)
    times = Dict{Tuple{Int,Int},Float64}()
    parent = zeros(Int, length(axes))
    area = zeros(length(axes))
    for order in 0:2, (i, a) in enumerate(axes)
        a.ordre == order || continue
        tree = trees[a.plante]
        n = a.metameres
        profile = _leaf_trajectory(profiles, order, n)
        ratio, branch = 1.0, 0
        if order > 0
            parts = split(name(a), '-')
            bearer = order == 1 ? "trunk" : first(parts)
            parent[i] = index[a.plante, bearer]
            @assert axes[parent[i]].ordre == order - 1
            branch = branches[a.plante, first(parts)]
            insertion = parse(Int, match(r"^\d+", last(parts)).match)
            earliest = times[parent[i], insertion]
            # Compress the timeline only if it starts before the bearer.
            ratio = min(1.0, (3 - earliest) / max(eps(), 3 - minimum(first, profile)))
        end
        for (rank, (t, offset, mature, mature2)) in enumerate(profile)
            r = record[a.plante, a.axe, rank]
            @assert r.order == order && r.size == n && r.records == 2 && r.positive in 0:2
            @assert isfinite(r.area) && r.area >= 0 && (r.positive > 0) == (r.area > 0)
            time = 3 - (3 - t) * ratio
            @assert 0 <= time <= 3 + 1e-8
            times[i, rank] = time
            weight = 1 / census[tree].metameres_avec_deux_Leaf
            push!(sites, _LeafSite(tree, branch, order, rank, n + 1 - rank, time,
                                  3 - time + offset, mature, mature2, r.positive, r.area, weight))
            area[i] += r.area
        end
    end
    # Check that every daughter shoot contributes exactly once to its parent.
    for order in 2:-1:1, (i, a) in enumerate(axes)
        a.ordre == order && (area[parent[i]] += area[i])
    end
    @assert all(abs(area[i] - a.surface_m2 * 1e4) < 1e-5 for (i, a) in enumerate(axes))
    @assert length(sites) == length(records) && sum(s -> s.positive, sites) == 5385
    for (tree, c) in enumerate(census)
        own = filter(s -> s.tree == tree, sites)
        @assert 2 * length(own) == c.noeuds_Leaf == 2 * c.metameres_avec_deux_Leaf
        @assert sum(s -> s.positive, own) == c.feuilles_longueur_positive
        @assert c.discordances_presence_longueur_surface == 0
        @assert abs(area[index[c.id, "trunk"]] / 1e4 - c.surface_brute_m2) < 1e-6
    end
    return sites
end

function _blade_area(site, duration)
    growth = clamp(site.age / duration, 0.35, 1.0)
    return 0.4616 * site.mature * growth + 0.3067 * site.mature2 * growth^2
end

function _fit_expansion(training)
    # Weighted least squares on positive blades, one scale per branching order.
    function expansion(duration)
        numerator, denominator = zeros(3), zeros(3)
        for s in training
            x = _blade_area(s, duration)
            numerator[s.order + 1] += s.weight * x * s.area
            denominator[s.order + 1] += s.weight * s.positive * x^2
        end
        scale = numerator ./ denominator
        loss = sum(training) do s
            estimate = scale[s.order + 1] * _blade_area(s, duration)
            s.weight * s.positive * (estimate - s.area / max(s.positive, 1))^2
        end
        return (; scale, loss)
    end
    # Clipping expansion creates local minima. Find the best interval first.
    grid = 1/8:1/32:3
    start = argmin(t -> expansion(t).loss, grid)
    objective(p) = 1/8 <= p[1] <= 3 ? expansion(p[1]).loss : Inf
    duration = only(RubiDiameters.minimize(objective, [start]))
    return duration, expansion(duration).scale
end

function _fit_retention(training, duration)
    # For any onset and two loss rates the best emission probability q
    # follows by linear least squares. Profile it out of the three-way search.
    function profile(p)
        onset, stem_rate, lateral_rate = p
        if !(duration <= onset <= 3 && 0 <= stem_rate <= 50 && 0 <= lateral_rate <= 50)
            return (Inf, NaN)
        end
        xy, xx = 0.0, 0.0
        for s in training
            rate = s.order == 0 ? stem_rate : lateral_rate
            survival = exp(-rate * max(0, s.age - onset))
            xy += s.weight * survival * s.positive / 2
            xx += s.weight * survival^2
        end
        q = clamp(xy / xx, 0.01, 0.999999)
        # Omit the sum of squared observations (constant across trials).
        return (q^2 * xx - 2q * xy, q)
    end
    loss(p) = first(profile(p))
    candidates = [RubiDiameters.minimize(loss, [max(duration, t), 4, 1])
                  for t in (0.5, 0.8, 1.0, 1.2, 1.5)]
    best = argmin(loss, candidates)
    @assert loss(best) <= loss([3, 0, 0])
    onset, stem_rate, lateral_rate = best
    q = last(profile(best))
    return (; q, duration, onset, stem_rate, lateral_rate)
end

function _foliage(sites, ntrees, nbranches, omitted=0)
    training = filter(s -> s.tree != omitted, sites)
    duration, scale = _fit_expansion(training)
    parameters = _fit_retention(training, duration)
    (; q, onset, stem_rate, lateral_rate) = parameters
    historical, simulated, predicted = zeros(nbranches), zeros(nbranches), zeros(nbranches)
    leaves, standing = zeros(ntrees), zeros(ntrees)
    probability, lost = zeros(length(sites)), zeros(length(sites))
    added = 0.0
    for (i, s) in enumerate(sites)
        rate = s.order == 0 ? stem_rate : lateral_rate
        survival = exp(-rate * max(0, s.age - onset))
        blade = scale[s.order + 1] * _blade_area(s, duration)
        probability[i] = q * survival
        leaves[s.tree] += 2 * probability[i]
        standing[s.tree] += 2 * probability[i] * blade / 1e4
        # The conditional reconstruction alone uses the omitted tree's
        # observed foliage. Only unoccupied positions can represent losses.
        lost[i] = (2 - s.positive) * q * (1 - survival) / (1 - probability[i])
        @assert 0 <= lost[i] <= 2 - s.positive
        @assert s.age > onset || lost[i] == 0
        added += blade * lost[i]
        if s.branch > 0
            historical[s.branch] += s.area + blade * lost[i]
            simulated[s.branch] += 2 * q * blade
            predicted[s.branch] += 2 * probability[i] * blade
        end
    end
    return (; parameters, scale, lost, probability, historical, simulated,
            predicted, leaves, standing, added=added / (ntrees * 1e4))
end

function _leaf_cohorts(sites, full, ntrees)
    (; onset, stem_rate, lateral_rate) = full.parameters
    trace = map(0:1/8:3) do time
        emitted, fallen = 0.0, 0.0
        for (i, s) in enumerate(sites)
            s.time <= time + 1e-8 || continue
            emitted += s.positive + full.lost[i]
            # Condition the loss date on the leaf having fallen by S3.
            full.lost[i] > 0 || continue
            rate = s.order == 0 ? stem_rate : lateral_rate
            final = -expm1(-rate * (s.age - onset))
            cumulative = -expm1(-rate * max(0, s.age - (3 - time) - onset))
            fallen += full.lost[i] * cumulative / final
        end
        (; time, emitted=emitted / ntrees, standing=(emitted - fallen) / ntrees)
    end
    @assert issorted(trace; by=c -> c.emitted)
    @assert last(trace).standing ≈ 538.5
    @assert all(c -> c.emitted >= c.standing >= 0, trace)
    return trace
end

function _leaf_diameters(branches, primary, ids, folds, full)
    retained = findall(a -> a.statut == "retenu", primary)
    @assert all(b.axe == primary[i].axe && b.plante == primary[i].plante
                for (i, b) in zip(retained, branches))
    x, y, w = (getproperty.(branches, f) for f in (:x, :y, :w))
    function score(input, law)
        areas(h) = input === :standing ? x : getproperty(h, input)[retained]
        mse = map(eachindex(ids)) do i
            area = areas(folds[i])
            test = map(b -> b.plante == ids[i], branches)
            train = .!test
            p = RubiDiameters.fit(law, area[train], y[train], w[train])
            Statistics.mean(j -> (RubiDiameters.predict(law, area[j], p) - y[j])^2, findall(test))
        end
        coef = RubiDiameters.fit(law, areas(full), y, w)
        return (; coef, rmse=sqrt(Statistics.mean(mse))), mse
    end
    inputs = (:standing, :historical, :simulated)
    laws = (:fixed, :linear, :power)
    results = Dict((a, b) => score(a, b) for a in inputs for b in laws)
    wins = count(last(results[:historical, :power]) .< last(results[:standing, :power]))
    scores = NamedTuple{inputs}(NamedTuple{laws}(first(results[a, b]) for b in laws) for a in inputs)
    return scores, wins
end

function _retention_scores(sites, folds)
    # Forecast every leaf before revealing the held-out tree's occupancy.
    # The baselines use order alone or order plus rank from the apex.
    forecast = [folds[s.tree].probability[i] for (i, s) in enumerate(sites)]
    baseline, rank_only = similar(forecast), similar(forecast)
    for tree in eachindex(folds)
        total = Dict{Tuple{Int,Int},Float64}()
        weight = empty(total)
        for s in sites
            s.tree == tree && continue
            for key in ((s.order, 0), (s.order, s.apex))
                total[key] = get(total, key, 0.0) + s.weight * s.positive / 2
                weight[key] = get(weight, key, 0.0) + s.weight
            end
        end
        for (i, s) in enumerate(sites)
            s.tree == tree || continue
            baseline[i] = total[s.order, 0] / weight[s.order, 0]
            key = (s.order, s.apex)
            rank_only[i] = haskey(total, key) ? total[key] / weight[key] : baseline[i]
        end
    end
    function brier(p)
        errors = zeros(length(folds))
        for (i, s) in enumerate(sites)
            errors[s.tree] += s.weight * (s.positive * (1 - p[i])^2 + (2 - s.positive) * p[i]^2) / 2
        end
        return errors
    end
    model, order, rank = brier(forecast), brier(baseline), brier(rank_only)
    primary = findall(s -> s.order == 1, sites)
    by_rank = map(1:maximum(i -> sites[i].apex, primary)) do apex
        rows = filter(i -> sites[i].apex == apex, primary)
        (; apex, observed=Statistics.mean(i -> sites[i].positive / 2, rows),
           predicted=Statistics.mean(forecast[rows]), axes=length(rows))
    end
    # Compare three pairs at each end of the same long primary.
    long = filter(s -> s.order == 1 && s.rank + s.apex - 1 >= 12, sites)
    branches = unique(s.branch for s in long)
    base = [sum(s.positive for s in long if s.branch == b && s.rank <= 3) for b in branches]
    tip = [sum(s.positive for s in long if s.branch == b && s.apex <= 3) for b in branches]
    @assert length(branches) == 84 && sum(base) == 167 && sum(tip) == 482
    return (; by_rank, better=count(tip .> base), brier=Statistics.mean(model),
            uniform=Statistics.mean(order), retention_wins=count(model .< order),
            rank_brier=Statistics.mean(rank), rank_wins=count(model .< rank))
end

"""Reconstruct Rubi leaf cohorts and compare diameter fits, leaving out one tree at a time."""
function leaf_history(axes, branches, census, sim, records)
    ids = [c.id for c in census]
    primary = filter(a -> a.ordre == 1, axes)
    sites = _leaf_sites(axes, primary, census, sim, records)
    n = length(ids)
    folds = [_foliage(sites, n, length(primary), i) for i in eachindex(ids)]
    full = _foliage(sites, n, length(primary))
    cohorts = _leaf_cohorts(sites, full, n)
    scores, wins = _leaf_diameters(branches, primary, ids, folds, full)
    retention = _retention_scores(sites, folds)
    parameters = full.parameters
    ranges = NamedTuple{keys(parameters)}(
        collect(extrema(getproperty(h.parameters, key) for h in folds)) for key in keys(parameters)
    )
    count_rmse = sqrt(Statistics.mean((folds[i].leaves[i] - c.feuilles_longueur_positive)^2
                                      for (i, c) in enumerate(census)))
    area_rmse = sqrt(Statistics.mean((folds[i].standing[i] - c.surface_brute_m2)^2
                                     for (i, c) in enumerate(census)))
    branch_mse = map(eachindex(ids)) do i
        Statistics.mean((folds[i].predicted[j] - 1e4 * a.surface_m2)^2
                        for (j, a) in enumerate(primary) if a.plante == ids[i])
    end
    return (; cohorts, parameters, ranges, size_scale=full.scale, retention...,
            standing=Statistics.mean(c -> c.surface_brute_m2, census), added=full.added,
            wins, count_rmse, area_rmse, branch_area_rmse=sqrt(Statistics.mean(branch_mse)), scores)
end
