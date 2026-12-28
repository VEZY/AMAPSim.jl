# Optional profiles for ranked culms with a lateral ear and/or a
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
    ranked = (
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
    )
    _profile_model!(r, "AMAPSim.RankedCulm@1", ProfileModel{:culm,:ranked}, ranked)
    _profile_model!(r, "AMAPSim.ClusteredCulm@1", ProfileModel{:culm,:clustered}, (;
        ranked...,
        tiller_lean_deg=angle("Initial deviation of lateral culms from vertical",0.,80.),
        tiller_spread_deg=angle("Azimuth increment per bearing rank",0.,360.),
        tiller_scale=ModelParameterSpec(Float64;minimum=0.01,maximum=2.,unit="ratio",
            description="Length and blade width multiplier on lateral culms"),
        retained_blades=count("Visible blades per culm, counted down from the latest site",typemax(Int)),
    ))
    _profile_model!(r, "AMAPSim.AxillaryEar@1", ProfileModel{:ear,:axillary}, (
        ear_rank=count("Ear bearer rank counted from the base", typemax(Int)),
        ear_onset=onset("Ear appearance time, subject to bearer availability"),
        ear_duration=span("Time from ear appearance to final size"),
        ear_length_m=measure("Covered ear length beyond the shank"),
        ear_radius_m=measure("Maximum radius of the enclosing husks"),
        ear_elevation_deg=angle("Ear inclination above horizontal", 0., 90.),
        shank_length_m=ModelParameterSpec(Float64; unit="m", minimum=nextfloat(0.), default=0.05,
            description="Length of the short axis bearing the husks"),
        core_length_ratio=ModelParameterSpec(Float64; unit="fraction", minimum=0.01,maximum=1.,
            default=0.8, description="Dehusked length divided by covered length"),
        core_radius_ratio=ModelParameterSpec(Float64; unit="fraction", minimum=0.01, maximum=1.,
            default=0.58, description="Dehusked radius divided by covered radius"),
        husk_count=count("Number of enclosing bracts", 32; lo=0),
        husk_width_m=ModelParameterSpec(Float64; unit="m", minimum=nextfloat(0.), default=0.0829,
            description="Unrolled width of a representative husk"),
        silk_count=count("Number of visible silk filaments", 512; lo=0),
        silk_delay=ModelParameterSpec(Float64;unit="development_time",minimum=0.,default=2.47,
            description="Time from ear onset to first visible silks"),
        silk_duration=ModelParameterSpec(Float64;unit="development_time",minimum=nextfloat(0.),default=0.13,
            description="Duration of silk emergence and elongation"),
        silk_length_m=ModelParameterSpec(Float64;unit="m",minimum=nextfloat(0.),default=0.064,
            description="Reference length of exposed silk"),
    ))
    terminal = (
        panicle_onset=onset("Earliest panicle appearance at the final internode"),
        panicle_duration=span("Time from panicle appearance to final size"),
        panicle_length_m=measure("Length of the primary panicle axis"),
        panicle_branches=count("Lateral branches excluding the main axis", 64; lo=0),
        spikelets_per_branch=count("Spikelet groups per branch or central spike", 128),
    )
    _profile_model!(r, "AMAPSim.TerminalPanicle@1", ProfileModel{:panicle,:terminal}, terminal)
    _profile_model!(r, "AMAPSim.GrainPanicle@1", ProfileModel{:panicle,:grain}, (;
        terminal...,
        grain_fill_duration=span("From full panicle expansion to mature grain"),
        panicle_bend_deg=angle("Final rachis deflection during filling",0.,180.),
        branch_spread_deg=angle("Lateral branch departure from the local rachis",0.,90.),
        grain_length_m=measure("Axial length of a mature grain with hull"),
        grain_width_m=measure("Diameter of a mature grain with hull"),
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
    haskey(m.culm,:retained_blades) && m.culm.retained_blades > ranks &&
        throw(ArgumentError("retained_blades exceeds the number of ranks"))
    haskey(m, :ear) && m.ear.ear_rank > ranks &&
        throw(ArgumentError("ear_rank exceeds the number of ranks"))
end

# Delay reproduction until the bearing internode exists, even when the
# profile nominally starts earlier. Both durations use the botanical clock.
function _inflorescence_fraction(time, bearer, onset, duration)
    age = time - max(onset, bearer[:EmissionTime])
    return age <= 0 ? 0. : expansion_fraction(ExpansionLaw(; duration), age)
end

# A husk is a sheathing leaf on a short axillary shoot. Its middle
# wraps around the ear and its tapered margins overlap neighbouring husks.
# The shared axial coordinate u starts where the shank meets the ear.
function _husk_layers!(mesh, origin, d, x, y, len, radius, shank, width, count)
    along, across = 26, 22
    for j in 1:count
        layer = (j-1)/max(1,count-1)
        bottom = -(0.44-0.42layer)*shank/len
        top = 1 - 0.19*(1-layer)^1.5
        # The outer bracts alternate. Inner seams shift around the tip.
        az = π*j + 0.55 + 0.74max(0,j-4)
        for k in 0:along
            u = bottom + (top-bottom)*k/along
            swell = DG.smooth((u+0.46shank/len)/(0.26+0.46shank/len))
            taper = 1-0.83*max(0.,(u-0.28)/0.72)^2.5
            r = radius*(0.32+0.68swell)*taper*(0.988-0.15layer)
            wrap = min(0.94π,0.5width/r) * (1-0.985DG.smooth((u-top+0.23)/0.23))
            for l in 0:across
                q = 2l/across-1
                angle = az + q*wrap + 0.31u + 0.09sin(π*u+az)
                veins = 0.008cospi(8q) + 0.012exp(-110q^2)
                margin = 0.058abs(q)^8*DG.smooth(u)
                p = origin + u*len*d + r*(1+veins+margin)*(cos(angle)*x+sin(angle)*y)
                push!(mesh.points,DG.Point(p))
                (l==0 || k==0) && continue
                i = length(mesh.points)
                a = i-across-2
                push!(mesh.faces,DG.Face(a,a+1,i-1),DG.Face(i-1,a+1,i))
            end
        end
    end
end

function _silks!(mesh, root, tip, d, x, y, radius, extent, phase, count, rng)
    for j in 1:count
        # Strand-specific delays retain the same order, length and curvature
        # over successive frames, regardless of how many have emerged.
        theta = 2.39996323j
        radial = cos(theta)*x + sin(theta)*y
        side = -sin(theta)*x + cos(theta)*y
        delay = j==1 ? 0. : 0.46rand(rng)
        growth = DG.smooth((phase-delay)/(1-delay))
        len = extent*(0.64+0.52rand(rng))
        spread = 0.08+0.32rand(rng)
        sag = 0.35+0.54rand(rng)
        start = tip + 0.1radius*sqrt(j/count)*radial
        growth > 1e-4 || continue
        path = [start + len*(u*d + spread*u^1.6*radial + 0.026u*sin(11u+theta)*side -
                   sag*u^2.4*DG.UP) for u in range(0.,growth;length=11)]
        # A continuous path from the ear inside the husks to the exposed
        # part, even when the viewer looks straight through a distal seam.
        pushfirst!(path,root + 0.026radius*radial)
        DG.tube!(mesh,path,range(0.011radius,0.004radius;length=length(path));sides=4)
    end
end

function _axillary_ear!(bearer, base, azimuth, e, time, seed)
    f = _inflorescence_fraction(time, bearer, e.ear_onset, e.ear_duration)
    f > 1e-8 || return
    len = 100 * e.ear_length_m * f
    radius = 100 * e.ear_radius_m * f
    shank = 100 * e.shank_length_m * f
    d = DG.dir(azimuth, deg2rad(e.ear_elevation_deg))
    x = DG.radial(azimuth + π/2)
    y = LinearAlgebra.cross(d, x)
    origin = base + shank*d
    tip = origin + len*d
    core_len, core_radius = len*e.core_length_ratio, radius*e.core_radius_ratio
    ear = DG.Mesh()
    DG.rod!(ear, base, origin, 0.28radius, 0.39radius)
    DG.tube!(ear, [origin + core_len*u*d for u in (0.,0.07,0.2,0.55,0.8,0.94,1.)],
        core_radius .* [0.55,0.87,1.,0.97,0.84,0.59,0.03]; sides=16)
    organ = DG.part!(bearer, :Ear, ear, :ear)
    organ[:Expansion] = f
    organ[:Rank] = e.ear_rank
    organ[:VisualBase] = base
    organ[:VisualTip] = tip
    organ[:CoreBase] = origin
    organ[:CoreTip] = origin + core_len*d
    organ[:CoreDiameterCm] = 2core_radius
    husks = DG.Mesh()
    _husk_layers!(husks,origin,d,x,y,len,radius,shank,100 * e.husk_width_m*f,e.husk_count)
    DG.part!(organ,:Husk,husks,:husk;source=node_id(bearer))

    onset = max(e.ear_onset,bearer[:EmissionTime]) + e.silk_delay
    phase = clamp((time-onset)/e.silk_duration,0.,1.)
    phase > 0 && e.silk_count > 0 || return
    silk = DG.Mesh()
    rng = stochastic_stream(seed,"silk/$(node_id(bearer))")
    # Start inside the tip so that the filaments are rooted even with no bracts.
    outlet = e.husk_count==0 ? organ[:CoreTip] : tip
    root = organ[:CoreTip] - 0.025core_len*d
    _silks!(silk,root,outlet,d,x,y,radius,100 * e.silk_length_m*f,phase,e.silk_count,rng)
    bundle = DG.part!(organ,:Silk,silk,:silk;source=node_id(bearer))
    isnothing(bundle) || (bundle[:Expansion] = phase)
    return
end

function _terminal_panicle!(bearer, base, axis, p, time, seed)
    f = _inflorescence_fraction(time, bearer, p.panicle_onset, p.panicle_duration)
    f > 1e-8 || return
    haskey(p,:grain_fill_duration) && return _grain_panicle!(bearer,base,axis,p,time,seed,f)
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

# A branched grain head attached to the same final site as a terminal tassel.
# Rachis segments rotate progressively during filling and conserve arc length.
# Distribute a representative set of spikelets, without inferring fertile yield.
function _grain_panicle!(bearer,base,axis,p,time,seed,f)
    origin = max(p.panicle_onset,bearer[:EmissionTime]) + p.panicle_duration
    fill = DG.smooth((time-origin)/p.grain_fill_duration)
    rng = stochastic_stream(seed,"grain-panicle/$(node_id(bearer))")
    az = 2π*rand(rng)
    lateral = DG.unit(LinearAlgebra.cross(axis,DG.radial(az)))
    forward = LinearAlgebra.cross(lateral,axis)
    bend = deg2rad(p.panicle_bend_deg)*fill
    n = max(24,p.panicle_branches+2)
    len = 100p.panicle_length_m*f
    path = DG.V[base]
    for k in 1:n
        a = bend*(k-0.5)/n
        push!(path,last(path)+(len/n)*(cos(a)*axis+sin(a)*forward))
    end
    stalk, florets, grains = DG.Mesh(),DG.Mesh(),DG.Mesh()
    DG.tube!(stalk,path,range(0.008len,0.0015len;length=n+1))
    for j in 0:p.panicle_branches
        # A terminal raceme continues from the tip. Lateral origins lie on
        # the polyline itself, even under substantial final curvature.
        k = j==0 ? n : round(Int,n*(0.12+0.83*(j-1)/max(1,p.panicle_branches-1)))
        a = bend*k/n
        tangent = cos(a)*axis+sin(a)*forward
        radial = cos(a)*forward-sin(a)*axis
        phase = j*π*(3-sqrt(5.))
        side = cos(phase)*radial+sin(phase)*lateral
        normal = LinearAlgebra.cross(tangent,side)
        tilt = j==0 ? 0. : deg2rad(p.branch_spread_deg)*f*(0.75+0.5rand(rng))
        dir = cos(tilt)*tangent+sin(tilt)*side
        basej = path[k+1]
        branch = len*(0.46-0.29k/n)*(0.88+0.24rand(rng))
        DG.rod!(stalk,basej,basej+branch*dir,0.0025len,0.0007len;sides=5)
        for i in 1:p.spikelets_per_branch
            u = i/p.spikelets_per_branch
            q = basej+dir*(branch*(0.09+0.91u))
            θ = 2.4i+phase
            v = DG.unit(dir+0.74*(cos(θ)*normal+sin(θ)*side))
            tip = q+v*(len*(0.016+0.045rand(rng)))
            DG.rod!(florets,q,tip,0.0015len,0.001len;sides=4)
            # Each hull starts empty and widens as grain filling progresses.
            h = 100p.grain_length_m*f*(0.8+0.2fill)
            r = 50p.grain_width_m*f*(0.36+0.64fill)
            DG.ellipsoid!(grains,tip+0.5h*v,v,h,r;sides=6,rings=4)
        end
    end
    source = node_id(bearer)
    organ = DG.part!(bearer,:Panicle,stalk,fill>0.70 ? :panicle : :twig;source)
    organ[:Expansion],organ[:GrainFill] = f,fill
    organ[:VisualBase],organ[:VisualTip] = base,last(path)
    DG.part!(organ,:Spikelet,florets,fill>0.7 ? :spikelet : :husk;source)
    batch = DG.part!(organ,:Grain,grains,fill>0.7 ? :spikelet : :ear;source)
    batch[:GrainFill] = fill
    batch[:Instances] = (1+p.panicle_branches)*p.spikelets_per_branch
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
    clustered = haskey(c,:retained_blades)
    owner = _mtg_owner_axis(first(stems))
    clustered || all(s -> _mtg_owner_axis(s) === owner, stems) ||
        throw(ArgumentError("RankedCulm expects a single structural axis"))
    leaves = Dict(x[:BearerInternodeID] => x for x in nodes if symbol(x) === :Leaf)
    rankof(x) = _axis_internode_index(x, 0)
    # A lateral starts at the actual tip of its bearing internode. Index the
    # common tables by accumulated rank along the path from the plant base.
    # A short shoot that never reaches the final rank carries no panicle.
    sort!(stems; by=clustered ? node_id : rankof)
    latest = Dict{Int,Int}()
    tips = Dict{Int,DG.V}()
    ranks = Dict{Int,Int}()
    offsets = Dict{Int,Int}()
    if clustered
        for stem in stems
            id = node_id(_mtg_owner_axis(stem))
            haskey(leaves,node_id(stem)) && (latest[id] = max(rankof(stem),get(latest,id,0)))
        end
    end
    base = DG.V(_axis_plant_position(owner))
    culm_law = ExpansionLaw(duration=c.culm_duration, initial=0.08)
    blade_law = ExpansionLaw(duration=c.blade_duration, initial=0.12)
    for stem in stems
        j = rankof(stem)
        id = node_id(_mtg_owner_axis(stem))
        if clustered
            if j == 1
                bearer = stem[:BearerInternodeID]
                offsets[id] = isnothing(bearer) ? 0 : ranks[Int(bearer)]
                base = isnothing(bearer) ? DG.V(_axis_plant_position(_mtg_owner_axis(stem))) :
                       tips[Int(bearer)]
            else
                base = tips[id]
            end
        end
        offset = clustered ? offsets[id] : 0
        rank = j + offset
        1 <= rank <= n || throw(ArgumentError("No dimensions for internode at rank $rank"))
        scale = offset==0 ? 1. : c.tiller_scale
        ratio = (rank-1)/max(1,n-1)
        leaf = get(leaves, node_id(stem), nothing)
        rng = stochastic_stream(seed, "culm/$(node_id(stem))")
        azimuth = isnothing(leaf) ? rank*π : Float64(leaf[:Phyllotaxy])
        azimuth += deg2rad(c.azimuth_scatter_deg * (2rand(rng)-1))
        phase = offset==0 ? 0. : deg2rad(offset*c.tiller_spread_deg)
        azimuth += phase
        d = DG.dir(azimuth, deg2rad(90-c.zigzag_deg))
        if offset>0
            lean = deg2rad(c.tiller_lean_deg)*(1-0.8*(j-1)/max(1,n-offset-1))
            d = DG.unit(d + tan(lean)*DG.radial(phase))
        end
        growth = expansion_fraction(culm_law, max(0., now-stem[:EmissionTime]))
        len = 100 * c.internode_lengths_m[rank] * growth * scale
        tip = base + len*d
        if clustered
            tips[node_id(stem)] = tips[id] = tip
            ranks[node_id(stem)] = rank
            stem[:CulmRank] = rank
        end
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
        if !isnothing(leaf) && clustered && latest[id]-j >= c.retained_blades
            # Only the detached scene loses the blade and its raised vein.
            leaf[:geometry] = nothing
        elseif !isnothing(leaf) && organ_is_active(leaf)
            if offset>0
                _profile_blade!(leaf,100m.shape.lengths_m[rank]*scale,100m.shape.widths_m[rank]*scale)
            end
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
