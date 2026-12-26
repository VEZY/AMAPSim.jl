import Statistics

# These seven tables have fixed, unquoted columns. Only the inventory uses
# decimal commas. Keep the field types explicit, in particular both kinds
# of axis identifier (OPF labels and integer simulation IDs).
function _rubi_table(dir, file, schema; delimiter=',')
    Row = NamedTuple{keys(schema),Tuple{values(schema)...}}
    rows = Row[]
    open(joinpath(dir, file)) do io
        readline(io) == join(keys(schema), delimiter) || error("Unexpected columns in $file")
        for line in eachline(io)
            cells = split(line, delimiter)
            length(cells) == length(schema) || error("Incomplete row in $file")
            fields = ntuple(length(cells)) do i
                type = schema[i]
                type === String && return String(cells[i])
                value = delimiter == ';' ? replace(cells[i], ',' => '.') : cells[i]
                return parse(type, value)
            end
            push!(rows, Row(fields))
        end
    end
    return rows
end

function _leaf_tables(field, sim)
    axes = _rubi_table(field, "axes-s3.csv", (;
        plante=String, ordre=Int, axe=String, metameres=Int,
        base_mm=Float64, statut=String, surface_m2=Float64,
    ))
    census = _rubi_table(field, "individus.csv", (;
        id=String, groupe=String, noeuds_Leaf=Int, metameres_avec_deux_Leaf=Int,
        feuilles_longueur_positive=Int, surface_brute_m2=Float64,
        discordances_presence_longueur_surface=Int,
    ); delimiter=';')
    records = _rubi_table(field, "sites3.csv", (;
        tree=String, axis=String, order=Int, size=Int, rank=Int,
        apex=Int, records=Int, positive=Int, area=Float64,
    ))
    emissions = _rubi_table(sim, "emissions.csv", (;
        seed=Int, axis=Int, order=Int, size=Int, rank=Int, slot=Int,
        time=Float64, area=Float64, offset=Float64, mature=Float64,
    ))

    # One unit of weight per tree, shared between its retained branch bases.
    # Keep excluded branches in the foliage reconstruction.
    primary = filter(a -> a.ordre == 1, axes)
    retained = filter(a -> a.statut == "retenu", primary)
    @assert length(primary) == 278 && length(retained) == 237
    @assert all(a -> a.statut == "retenu" || a.base_mm == 9, primary)
    weights = Dict(c.id => 1 / count(a -> a.plante == c.id, retained) for c in census)
    @assert length(weights) == 10 && all(isfinite, values(weights))
    branches = [merge(a, (; x=1e4 * a.surface_m2, y=a.base_mm, w=weights[a.plante]))
                for a in retained]
    @assert minimum(b.y for b in branches if b.metameres == 2) == RubiDiameters.D0
    return axes, branches, census, emissions, records
end

function _diameter_score(law, branches)
    x = [b.x for b in branches]
    y = [b.y for b in branches]
    w = [b.w for b in branches]
    residuals = similar(y)
    for tree in unique(b.plante for b in branches)
        held = [b.plante == tree for b in branches]
        train = .!held
        p = RubiDiameters.fit(law, x[train], y[train], w[train])
        for i in findall(held)
            residuals[i] = RubiDiameters.predict(law, x[i], p) - y[i]
        end
    end
    mse(i) = sum(w[i] .* abs2.(residuals[i])) / sum(w[i])
    return (;
        coef=RubiDiameters.fit(law, x, y, w),
        rmse=sqrt(mse(eachindex(x))),
        large=sqrt(mse(x .> 1000)),
        mae=sum(w .* abs.(residuals)) / sum(w),
    )
end

function _rubi_stats(x)
    q1, q3 = Statistics.quantile(x, [0.25, 0.75])
    return (; n=length(x), mean=Statistics.mean(x), q1, q3)
end

function _length_by_rank(stems, rank)
    ranks = sort(unique(rank.(stems)))
    lengths = [[s.longueur_cm for s in stems if rank(s) == i] for i in ranks]
    return [_rubi_stats(v) for v in lengths if length(v) >= 5]
end

# Linear interpolation at the boundaries of n equal intervals. Profiles
# use distance along the stem. The length sensitivity uses metamer rank.
function _resample(x, y, n)
    return map(range(first(x), last(x); length=n + 1)) do point
        i = min(searchsortedlast(x, point), length(x) - 1)
        fraction = (point - x[i]) / (x[i + 1] - x[i])
        y[i] + fraction * (y[i + 1] - y[i])
    end
end

function _stem_profile(lengths, bases, tips)
    @assert all(abs.(tips[1:end-1] .- bases[2:end]) .< 1e-5)
    return _resample([0.0; cumsum(lengths)], [first(bases); tips], 20)
end

function _stem_summary(field, sim, branches)
    stems = _rubi_table(field, "troncs.csv", (;
        stade=Int, arbre=String, rang=Int, rang_depuis_sommet=Int, longueur_cm=Float64,
        largeur_opf_mm=Float64, d_bas_reconstruit_mm=Float64, d_haut_reconstruit_mm=Float64,
    ))
    segments = _rubi_table(sim, "trunk_sim.csv", (;
        seed=Int, rank=Int, length_cm=Float64, base_mm=Float64, tip_mm=Float64,
    ))
    pairs = _rubi_table(sim, "paired.csv", (;
        seed=Int, trunk_cm3=Float64, old_mass_g=Float64, new_mass_g=Float64,
    ))
    trees = unique(s.arbre for s in stems)
    @assert length(stems) == 228 && all(s -> s.stade == 3 && s.longueur_cm > 0, stems)
    @assert Set(trees) == Set(b.plante for b in branches)
    @assert sort([p.seed for p in pairs]) == 2026:2045
    @assert all(s -> s.seed in 2026:2045 && s.length_cm == 4, segments)

    field_profiles = Vector{Float64}[]
    lengths_at_rank = Vector{Float64}[]
    for tree in trees
        rows = filter(s -> s.arbre == tree, stems)
        n = length(rows)
        expected = range(first(rows).largeur_opf_mm, 5; length=n)
        for (i, row) in enumerate(rows)
            @assert row.rang == i && row.rang_depuis_sommet == n + 1 - i
            @assert abs(row.largeur_opf_mm - expected[i]) < 1e-5
        end
        lengths = [s.longueur_cm for s in rows]
        push!(field_profiles, _stem_profile(lengths, [s.d_bas_reconstruit_mm for s in rows],
                                           [s.d_haut_reconstruit_mm for s in rows]))
        push!(lengths_at_rank, diff(_resample(0:n, [0.0; cumsum(lengths)], 24)))
    end

    # Keep simulated diameters and branch mass fixed. Shorten each trunk to
    # the average observed length, first uniformly, then by relative rank.
    lengths = Statistics.mean(lengths_at_rank)
    model_profiles = Vector{Float64}[]
    uniform_volumes, profile_volumes = Float64[], Float64[]
    for pair in pairs
        rows = filter(s -> s.seed == pair.seed, segments)
        @assert [s.rank for s in rows] == 1:24
        push!(model_profiles, _stem_profile([s.length_cm for s in rows],
                                           [s.base_mm for s in rows], [s.tip_mm for s in rows]))
        # Mean frustum section in cm² from the two end diameters in mm.
        area = [π * (s.base_mm^2 + s.base_mm * s.tip_mm + s.tip_mm^2) / 1200 for s in rows]
        @assert abs(sum(area[i] * rows[i].length_cm for i in eachindex(rows)) - pair.trunk_cm3) < 1e-7
        push!(uniform_volumes, sum(area) * Statistics.mean(lengths))
        push!(profile_volumes, sum(area .* lengths))
    end
    opf, model = Statistics.mean(field_profiles), Statistics.mean(model_profiles)
    taper = [(; percent=5 * (i - 1), opf=opf[i], model=model[i]) for i in eachindex(opf)]
    density = 0.608  # g of dry matter per cm³
    branch_mass = Statistics.mean(p -> p.new_mass_g - density * p.trunk_cm3, pairs)
    wood = (;
        gallery=Statistics.mean(p -> p.old_mass_g, pairs),
        default=Statistics.mean(p -> p.new_mass_g, pairs),
        uniform=branch_mass + density * Statistics.mean(uniform_volumes),
        profile=branch_mass + density * Statistics.mean(profile_volumes),
    )
    return (;
        base=_length_by_rank(stems, s -> s.rang),
        apex=_length_by_rank(stems, s -> s.rang_depuis_sommet)[1:10],
        taper, wood,
    )
end

"""Compute only aggregate Rubi results from four field tables and three simulation tables."""
function calibrate(field_dir, sim_dir)
    axes, branches, census, emissions, records = _leaf_tables(field_dir, sim_dir)
    history = leaf_history(axes, branches, census, emissions, records)
    laws = RubiDiameters.LAWS
    scores = NamedTuple{laws}(map(law -> _diameter_score(law, branches), laws))
    @assert count(b -> RubiDiameters.predict(:floor, b.x, scores.floor.coef) == RubiDiameters.D0,
                  branches) == 2
    # Sorting and grouping are only for display. Fit all laws on the original rows.
    groups = Iterators.partition(sort(branches; by=b -> b.x), 12)
    bins = [(; x=Statistics.mean(b -> b.x, group), _rubi_stats([b.y for b in group])...)
            for group in groups]
    retained = length(branches)
    excluded = count(a -> a.ordre == 1, axes) - retained
    return (;
        history, trees=length(census), retained, excluded, floor=RubiDiameters.D0,
        scores, branches=bins, _stem_summary(field_dir, sim_dir, branches)...,
    )
end
