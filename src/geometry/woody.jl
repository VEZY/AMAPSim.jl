# Profile views use centimetres throughout. The botanical MTG and its random
# streams are read-only. The first pass assigns dimensions on the detached copy.
function _register_woody!(r)
    _register_coordination!(r)
    positive(unit, label) = ModelParameterSpec(Float64; unit, minimum=nextfloat(0.0), description=label)
    nonnegative(unit, label) = ModelParameterSpec(Float64; unit, minimum=0., description=label)
    bounded(unit, label, lo, hi) = ModelParameterSpec(Float64; unit, minimum=lo,
                                                      maximum=hi, description=label)
    variation(label) = bounded("deg", label, 0., 90.)
    angle(label) = bounded("deg", label, -180., 180.)
    column(unit,label) = ModelParameterSpec(AbstractVector; unit,description=label)
    crown = (
        crown_ages=column("physiological_age","Physiological ages of lateral axes to orient"),
        tip_inclination_deg=column("deg","Inclination from vertical at the tip of the bearer"),
        basal_inclination_deg=column("deg","Inclination from vertical after the specified number of ranks"),
        crown_rank_span=column("rank","Bearer internodes above the insertion needed to reach basal posture"),
        extra_upturn_deg=column("deg","Additional net upturn after the full rank span"),
        fan_angle_deg=column("deg","Horizontal divergence from local bearer, zero preserves FPA azimuth"),
        azimuth_spread_deg=variation("Half range of persistent azimuth offsets shared within a whorl"),
        divergence_spread_deg=ModelParameterSpec(Float64;unit="deg",minimum=0.,maximum=90.,default=0.,
            description="Half range of cumulative deviations per bearer internode outside a fan"),
        undulation_deg=variation("Amplitude of smooth changes in orientation along a branch"),
    )
    _profile_model!(r,"AMAPSim.RankedCrown@1",ProfileModel{:crown,:ranked},crown)
    _profile_model!(r,"AMAPSim.RankedCrown@2",ProfileModel{:crown,:size},(;
        crown...,
        crown_size_knots=column("count","Two internode counts on the parent, from juvenile to mature posture"),
        juvenile_inclination_offsets_deg=column("deg","Initial offset from mature inclination per crown class"),
        length_upturn_deg_m2=column("deg/m^2","Terminal lift per squared axis length weighted by sine of inclination"),
    ))
    _profile_model!(r, "AMAPSim.FoliageSpray@1", ProfileModel{:spray,:twig}, (
        spray_age=ModelParameterSpec(Int;unit="physiological_age",minimum=1,description="Bearer age class of unresolved twigs"),
        spray_blades=ModelParameterSpec(Int;unit="count",minimum=2,maximum=64,description="Laminae per fully expanded twig"),
        spray_length_cm=positive("cm","Length of a fully expanded twig"),
        spray_turn_deg=angle("Phyllotactic step of successive blades on the twig"),
    ))
    longevity = (
        leaf_lifetimes=ModelParameterSpec(AbstractVector; unit="development_time",
            description="Leaf life by bearer physiological age, last value extended, zero for indefinite"),
        leaf_fall_time=nonnegative("development_time","Onset of whole-plant leaf fall, zero disables it"),
        leaf_fall_duration=nonnegative("development_time","Uniform spread of whole-plant leaf fall"),
    )
    _profile_model!(r, "AMAPSim.LeafLongevity@1", ProfileModel{:longevity,:age}, longevity)
    ranked = (;
        longevity...,
        retention_ages=column("physiological_age","Bearer classes with rank-dependent leaf survival"),
        retention_midpoints=column("rank","Local newer internodes at half retention before parent correction"),
        retention_scales=column("rank","Positive logistic scales in local internodes"),
        parent_rank_lags=column("rank","Newer internodes on parent before parent correction begins"),
        parent_rank_weights=column("1","Equivalent local internodes per additional parent internode"),
        shared_site_fractions=column("fraction","Unconditional fraction sharing a draw just within one site"),
        shared_axis_fractions=column("fraction","Fraction of axes sharing a single retention draw across sites"),
    )
    _profile_model!(r, "AMAPSim.LeafLongevity@2", ProfileModel{:longevity,:ranked}, ranked)
    _profile_model!(r, "AMAPSim.LeafLongevity@3", ProfileModel{:longevity,:ancestor}, (;
        ranked...,
        retention_ancestor_levels=column("count","Bearer links to the reference axis per class, 1 for parent, 2 for grandparent"),
    ))
    _profile_model!(r, "AMAPSim.ExpandingBlade@1", ProfileModel{:shape,:foliage}, (
        blade_length_cm=positive("cm", "Mature blade length along the midrib"),
        blade_width_cm=positive("cm", "Mature maximum width"),
        petiole_cm=nonnegative("cm", "Mature petiole length"),
        expansion_time=positive("development_time", "Time from insertion to full expansion"),
        blade_variation=bounded("fraction", "Half range of length and width variation", 0., 0.95),
        bend_deg=angle("Total downward change in midrib elevation"),
        area_fraction=bounded("fraction", "Area divided by blade length times width", nextfloat(0.), 1.),
    ))
    _profile_model!(r, "AMAPSim.BranchPosture@1", ProfileModel{:branch,:woody}, (
        pair_error_deg=variation("Maximum departure from the FPA opposition of a branch pair"),
        insertion_spread_deg=variation("Half range of branch inclination around the FPA angle"),
        upturn_deg=angle("Net elevation change along a primary branch"),
        secondary_upturn_deg=angle("Net elevation change along higher-order branches"),
        upturn_spread_deg=variation("Half range of variation of the net elevation change"),
        trunk_sway_deg=variation("Deflection from the FPA trunk direction, zero for a straight stem"),
        trunk_turn_deg=angle("Rotation of the trunk deflection per successive internode"),
        trunk_taper=bounded("fraction", "Relative trunk diameter loss at the tip", 0., 0.99),
        branch_taper=bounded("fraction", "Relative branch diameter loss at the tip", 0., 0.99),
        pipe_factor=nonnegative("cm²/(m²)^p", "Secondary cross section per supported leaf area raised to p"),
        pipe_power=positive("1", "Pipe-model exponent p"),
    ))
    surface = (
        outline=ModelParameterSpec(Symbol; allowed=(:oval, :elliptic, :point),
            description="Normalised blade width profile"),
        placement=ModelParameterSpec(Symbol; allowed=(:insertion, :alternate, :opposed),
            description="Use the FPA insertion frame, alternate, or orient opposing pairs on lateral axes"),
        side_angle_deg=bounded("deg", "Mean offset from the bearer azimuth for alternate leaves", 0., 180.),
        pitch_deg=angle("Pitch adjustment at petiole insertion"),
        spread_deg=variation("Half range of leaf pitch and azimuth variation"),
        roll_deg=variation("Maximum absolute twist along the midrib"),
        sweep_deg=variation("Maximum absolute lateral sweep"),
        camber=bounded("fraction", "Signed transverse relief relative to half width", -1., 1.),
        wave=bounded("fraction", "Margin wave amplitude relative to half width", 0., 0.5),
        flush_time=nonnegative("development_time", "Age below which new foliage has flush colours"),
        flush_style=ModelParameterSpec(Symbol; allowed=(:green, :bronze),
            description="Colour of freshly expanded leaves"),
        flush_pitch_deg=angle("Additional pitch at emergence, progressively relaxed"),
        trunk_leaf_life=nonnegative("development_time", "Trunk leaf retention time, zero disables filtering"),
    )
    _profile_model!(r, "AMAPSim.LocalLeafDirection@1", ProfileModel{:orientation,:local}, (
        direction_ages=column("physiological_age","Physiological ages of lateral bearers to reorient"),
        chord_angles_deg=column("deg","Angles from the local bearer tangent to the insertion-to-tip chord"),
        chord_rotations_deg=column("deg","Signed rotations from the lateral direction toward the upward normal"),
        direction_weights=column("1","Relative sampling weights of the joint directions"),
    ))
    _profile_model!(r, "AMAPSim.VeinedBlade@1", ProfileModel{:surface,:broad}, surface)
    _profile_model!(r, "AMAPSim.AreaMatchedBlade@1", ProfileModel{:surface,:area}, (;
        surface...,
        area_match_ages=column("physiological_age",
            "Physiological ages of internodes whose simple blades must match their estimated one-sided areas"),
    ))
end

function _check_woody(models)
    if haskey(models,:crown)
        c=models.crown
        positive_integer(x)=x isa Integer && !(x isa Bool) && x>0
        n=length(c.crown_ages)
        n>0 && all(positive_integer,c.crown_ages) && allunique(c.crown_ages) ||
            throw(ArgumentError("Supply unique positive crown ages"))
        length(c.crown_rank_span)==n && all(positive_integer,c.crown_rank_span) ||
            throw(ArgumentError("Supply one positive rank span per crown age"))
        for (v,lo) in ((c.tip_inclination_deg,0),(c.basal_inclination_deg,0),
                       (c.fan_angle_deg,0),(c.extra_upturn_deg,-180))
            length(v)==n && all(x->x isa Real && !(x isa Bool) && lo<=x<=180,v) ||
                throw(ArgumentError("Supply one valid angle per crown age"))
        end
        if haskey(c,:crown_size_knots)
            knots = c.crown_size_knots
            length(knots)==2 && all(positive_integer,knots) && knots[1]<knots[2] ||
                throw(ArgumentError("Supply two increasing positive crown size knots"))
            offsets, lift = c.juvenile_inclination_offsets_deg, c.length_upturn_deg_m2
            length(offsets)==n && length(lift)==n &&
                all(x -> x isa Real && !(x isa Bool) && isfinite(x), offsets) &&
                all(x -> x isa Real && !(x isa Bool) && isfinite(x) && x >= 0, lift) ||
                throw(ArgumentError("Supply one finite offset and nonnegative lift coefficient per crown class"))
            all(0 <= v[i]+offsets[i] <= 180 for v in (c.tip_inclination_deg,c.basal_inclination_deg)
                for i in eachindex(offsets)) ||
                throw(ArgumentError("Juvenile inclinations must lie between 0 and 180 degrees"))
        end
    end
    if haskey(models,:spray)
        !haskey(models,:division) && haskey(models,:shape) && haskey(models.shape,:blade_length_cm) &&
            haskey(models,:branch) && iszero(models.branch.pipe_factor) ||
            throw(ArgumentError("Foliage sprays require expanding, simple blades and prescribed stem dimensions"))
    end
    if haskey(models, :longevity)
        lives = models.longevity.leaf_lifetimes
        !isempty(lives) && all(x -> x isa Real && !(x isa Bool) && isfinite(x) && x >= 0, lives) ||
            throw(ArgumentError("leaf_lifetimes must supply finite, nonnegative durations"))
        if haskey(models.longevity, :retention_ages)
            _check_ranked_retention(models)
        end
    end
    all(k -> haskey(models, k), (:shape, :surface, :branch)) ||
        throw(ArgumentError("Broadleaf profiles require Leaf.shape, Leaf.surface and Axis.branch"))
    haskey(models.shape, :blade_cm) || haskey(models.shape, :blade_length_cm) ||
        throw(ArgumentError("VeinedBlade requires SimpleLeaf or ExpandingBlade"))
    haskey(models,:coordination) && _check_coordination(models)
    if haskey(models, :orientation)
        d = models.orientation
        !haskey(models,:division) && !haskey(models,:spray) &&
            models.surface.placement in (:alternate,:opposed) ||
            throw(ArgumentError("Local leaf directions require alternate or opposed simple leaves"))
        !isempty(d.direction_ages) && allunique(d.direction_ages) &&
            all(v -> v isa Integer && !(v isa Bool) && v > 1, d.direction_ages) ||
            throw(ArgumentError("Specify distinct lateral bearer ages greater than one"))
        a, b, w = d.chord_angles_deg, d.chord_rotations_deg, d.direction_weights
        finite_value(v) = v isa Real && !(v isa Bool) && isfinite(Float64(v))
        length(a)==length(b)==length(w)>0 &&
            all(v -> finite_value(v) && 0 <= v <= 180, a) &&
            all(v -> finite_value(v) && -90 <= v <= 90, b) &&
            all(v -> finite_value(v) && v >= 0, w) && 0 < sum(Float64,w) < Inf ||
            throw(ArgumentError("Pair chord angles in [0,180] and rotations in [-90,90] with finite nonnegative weights of positive sum"))
    end
    if haskey(models.surface, :area_match_ages)
        classes = models.surface.area_match_ages
        !isempty(classes) && allunique(classes) &&
            all(a -> a isa Integer && !(a isa Bool) && a > 0, classes) ||
            throw(ArgumentError("area_match_ages requires distinct positive integers"))
        haskey(models.shape, :blade_length_cm) && !haskey(models, :spray) && !haskey(models, :division) ||
            throw(ArgumentError("Area matching requires one undivided ExpandingBlade per leaf"))
        _supports_lamina_area() ||
            throw(ArgumentError("area_match_ages requires PlantGeom.add_lamina! with target_area support"))
    end
    haskey(models.shape, :length_ratio) && models.shape.length_ratio < 1 &&
        throw(ArgumentError("Total leaf length must include the full blade"))
    return nothing
end

# One visual stream per organ. Removing a leaf must not change its neighbours.
_woody_stream(p, id) = stochastic_stream(p.result.seed, "view/organ/$id")
_woody_signed(rng) = 2rand(rng) - 1

function _check_ranked_retention(models)
    l = models.longevity
    classes = l.retention_ages
    !isempty(classes) && allunique(classes) &&
        all(x -> x isa Integer && !(x isa Bool) && x > 0, classes) ||
        throw(ArgumentError("Supply unique positive physiological ages for leaf retention"))
    haskey(models,:shape) && haskey(models.shape,:blade_length_cm) ||
        throw(ArgumentError("Ranked leaf retention requires expanding blades"))
    if haskey(l,:retention_ancestor_levels)
        levels = l.retention_ancestor_levels
        length(levels) == length(classes) &&
            all(x -> x isa Integer && !(x isa Bool) && x > 0, levels) ||
            throw(ArgumentError("Supply one positive integer ancestor level per retention age"))
    end
    for v in (l.retention_midpoints, l.retention_scales, l.parent_rank_lags,
              l.parent_rank_weights, l.shared_site_fractions, l.shared_axis_fractions)
        length(v)==length(classes) &&
            all(x -> x isa Real && !(x isa Bool) && isfinite(x) && x >= 0, v) ||
            throw(ArgumentError("Supply one finite nonnegative retention parameter per age"))
    end
    all(>(0),l.retention_scales) && all(l.shared_site_fractions .+ l.shared_axis_fractions .<= 1) ||
        throw(ArgumentError("Positive retention scales and shared fractions summing to at most one required"))
    all(pa -> iszero(l.leaf_lifetimes[min(pa,end)]), classes) &&
        !(1 in classes && haskey(models,:surface) && models.surface.trunk_leaf_life > 0) ||
        throw(ArgumentError("Disable fixed lifetimes for classes using ranked retention"))
end

# Stored ranks count actual internodes. Both distances are nondecreasing on
# growing axes, so a fixed quantile cannot turn a lost leaf green again.
function _ranked_retention(l, j, newer, parent_newer)
    depth = newer + l.parent_rank_weights[j] * max(0, parent_newer - l.parent_rank_lags[j])
    return inv(1 + exp((depth - l.retention_midpoints[j]) / l.retention_scales[j]))
end

# Count from the attachment on the chosen ancestor. A missing ancestor
# contributes no additional age, as for the main axis in version 2.
function _ancestor_newer(axis, by_id, levels)
    for level in 1:levels
        parent = get(MultiScaleTreeGraph.node_attributes(axis), :BearerAxisID, nothing)
        parent isa Integer || return 0
        bearer = by_id[parent]
        level == levels && return bearer[:PhytomerCount] - axis[:BearerAxisInternodeIndex]
        axis = bearer
    end
    return 0
end

function _keep_ranked_leaf(l, pa, seed, leaf, by_id)
    j = findfirst(==(pa), l.retention_ages)
    isnothing(j) && return true
    axis = by_id[leaf[:BearerAxisID]]
    newer = axis[:PhytomerCount] - leaf[:BearerAxisInternodeIndex]
    levels = haskey(l,:retention_ancestor_levels) ? l.retention_ancestor_levels[j] : 1
    p = _ranked_retention(l, j, newer, _ancestor_newer(axis, by_id, levels))
    # Mixture weights are unconditional. First assign whole axes, then
    # eligible sites on the remaining axes. All alternatives have marginal p.
    weight = l.shared_axis_fractions[j]
    if weight > 0
        axis_rng = stochastic_stream(seed, "view/retention/axis/$(node_id(axis))")
        rand(axis_rng) < weight && return rand(axis_rng) < p
    end
    site = leaf[:BearerInternodeID]
    rng = stochastic_stream(seed, "view/retention/site/$site")
    shared = rand(rng) < l.shared_site_fractions[j] / (1 - weight)
    quantile = shared ? rand(rng) : rand(stochastic_stream(seed, "view/retention/leaf/$(node_id(leaf))"))
    return quantile < p
end

function _woody_prepare!(topology, plant)
    shape, branch, surface = plant.profile.models.shape, plant.profile.models.branch, plant.profile.models.surface
    now = DG.time(plant)
    nodes = collect(traverse(topology.scene, identity))
    by_id = Dict(node_id(n) => n for n in nodes)
    haskey(plant.profile.models,:leader) &&
        _label_leader!(nodes,by_id,plant.profile.models.leader.relay_production)
    table = haskey(shape, :blade_cm)
    growth = table ? nothing : ExpansionLaw(duration=shape.expansion_time, initial=0.35)
    transition = haskey(plant.profile.models,:transition) ? plant.profile.models.transition : nothing
    coupling = get(plant.profile.models, :coordination, nothing)
    if !isnothing(coupling)
        _coordinate_stems!(nodes, by_id, coupling, now)
    end
    ages = Set{Int}()
    for n in nodes
        if symbol(n) === :Internode && !_is_runtime_scaffold(n)
            push!(ages, Int(_axis_initial_physiological_age(_pipe_model_owner_axis(n))))
        end
        symbol(n) === :Leaf || continue
        bearer = by_id[n[:BearerInternodeID]]
        # Retrospective FPA productions may have an earlier clock than their bearer.
        age = max(0., now - max(n[:EmissionTime], bearer[:EmissionTime]))
        n[:LeafAge] = age
        if surface.trunk_leaf_life > 0 && bearer[:PhysiologicalAge] == 1 && age > surface.trunk_leaf_life
            n[:OrganState] = :abscised
        end
        if haskey(plant.profile.models, :longevity)
            l = plant.profile.models.longevity
            pa = Int(bearer[:PhysiologicalAge])
            life = l.leaf_lifetimes[clamp(pa,1,length(l.leaf_lifetimes))]
            seasonal = l.leaf_fall_time > 0 && now >= l.leaf_fall_time &&
                now >= l.leaf_fall_time + l.leaf_fall_duration *
                    rand(stochastic_stream(plant.result.seed, "view/fall/$(node_id(n))"))
            if seasonal || (life > 0 && age >= life) ||
                (haskey(l,:retention_ages) && !_keep_ranked_leaf(l,pa,plant.result.seed,n,by_id))
                n[:OrganState] = :abscised
                n[:EstimatedLeafAreaCm2] = 0.
            end
        end
        if table
            # Preserve the measured length and the retention mask of SimpleLeaf.
            n[:LeafBladeLength] = n[:Length] / shape.length_ratio
            n[:PetioleLength] = n[:Length] - n[:LeafBladeLength]
        else
            rng = _woody_stream(plant, node_id(n))
            coordinated = !isnothing(coupling) && bearer[:PhysiologicalAge] in coupling.expansion_ages
            g = coordinated ? _coordinate_leaf!(n, bearer, coupling, transition, by_id, now) :
                              expansion_fraction(growth, age)
            variation = 1 + shape.blade_variation*_woody_signed(rng)
            longitudinal = g*variation
            blade = shape.blade_length_cm*longitudinal
            petiole = shape.petiole_cm*longitudinal
            width = shape.blade_width_cm*(0.55 + 0.45g)*(1 + shape.blade_variation*_woody_signed(rng))
            scale = get(MultiScaleTreeGraph.node_attributes(bearer), :AxisBladeFactor, 1.)
            if !isnothing(transition) && haskey(transition,:cohort_ages) &&
                    bearer[:PhysiologicalAge] in transition.cohort_ages
                n[:PetioleLength] = petiole
                _cohort_blade!(n,transition,by_id,variation*scale,coordinated ? g : nothing)
            else
                blade *= scale
                width *= scale
                _profile_blade!(n, blade + petiole, width)
                n[:LeafBladeLength] = blade
                n[:PetioleLength] = petiole
                n[:EstimatedLeafAreaCm2] = organ_is_active(n) ? shape.area_fraction * blade * width : 0.
            end
        end
        !isnothing(transition) && haskey(transition,:ranks) && _transition!(n,plant,bearer,by_id)
        # Rank transitions can change both blade dimensions and area. Read the
        # final target here, including when a cohort already supplies its own.
        if haskey(surface, :area_match_ages) && bearer[:PhysiologicalAge] in surface.area_match_ages &&
                organ_is_active(n)
            n[:TargetLaminaAreaCm2] = n[:EstimatedLeafAreaCm2]
        end
    end
    if branch.pipe_factor > 0 && !isempty(ages)
        # Supported demand is the realised leaf area in this profile. Use
        # retained measurements when available, never the triangular mesh area.
        apply_pipe_model!(topology; demand_attribute=:EstimatedLeafAreaCm2,
            woody_physiological_ages=ages, demand_scale=1e-4, area_coefficient=branch.pipe_factor,
            demand_exponent=branch.pipe_power, include_inactive_demand=false)
    end
    return topology
end

function _crown_inclination(c, j, parent_count, below)
    f = clamp(below / c.crown_rank_span[j],0.,1.)
    inclination = (1-f)*c.tip_inclination_deg[j] + f*c.basal_inclination_deg[j]
    if haskey(c,:crown_size_knots)
        lo, hi = c.crown_size_knots
        inclination += clamp((hi-parent_count)/(hi-lo),0.,1.) * c.juvenile_inclination_offsets_deg[j]
    end
    return inclination, f
end

# The native pass has already resolved FPA insertions, radial attachments and
# dimensions. Preserve its length per internode, bending relative to that frame.
function _woody_axis!(by_id, rows, plant, tips, azimuths, groups, phases)
    s = plant.profile.models.branch
    surface = plant.profile.models.surface
    now = DG.time(plant)
    first_row = first(rows)
    basal = by_id[first_row.organ_id]
    pa = Int(basal[:PhysiologicalAge])
    bearer = get(MultiScaleTreeGraph.node_attributes(basal), :BearerInternodeID, nothing)
    rng = _woody_stream(plant, first_row.axis_id)
    main = isnothing(bearer) || ismissing(bearer)
    origin = main ? DG.V(first_row.base_x, first_row.base_y, first_row.base_z) : tips[bearer]
    angle = main ? 0. : deg2rad(s.insertion_spread_deg * _woody_signed(rng))
    turn = pa == 2 ? s.upturn_deg : s.secondary_upturn_deg
    turn = main ? 0. : deg2rad(turn + s.upturn_spread_deg * _woody_signed(rng))
    taper = main ? s.trunk_taper : s.branch_taper
    phase = 2π*rand(rng)
    opposition = 0.
    if !main && basal[:WhorlSize] == 2
        # The two members share one residual, with opposite signs.
        residual = _woody_signed(_woody_stream(plant,bearer))
        opposition = (basal[:WhorlSlot] == 1 ? -0.5 : 0.5)*deg2rad(s.pair_error_deg)*residual
    end
    n = length(rows)
    # Rank is counted from the current apex of the *local* bearer. A
    # physiological age identifies a type, not a topological branching order.
    c = get(plant.profile.models,:crown,nothing)
    j = main || isnothing(c) ? nothing : findfirst(==(pa),c.crown_ages)
    elevation = az_shift = undulation = 0.
    if !isnothing(j)
        parent_rows = groups[basal[:BearerAxisID]]
        rank = basal[:BearerAxisInternodeIndex]
        parent_count = last(parent_rows).axis_internode_index
        inclination, f = _crown_inclination(c, j, parent_count, parent_count-rank)
        elevation = deg2rad(90-inclination)
        turn += deg2rad(f*c.extra_upturn_deg[j])
        if n>1 && haskey(c,:length_upturn_deg_m2) && c.length_upturn_deg_m2[j]>0
            # Geometric response in metres, independent of the FPA bending model.
            length_m = sum(r -> r.model_length, rows) / 100
            initial = clamp(inclination-rad2deg(angle),0.,180.)
            turn += deg2rad(min(initial,c.length_upturn_deg_m2[j]*length_m^2*sind(initial)))
        end
        whorl = stochastic_stream(plant.result.seed,"view/crown/$bearer")
        az_shift = deg2rad(c.azimuth_spread_deg*_woody_signed(whorl))
        if c.fan_angle_deg[j] > 0
            basal[:WhorlSize] <= 2 || throw(ArgumentError("A two-sided fan requires singles or pairs"))
            side = isodd(rank + basal[:WhorlSlot]) ? -1 : 1
            az_shift += azimuths[bearer] + side*deg2rad(c.fan_angle_deg[j]) -
                        atan(first_row.direction_y,first_row.direction_x)
        else
            az_shift += get(phases,bearer,0.)
        end
        undulation = deg2rad(c.undulation_deg)
    end
    previous_radius = first_row.base_width / 2
    for (i,r) in enumerate(rows)
        internode = by_id[r.organ_id]
        u = n == 1 ? 0. : (i-1)/(n-1)
        az = atan(r.direction_y, r.direction_x) + opposition
        # Small non-planar deviations vary smoothly along one axis.
        az += 0.4*angle*sin(phase + 2π*u)
        el = asin(clamp(r.direction_z,-1.,1.)) + angle + u*turn
        if !isnothing(j)
            az += az_shift + undulation*sin(phase + 0.63*(i-1))
            el = clamp(elevation + angle + u*turn + undulation*sin(0.47*(i-1))*cos(phase+0.14*i), -π/2,π/2)
        end
        direction = DG.dir(az,el)
        if main && s.trunk_sway_deg > 0
            # A small rotating deflection in the plane normal to the FPA
            # tangent. Index by rank, so early internodes do not drift over time.
            a = abs(r.direction_z) > 1-1e-10 ? 0. : az
            turn_angle = phase + deg2rad(s.trunk_turn_deg)*(i-1)
            radial = cos(turn_angle)*DG.radial(a+π/2) + sin(turn_angle)*DG.dir(a,el+π/2)
            direction = DG.unit(cosd(s.trunk_sway_deg)*direction + sind(s.trunk_sway_deg)*radial)
        end
        tip = origin + r.model_length*direction
        radius = (1 - taper*u)*r.top_width/2
        age = max(0., now - internode[:EmissionTime])
        wood = DG.Mesh()
        DG.rod!(wood, origin, tip, previous_radius, radius; sides=main ? 10 : 7)
        DG.attach!(internode, wood, !main && age < surface.flush_time ? :twig : :stem)
        internode[:VisualBase] = origin
        internode[:VisualTip] = tip
        internode[:VisualDiameterCm] = 2radius
        tips[r.organ_id] = tip
        azimuths[r.organ_id] = az
        previous_radius, origin = radius, tip
    end
end

function _blade_frame(leaf, r, origin, branch_azimuth, lateral, plant)
    s = plant.profile.models.surface
    age = leaf[:LeafAge]
    rng = stochastic_stream(plant.result.seed, "view/blade/$(r.organ_id)")
    fresh = age < s.flush_time
    # Keep the emerging blade at its initial pitch until the second half
    # of the flush, then gradually release it to the mature posture.
    hanging = fresh ? 1 - DG.smooth(max(0.,2age/s.flush_time - 1)) : 0.
    if lateral && s.placement in (:alternate,:opposed)
        slot = s.placement === :opposed ? leaf[:WhorlSlot] : leaf[:BearerAxisInternodeIndex]
        side = isodd(slot) ? 1 : -1
        az = branch_azimuth + side*deg2rad(s.side_angle_deg)
        elevation = 0.
    else
        az = atan(r.direction_y, r.direction_x)
        elevation = asin(clamp(r.direction_z, -1., 1.))
    end
    az += deg2rad(s.spread_deg * _woody_signed(rng))
    pitch = s.pitch_deg + s.spread_deg*_woody_signed(rng) + hanging*s.flush_pitch_deg
    elevation = clamp(elevation + deg2rad(pitch), -π/2, π/2)
    blade_base = origin + leaf[:PetioleLength]*DG.dir(az,elevation)
    return az, elevation, blade_base, fresh, rng
end

# One persistent draw per leaf. Rotate the complete organ rigidly so
# curvature, twist, petiole length and triangle areas are conserved.
function _orient_woody_leaf!(leaf, plant, bearer, az, origin, petiole, lamina, midrib)
    d = plant.profile.models.orientation
    bearer[:PhysiologicalAge] in d.direction_ages || return
    tangent = bearer[:VisualTip] - bearer[:VisualBase]
    chord = last(midrib) - origin
    min(LinearAlgebra.norm(tangent), LinearAlgebra.norm(chord)) > 1e-12 || return
    f = DG.unit(tangent)
    right = LinearAlgebra.cross(f,DG.UP)
    right = LinearAlgebra.norm(right)>1e-10 ? DG.unit(right) : DG.radial(az-π/2)
    up = LinearAlgebra.cross(right,f)
    s = plant.profile.models.surface
    slot = s.placement === :opposed ? leaf[:WhorlSlot] : leaf[:BearerAxisInternodeIndex]
    side = isodd(slot) ? -1 : 1
    weights = d.direction_weights
    rng = stochastic_stream(plant.result.seed,"view/direction/$(node_id(leaf))")
    quantile = rand(rng)*sum(Float64,weights)
    idx = findlast(>(0),weights)
    for i in eachindex(weights)
        quantile -= weights[i]
        if quantile < 0
            idx = i
            break
        end
    end
    a, b = d.chord_angles_deg[idx], d.chord_rotations_deg[idx]
    target = cosd(a)*f + sind(a)*(side*cosd(b)*right + sind(b)*up)
    leaf[:DirectionIndex] = idx
    # Retain the hanging flush; reach the sampled direction at maturity.
    t = s.flush_time <= 0 ? 1. : DG.smooth(clamp(2leaf[:LeafAge]/s.flush_time-1,0.,1.))
    t <= 0 && return
    initial = DG.unit(chord)
    axis = LinearAlgebra.cross(initial,target)
    sine = LinearAlgebra.norm(axis)
    cosine = LinearAlgebra.dot(initial,target)
    if sine < 1e-12
        cosine >= 0 && return
        axis = LinearAlgebra.cross(initial,abs(initial[3])<0.9 ? DG.UP : DG.EAST)
    end
    axis = DG.unit(axis)
    sn, cs = sincos(t*atan(sine,cosine))
    for points in (petiole.points,lamina.points,midrib)
        for i in eachindex(points)
            u = DG.V(points[i]) - origin
            points[i] = origin + cs*u + sn*LinearAlgebra.cross(axis,u) +
                        (1-cs)*LinearAlgebra.dot(axis,u)*axis
        end
    end
    nothing
end

function _woody_leaf!(leaf, r, origin, branch_azimuth, lateral, plant; foliage_detail=:full, bearer=nothing)
    canopy = foliage_detail === :canopy
    shape, s = plant.profile.models.shape, plant.profile.models.surface
    az, elevation, blade_base, fresh, rng = _blade_frame(leaf,r,origin,branch_azimuth,lateral,plant)
    width = leaf[:Width]
    petiole = DG.Mesh()
    DG.rod!(petiole,origin,blade_base,0.017width,0.012width; sides=5)
    lamina = DG.Mesh()
    # Freely turning the lamina around the insertion tangent would leave
    # many blades edge-on. The common builder derives the upper face from +Z.
    target = get(MultiScaleTreeGraph.node_attributes(leaf), :TargetLaminaAreaCm2, nothing)
    area_args = isnothing(target) ? (;) : (;target_area=target)
    midrib = DG.blade!(lamina,blade_base,az,elevation,leaf[:LeafBladeLength],width;
        form=s.outline,
        drop=deg2rad(shape.bend_deg * (1 + 0.29*_woody_signed(rng))),
        roll=deg2rad(s.roll_deg * _woody_signed(rng)),
        sweep=deg2rad(s.sweep_deg * _woody_signed(rng)),
        phase=2π*rand(rng), camber=s.camber, wave=s.wave,
        steps=canopy ? 6 : 18, across=canopy ? 1 : 4, area_args...)
    if lateral && haskey(plant.profile.models,:orientation)
        _orient_woody_leaf!(leaf,plant,bearer,branch_azimuth,origin,petiole,lamina,midrib)
    end
    color = fresh ? (s.flush_style === :bronze ? :shoot : :young) :
        (rand(rng) < 0.32 ? :old : :blade)
    DG.attach!(leaf,lamina,color)
    DG.part!(leaf,:Petiole,petiole,:petiole)
    if !canopy
        vein = DG.Mesh()
        DG.tube!(vein,midrib,range(0.012width, 0.001width; length=length(midrib)); sides=4)
        DG.part!(leaf,:Midrib,vein,:midrib)
    end
    leaf[:VisualBase] = origin
    leaf[:VisualTip] = last(midrib)
end

function _woody_geometry!(tree, plant; foliage_detail=:full)
    rows = geometry_table(tree)
    by_id = Dict(node_id(n) => n for n in traverse(tree, identity))
    tips = Dict{Int,DG.V}()
    azimuths = Dict{Int,Float64}()
    groups = Dict{Int,Vector{eltype(rows)}}()
    phases = Dict{Int,Float64}()
    for r in rows
        r.organ_symbol === :Internode || continue
        push!(get!(groups,r.axis_id,eltype(rows)[]),r)
    end
    # Each bearer axis is created before the axes inserted on it.
    for id in sort!(collect(keys(groups)))
        axis = sort!(groups[id]; by=r -> r.axis_internode_index)
        if haskey(plant.profile.models,:crown) && plant.profile.models.crown.divergence_spread_deg > 0
            # Integrate the divergence once per internode, including sites
            # without a lateral axis. Opposite members share the same phase.
            shift = 0.
            for r in axis
                rng = stochastic_stream(plant.result.seed,"view/divergence/$(r.organ_id)")
                shift += deg2rad(plant.profile.models.crown.divergence_spread_deg*_woody_signed(rng))
                phases[r.organ_id] = shift
            end
        end
        _woody_axis!(by_id,axis,plant,tips,azimuths,groups,phases)
    end
    for r in rows
        r.organ_symbol === :Leaf || continue
        leaf = by_id[r.organ_id]
        id = leaf[:BearerInternodeID]
        lateral = by_id[id][:PhysiologicalAge] > 1
        if haskey(plant.profile.models,:spray) && by_id[id][:PhysiologicalAge] == plant.profile.models.spray.spray_age
            _foliage_spray!(leaf,r,tips[id],azimuths[id],lateral,plant)
        elseif haskey(plant.profile.models,:division)
            _divided_leaf!(leaf,r,tips[id],azimuths[id],lateral,plant)
        else
            _woody_leaf!(leaf,r,tips[id],azimuths[id],lateral,plant; foliage_detail,bearer=by_id[id])
        end
    end
    haskey(plant.profile.models,:cluster) && _broadleaf_clusters!(tree,plant)
    haskey(plant.profile.models,:bearing) && _wood_bearing!(rows,by_id,plant)
    haskey(plant.profile.models,:head) && _terminal_head!(rows,by_id,plant)
    return tree
end

# An explicit display approximation for a terminal leafy shoot. A single
# FPA site owns the whole spray. No extra sites or buds enter the simulation.
function _foliage_spray!(leaf,r,origin,branch_azimuth,lateral,plant)
    m=plant.profile.models
    c=m.spray
    s=m.surface
    az,el,_,fresh,rng=_blade_frame(leaf,r,origin,branch_azimuth,lateral,plant)
    g=clamp(leaf[:LeafAge]/m.shape.expansion_time,0.,1.)
    n=1+floor(Int,(c.spray_blades-1)*g)
    len=c.spray_length_cm*(0.15+0.85g)
    direction=DG.dir(az,clamp(el+0.45,-1.3,1.3))
    tip=origin+len*direction
    twig,leaves=DG.Mesh(),DG.Mesh()
    DG.rod!(twig,origin,tip,0.008len,0.002len;sides=5)
    phase=2π*rand(rng)
    for i in 1:n
        x=origin+(0.15+0.85i/n)*len*direction
        a=phase+deg2rad(c.spray_turn_deg)*i
        b=deg2rad(s.pitch_deg+s.spread_deg*_woody_signed(rng))
        DG.blade!(leaves,x,a,b,leaf[:LeafBladeLength],leaf[:Width];form=s.outline,
            drop=deg2rad(m.shape.bend_deg),roll=deg2rad(s.roll_deg*_woody_signed(rng)),
            camber=s.camber,wave=s.wave,phase=2π*rand(rng),steps=5,across=1)
    end
    DG.attach!(leaf,leaves,fresh ? :young : (rand(rng)<0.35 ? :old : :blade))
    DG.part!(leaf,:Twig,twig,:twig)
    leaf[:DisplayedBladeCount]=n
    leaf[:VisualBase]=origin
    leaf[:VisualTip]=tip
end
