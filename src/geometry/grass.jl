# Optional profiles for a ranked, single culm with a lateral ear and/or a
# terminal panicle. The emitted MTG is authoritative for sites and timing.
# The two inflorescences are visual organs on an existing bearer. They never
# schedule meristem events or consume the simulation's random stream.
function _register_grass!(r)
    span(label) = ModelParameterSpec(Float64; unit="development_time",
        minimum=nextfloat(0.), description=label)
    onset(label) = ModelParameterSpec(Float64; unit="development_time",
        minimum=0., description=label)
    measure(label) = ModelParameterSpec(Float64; unit="m", minimum=nextfloat(0.), description=label)
    count(label, hi; lo=1) = ModelParameterSpec(Int; unit="count", minimum=lo,
        maximum=hi, description=label)
    angle(label, lo, hi) = ModelParameterSpec(Float64; unit="deg", minimum=lo,
        maximum=hi, description=label)
    _profile_model!(r, "AMAPSim.RankedCulm@1", ProfileModel{:culm,:ranked}, (
        internode_lengths_m=ModelParameterSpec(AbstractVector; unit="m",
            description="Mature internode lengths in basal order"),
        culm_duration=span("Elongation period after each internode appears"),
        blade_duration=span("Blade expansion period after attachment"),
        taper_ratio=ModelParameterSpec(Float64; minimum=0.01, maximum=1., unit="fraction",
            description="Apical to basal diameter ratio"),
        zigzag_deg=angle("Stem inclination towards successive blades", 0., 30.),
        basal_elevation_deg=angle("Lowest mature blade elevation above horizontal", -90., 90.),
        apical_elevation_deg=angle("Highest mature blade elevation above horizontal", -90., 90.),
        basal_bend_deg=angle("Extra tip deflection near the base", 0., 120.),
        azimuth_scatter_deg=angle("Maximum deviation from phyllotaxy", 0., 180.),
        blade_twist_deg=angle("Maximum absolute twist along the blade", 0., 180.),
        blade_sweep_deg=angle("Maximum absolute side sweep", 0., 90.),
        dry_ranks=count("Basal ranks eligible for senescence", typemax(Int); lo=0),
        dry_age=onset("Time from blade attachment to senescence"),
    ))
    _profile_model!(r, "AMAPSim.AxillaryEar@1", ProfileModel{:ear,:axillary}, (
        ear_rank=count("Ear bearer rank counted from the base", typemax(Int)),
        ear_onset=onset("Ear appearance time, subject to bearer availability"),
        ear_duration=span("Time from ear appearance to final size"),
        ear_length_m=measure("Length of the covered ear"),
        ear_radius_m=measure("Maximum radius of the covered ear"),
        ear_elevation_deg=angle("Ear inclination above horizontal", 0., 90.),
        husk_count=count("Number of enclosing bracts", 32; lo=0),
        silk_count=count("Number of visible silk filaments", 512; lo=0),
    ))
    _profile_model!(r, "AMAPSim.TerminalPanicle@1", ProfileModel{:panicle,:terminal}, (
        panicle_onset=onset("Earliest panicle appearance at the final internode"),
        panicle_duration=span("Time from panicle appearance to final size"),
        panicle_length_m=measure("Length of the primary panicle axis"),
        panicle_branches=count("Lateral branches excluding the main axis", 64; lo=0),
        spikelets_per_branch=count("Spikelet groups per branch or central spike", 128),
    ))
    return r
end

function _check_grass(m)
    if !haskey(m, :culm)
        (haskey(m, :ear) || haskey(m, :panicle)) &&
            throw(ArgumentError("Ear and Panicle require an Internode.culm model"))
        return
    end
    haskey(m.shape, :lengths_m) || throw(ArgumentError("RankedCulm requires RankedBlade"))
    _check_series(m.culm.internode_lengths_m, "internode_lengths_m")
    ranks = length(m.culm.internode_lengths_m)
    ranks == length(m.shape.lengths_m) ||
        throw(ArgumentError("Culm internodes and blades must have the same number of ranks"))
    m.culm.dry_ranks <= ranks || throw(ArgumentError("dry_ranks exceeds the number of ranks"))
    haskey(m, :ear) && m.ear.ear_rank > ranks &&
        throw(ArgumentError("ear_rank exceeds the number of ranks"))
end

# Delay reproduction until the bearing internode exists, even when the
# profile nominally starts earlier. Both durations use the botanical clock.
function _inflorescence_fraction(time, bearer, onset, duration)
    age = time - max(onset, bearer[:EmissionTime])
    return age <= 0 ? 0. : expansion_fraction(ExpansionLaw(; duration), age)
end

function _axillary_ear!(bearer, base, azimuth, e, time, seed)
    f = _inflorescence_fraction(time, bearer, e.ear_onset, e.ear_duration)
    f > 1e-8 || return
    rng = stochastic_stream(seed, "ear/$(node_id(bearer))")
    len = 100 * e.ear_length_m * f
    radius = 100 * e.ear_radius_m * f
    d = DG.dir(azimuth, deg2rad(e.ear_elevation_deg))
    # A tapered envelope, shank and overlapping spathes. All lengths are
    # fractions of the profile's ear size, in the local frame at the axil.
    ear = DG.Mesh()
    DG.rod!(ear, base, base + 0.22len*d, 0.33radius, 0.65radius)
    DG.tube!(ear, [base + len*u*d for u in (0.05, 0.17, 0.36, 0.68, 0.90, 1.)],
        radius .* [0.35, 0.83, 1., 0.91, 0.58, 0.09]; sides=16)
    organ = DG.part!(bearer, :Ear, ear, :ear; source=node_id(bearer))
    organ[:Expansion] = f
    organ[:Rank] = e.ear_rank
    organ[:VisualBase] = base
    organ[:VisualTip] = base + len*d
    husks, silk = DG.Mesh(), DG.Mesh()
    across = DG.radial(azimuth + π/2)
    normal = LinearAlgebra.cross(d, across)
    for j in 1:e.husk_count
        a = 2π*j/e.husk_count
        outward = cos(a)*across + sin(a)*normal
        b = base + 0.44len*d + 0.80radius*outward
        v = DG.unit(d + (0.18 + 0.28rand(rng))*outward)
        DG.blade!(husks, b, atan(v[2],v[1]), asin(clamp(v[3], -1., 1.)),
            len*(0.49 + 0.22rand(rng)), 1.65radius;
            form=:grass, drop=0.23rand(rng), roll=0.5sin(a), phase=a, steps=14)
    end
    for j in 1:e.silk_count
        a = 2.4j
        outward = cos(a)*across + sin(a)*normal
        tip = base + 0.96len*d
        extension = len*(0.10 + 0.19rand(rng))
        pts = [tip + extension*(u*d + (0.09+0.74u)*u*outward - 0.46u^3*DG.UP)
               for u in (0., 0.35, 0.7, 1.)]
        DG.tube!(silk, pts, radius .* [0.019, 0.017, 0.013, 0.006]; sides=4)
    end
    DG.part!(organ, :Husk, husks, :husk; source=node_id(bearer))
    DG.part!(organ, :Silk, silk, :silk; source=node_id(bearer))
    return
end

function _terminal_panicle!(bearer, base, axis, p, time, seed)
    f = _inflorescence_fraction(time, bearer, p.panicle_onset, p.panicle_duration)
    f > 1e-8 || return
    rng = stochastic_stream(seed, "panicle/$(node_id(bearer))")
    len = 100 * p.panicle_length_m * f
    stalk, spikelets, anthers = DG.Mesh(), DG.Mesh(), DG.Mesh()
    for i in 0:p.panicle_branches
        a = 2.4i
        # Stagger the branching points on the central peduncle. The rachillae
        # open as the inflorescence expands.
        b = base + axis*(len*0.23i/(p.panicle_branches+1))
        d = i == 0 ? axis : DG.dir(a, π/2 - f*(0.34 + 0.61rand(rng)))
        h = i == 0 ? len : len*(0.40 + 0.36rand(rng))
        DG.rod!(stalk, b, b + h*d, (i == 0 ? 0.010 : 0.005)*len, 0.0015len)
        for j in 1:p.spikelets_per_branch
            u = j / (p.spikelets_per_branch+1)
            q = b + d*(h*(0.12 + 0.88u))
            v = DG.unit(d + 0.68DG.radial(a + π*j + 0.18j))
            tip = q + v*(len*(0.035 + 0.034rand(rng)))
            DG.rod!(spikelets, q, tip, 0.005len, 0.0007len; sides=4)
            DG.rod!(anthers, tip, tip - 0.018len*DG.UP, 0.0025len, 0.0018len; sides=4)
        end
    end
    organ = DG.part!(bearer, :Panicle, stalk, :panicle; source=node_id(bearer))
    organ[:Expansion] = f
    organ[:VisualBase] = base
    organ[:VisualTip] = base + axis*len
    DG.part!(organ, :Spikelet, spikelets, :spikelet; source=node_id(bearer))
    DG.part!(organ, :Anther, anthers, :anther; source=node_id(bearer))
    return
end

function _grass_blade!(leaf, base, azimuth, rank, ratio, age, growth, m, seed)
    c = m.culm
    rng = stochastic_stream(seed, "blade/$(node_id(leaf))")
    # Move from upright emergence to a rank-specific mature elevation.
    # Roll acts about the midrib. Downward bending happens in a vertical
    # plane even if the native geometry used a different local frame.
    mature = (1-ratio)*c.basal_elevation_deg + ratio*c.apical_elevation_deg
    elevation = deg2rad((1-growth)*84 + growth*(mature + 9*(rand(rng)-0.5)))
    drying = rank <= c.dry_ranks ? DG.smooth((age-c.dry_age)/c.blade_duration) : 0.
    bend = (m.shape.bend_deg + c.basal_bend_deg*(1-ratio))*(0.88+0.27rand(rng))
    drop = deg2rad(growth*bend + 17drying)
    roll = deg2rad(c.blade_twist_deg*(2rand(rng)-1)*growth)
    sweep = deg2rad(c.blade_sweep_deg*(2rand(rng)-1)*growth)
    blade = DG.Mesh()
    len = leaf[:Length]*growth
    width = leaf[:Width]*growth
    path = DG.blade!(blade, base, azimuth, elevation, len, width;
        form=:grass, drop, roll, sweep, phase=2π*rand(rng),
        camber=0.20, wave=0.055, steps=32, across=4)
    material = drying > 0.5 ? :dry : growth < 0.70 ? :young : rank <= c.dry_ranks ? :old : :blade
    DG.attach!(leaf, blade, material)
    leaf[:Expansion] = growth
    leaf[:VisualBase] = base
    leaf[:VisualTip] = last(path)
    leaf[:Senescence] = drying
    rib = DG.Mesh()
    radius = min(0.007len, 0.026width)
    DG.tube!(rib, path, range(radius, 0.06radius; length=length(path)); sides=5)
    DG.part!(leaf, :Midrib, rib, material === :dry ? :dry : :midrib)
    return
end

function _grass_geometry!(tree, plant)
    m = plant.profile.models
    c = m.culm
    n = length(c.internode_lengths_m)
    seed = plant.result.seed
    now = DG.time(plant)
    nodes = collect(traverse(tree, identity))
    stems = filter(x -> symbol(x) === :Internode && !_is_runtime_scaffold(x), nodes)
    isempty(stems) && return tree
    axis = _mtg_owner_axis(first(stems))
    all(s -> _mtg_owner_axis(s) === axis, stems) ||
        throw(ArgumentError("RankedCulm expects a single structural axis"))
    leaves = Dict(x[:BearerInternodeID] => x for x in nodes if symbol(x) === :Leaf)
    rankof(x) = _axis_internode_index(x, 0)
    sort!(stems; by=rankof)
    base = DG.V(_axis_plant_position(axis))
    culm_law = ExpansionLaw(duration=c.culm_duration, initial=0.08)
    blade_law = ExpansionLaw(duration=c.blade_duration, initial=0.12)
    for stem in stems
        rank = rankof(stem)
        1 <= rank <= n || throw(ArgumentError("No dimensions for internode at rank $rank"))
        ratio = (rank-1)/max(1,n-1)
        leaf = get(leaves, node_id(stem), nothing)
        rng = stochastic_stream(seed, "culm/$(node_id(stem))")
        azimuth = isnothing(leaf) ? rank*π : Float64(leaf[:Phyllotaxy])
        azimuth += deg2rad(c.azimuth_scatter_deg * (2rand(rng)-1))
        d = DG.dir(azimuth, deg2rad(90-c.zigzag_deg))
        growth = expansion_fraction(culm_law, max(0., now-stem[:EmissionTime]))
        len = 100 * c.internode_lengths_m[rank] * growth
        tip = base + len*d
        r = 0.5stem[:Width] * (1-(1-c.taper_ratio)*ratio) * (0.65+0.35growth)
        stalk = DG.Mesh()
        DG.rod!(stalk, base, tip, r, 0.96r; sides=12)
        DG.attach!(stem, stalk, :twig)
        stem[:VisualBase] = base
        stem[:VisualTip] = tip
        stem[:Expansion] = growth
        collar = DG.Mesh()
        DG.rod!(collar, tip - min(0.13len, 0.36r)*d, tip, 1.07r, 1.04r; sides=12)
        DG.part!(stem, :Collar, collar, :node)
        if !isnothing(leaf) && organ_is_active(leaf)
            age = max(0., now - max(leaf[:EmissionTime], stem[:EmissionTime]))
            expansion = expansion_fraction(blade_law, age)
            _grass_blade!(leaf, tip, azimuth, rank, ratio, age, expansion, m, seed)
        end
        if haskey(m, :ear) && m.ear.ear_rank == rank
            _axillary_ear!(stem, tip, azimuth, m.ear, now, seed)
        end
        if haskey(m, :panicle) && rank == n
            _terminal_panicle!(stem, tip, d, m.panicle, now, seed)
        end
        base = tip
    end
    return tree
end
