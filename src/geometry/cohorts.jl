# Additional organ models for pinnate crowns. Dimensions are fractions of the
# reference frond. One table is indexed by insertion, another by current rank.
function _register_cohorts!(r)
    series(label,unit="fraction") = ModelParameterSpec(AbstractVector; unit,description=label)
    positive(label,unit="1") = ModelParameterSpec(Float64;minimum=nextfloat(0.),unit,description=label)
    ratio(label) = ModelParameterSpec(Float64;minimum=0.,maximum=1.,unit="fraction",description=label)
    number(label) = ModelParameterSpec(Int; minimum=1,maximum=1024,unit="count",description=label)
    _profile_model!(r,"AMAPSim.PinnateLengths@1",ProfileModel{:axial_lengths,:site},(
        rachis_factors=series("Rachis length multiplier, single value or by insertion from base"),
        petiole_factors=series("Petiole length multiplier, single value or by insertion from base"),
    ))
    _profile_model!(r,"AMAPSim.PetioleDeparture@1",ProfileModel{:departure,:site},(
        bearing_offsets_deg=series("Signed horizontal rotation about attachment by insertion","deg"),
        lateral_peaks_deg=series("Signed peak lateral deflection of the exposed petiole by insertion","deg"),
    ))
    mechanics = (
        torsion_model=ModelParameterSpec(Symbol;allowed=(:polar,:saint_venant),
            description="Raster polar moment or solid-section Saint-Venant constant"),
        lever_source=ModelParameterSpec(Symbol;allowed=(:profile,:leaflets),
            description="Reference offsets or area centres of the unrolled blades"),
    )
    _profile_model!(r,"AMAPSim.RachisMechanics@1",ProfileModel{:mechanics,:pinnate},mechanics)
    _profile_model!(r,"AMAPSim.RachisMechanics@2",ProfileModel{:mechanics,:gravity},(
        ;mechanics..., solver=ModelParameterSpec(Symbol;allowed=(:incremental,:equilibrium),
            description="Accumulate increments or equilibrate the complete load on the deformed path"),
    ))
    _profile_model!(r,"AMAPSim.RachisMass@1",ProfileModel{:rachis_mass,:volume},(
        density_kg_m3=positive("Effective fresh axial mass per mechanical volume","kg/m^3"),
        leaflet_mass_ratio=ModelParameterSpec(Float64;minimum=0.0,unit="1",
            description="Total bilateral leaflet mass divided by fresh axial mass"),
        distribution=ModelParameterSpec(Symbol;allowed=(:reference,:volume),
            description="Partition the total axial mass by reference fractions or by interval volume"),
    ))
    _profile_model!(r,"AMAPSim.RachisSections@1",ProfileModel{:rachis_sections,:relative},(
        width_factors=series("Mechanical width factors for five stations, optionally repeated by cohort","1"),
        height_factors=series("Mechanical depth factors for five stations, optionally repeated by cohort","1"),
    ))
    _profile_model!(r,"AMAPSim.LateralLoad@1",ProfileModel{:loading,:lateral},(
        left_fractions=series("Fraction of lateral mass on the left per rachis interval"),
        lever_multipliers=series("Scale factors for the lateral lever per interval","1"),
        normal_ratios=series("Signed offsets normal to the section as fractions of the scaled lever","1"),
    ))
    _profile_model!(r,"AMAPSim.RachisRoll@1",ProfileModel{:roll,:rachis},(
        base_roll_deg=series("Signed roll at rachis base by insertion from the stem base","deg"),
        tip_roll_deg=series("Signed terminal roll by insertion in prescribed and planar views","deg"),
        base_roll_fractions=series("Scale for basal roll by open rank from apex"),
        tip_roll_fractions=series("Scale for terminal roll by open rank from apex"),
        roll_exponent=positive("Exponent of relative distance from rachis base"),
    ))
    _profile_model!(r,"AMAPSim.PetioleExposure@1",ProfileModel{:petiole,:exposure},(
        exposed_fractions=series("Visible fraction of grown petiole length by rank from the apex"),
    ))
    _profile_model!(r,"AMAPSim.SheathedPetiole@1",ProfileModel{:petiole,:sheathed},(
        length_fractions=series("Realised fraction of expanded petiole length by open rank"),
        enclosed_fractions=series("Proximal fraction of realised length inside the sheaths by open rank"),
    ))
    _profile_model!(r,"AMAPSim.RachisStiffness@1",ProfileModel{:stiffness,:ranked},(
        elastic_factors=series("Young's modulus multipliers, starting with unopened leaves then ranks 1, 2, ...","1"),
    ))
    _profile_model!(r,"AMAPSim.PinnateAttachment@1",ProfileModel{:attachment,:sheathing},(
        apex_rate=positive("Exponential approach to the shaft radius per open rank"),
        min_apex_ratio=ratio("Minimum fraction of radius for expanding leaves"),
        excluded_diameter_m=ModelParameterSpec(Float64;minimum=0.,unit="m",
            description="Allow for persistent bases included in the observed stem diameter"),
        base_width_m=positive("Width of the mature petiole base","m"),
        base_thickness_m=positive("Thickness of the mature petiole base","m"),
        junction_intercept_m=positive("Junction width intercept","m"),
        junction_slope=positive("Increase in junction width per metre of rachis"),
        junction_aspect=positive("Junction thickness divided by width"),
        distal_width_m=positive("Rachis width at its distal end","m"),
        snag_dimensions_m=series("Cut base length, width, thickness at maturity","m"),
    ))
    _profile_model!(r,"AMAPSim.FrondSupport@1",ProfileModel{:support,:plane},(
        floor_z_m=ModelParameterSpec(Float64;maximum=0.,unit="m",
            description="Horizontal contact plane at or below stem origin"),
    ))
    _profile_model!(r,"AMAPSim.ExpandingInclination@1",ProfileModel{:inclination,:expanding},(
        initial_fraction=ratio("Fraction of the insertion and junction angles at the onset of opening"),
        inclination_exponent=positive("Power of normalised opening progress"),
    ))
    _profile_model!(r,"AMAPSim.FrondPosture@1",ProfileModel{:frond_posture,:independent},(
        inclination_span=positive("Petiole inclination duration relative to leaflet opening"),
        rest_span=positive("Unloaded rachis transition duration relative to leaflet opening"),
        junction_shift_deg=ModelParameterSpec(Float64;minimum=-90.,maximum=90.,unit="deg",
            description="Individual deviation of junction zenith angle at full inclination"),
        rest_shift_deg=ModelParameterSpec(Float64;minimum=-90.,maximum=90.,unit="deg",
            description="Individual deviation of unloaded tip drop after transition"),
        posture_weights=series("Fraction of individual deviation by field rank, spears use rank one"),
    ))
    _profile_model!(r,"AMAPSim.OpeningCurvature@1",ProfileModel{:curvature,:opening},(
        initial_shape=ModelParameterSpec(Float64;minimum=nextfloat(-1.),unit="1",
            description="Bend concentration at the start of opening, before interpolation to curvature_shape"),
        curvature_exponent=positive("Power of normalised opening progress for bend concentration"),
    ))
    _profile_model!(r,"AMAPSim.RachisRestShape@1",ProfileModel{:rest_shape,:rachis},(
        rest_drop_deg=ModelParameterSpec(Float64;minimum=-90.,maximum=90.,unit="deg",
            description="Signed drop of the unloaded tip tangent from the junction at full opening, positive down"),
    ))
    _profile_model!(r,"AMAPSim.RachisRestShape@2",ProfileModel{:rest_shape,:opening},(
        initial_drop_deg=ModelParameterSpec(Float64;minimum=-90.,maximum=90.,unit="deg",
            description="Unloaded tip tangent drop at the start of opening"),
        rest_drop_deg=ModelParameterSpec(Float64;minimum=-90.,maximum=90.,unit="deg",
            description="Unloaded tip tangent drop at full opening"),
        rest_exponent=positive("Power of normalised opening progress for the unloaded tangent drop"),
    ))
    _profile_model!(r,"AMAPSim.PinnaDeployment@1",ProfileModel{:deployment,:sequential},(
        direction=ModelParameterSpec(Symbol;allowed=(:tip_first,:base_first),
            description="End of the rachis at which leaflet unfolding starts"),
        lag_fraction=ModelParameterSpec(Float64;minimum=0.,maximum=prevfloat(1.),unit="fraction",
            description="Offset between the two ends in units of leaf opening progress"),
    ))
    _profile_model!(r,"AMAPSim.PinnaProfile@1",ProfileModel{:pinna_profile,:position},(
        positions=series("Increasing fractions of rachis length, including zero and one"),
        length_factors=series("Blade length factors at the knots","1"),
        axial_factors=series("Factors on the angle from the local rachis tangent","1"),
        axial_measure=ModelParameterSpec(Symbol;allowed=(:spatial,:projected),default=:spatial,
            description="Interpret the axial angle in 3D or projected on the local tangent-transverse plane"),
        plane_factors=series("Scale of transverse angles about zero","1"),
        plane_offsets_deg=series("Signed offsets toward the local upper normal","deg"),
        drop_factors=series("Factors on blade inclination change along the midrib","1"),
        site_weights=series("Profile strength, single value or by insertion from base"),
        lateral_mass=ModelParameterSpec(Symbol;allowed=(:fixed,:planform),
            description="Keep the mass budget or scale interval loads by the length × width ratio"),
    ))
    _profile_model!(r,"AMAPSim.PinnaBeta@1",ProfileModel{:pinna,:beta},(
        peak_positions=series("Relative position of maximum width at proximal and distal leaflets"),
        beta_scales=series("Beta shape coefficients at proximal and distal leaflets"),
    ))
    _profile_model!(r,"AMAPSim.StemEstablishment@1",ProfileModel{:establishment,:tabulated},(
        basal_diameter_ratios=series("Basal diameter / reference diameter at zero through N opened sites"),
        basal_flare=ratio("Fractional excess of basal diameter over shaft diameter"),
    ))
    _profile_model!(r,"AMAPSim.FrondLongevity@1",ProfileModel{:frond_longevity,:exposure},(
        green_duration=positive("Effective duration in the green crown from rank one","development_time"),
        ageing_times=series("Start times of successive environmental intervals, beginning at zero","development_time"),
        ageing_rates=series("Nonnegative relative ageing rate in each interval","1"),
    ))
    _profile_model!(r,"AMAPSim.FrondPruning@1",ProfileModel{:pruning,:by_opening},(
        prune_at=series("Increasing opened site indices at which to remove oldest leaves","count"),
        keep_open=series("Maximum open ranks left at each intervention","count"),
    ))
    _profile_model!(r,"AMAPSim.JuvenileAllometry@1",ProfileModel{:allometry,:juvenile},(
        prior_sites=ModelParameterSpec(Int; minimum=0,unit="count",
            description="Simulated sites preceding field site one, including lost leaves"),
        first_length_m=positive("Potential rachis length of field site one","m"),
        increment_m=ModelParameterSpec(Float64;minimum=0.,unit="m/site",
            description="Increase in potential rachis length per field site"),
        last_juvenile_site=number("Last field site on the juvenile line"),
        resume_site=number("First field site back on the reference table"),
    ))
    uniform = (
        end_length_ratio=ratio("Relative leaflet length at the ends of the rachis"),
        end_width_ratio=ratio("Relative leaflet width at the ends of the rachis"),
    )
    _profile_model!(r,"AMAPSim.UniformCrown@1",ProfileModel{:cohort,:uniform},uniform)
    _profile_model!(r,"AMAPSim.UniformCrown@2",ProfileModel{:cohort,:uniform_ranked},(;
        uniform...,
        rank_at_full_opening=ModelParameterSpec(Bool;
            description="Start rank one at complete unfolding instead of its onset"),
    ))
    _profile_model!(r,"AMAPSim.SpinoseCrown@1",ProfileModel{:cohort,:spinose},(
        end_length_ratio=ratio("Relative leaflet length at the ends of the rachis"),
        end_width_ratio=ratio("Relative leaflet width at the ends of the rachis"),
        spine_pairs=number("Spine pairs along a petiole"),
        basal_spine_m=positive("Length of basal spines","m"),
        distal_spine_m=positive("Length of distal spines","m"),
        stub_ratio=ratio("Length of retained petiole bases relative to stem radius"),
        pinna_drop_deg=positive("Typical leaflet drop at full opening","deg"),
        mature_site=number("Insertion of the first full-sized cohort"),
        retention_rate=ratio("Fronds retained per opening until the mature crown is full"),
    ))
    grouped = (
        height_profile=series("Cumulative relative stem heights by insertion, oldest first"),
        rachis_profile=series("Relative mature rachis lengths by insertion, oldest first"),
        fresh_masses_kg=series("Fresh rachis mass by insertion, oldest first","kg"),
        inclination_profile=series("Relative inclination of petiole bases, youngest rank first"),
        join_profile=series("Relative inclination at the rachis junction, youngest rank first"),
        length_profile=series("Relative maximum leaflet lengths by insertion, oldest first"),
        width_profile=series("Relative maximum leaflet widths by insertion, oldest first"),
        density_profile=series("Relative leaflet counts per side by insertion, oldest first"),
        spacing_shape=positive("Position transform along the rachis"),
        group_offset=ratio("Within-group offset as a fraction of mean spacing"),
        pinna_length=series("Relative proximal length, distal length and position of peak"),
        pinna_width=series("Relative proximal width, distal width and position of peak"),
        upper_frequency=series("Frequency of raised pinnae along the rachis"),
        lower_frequency=series("Frequency of lowered pinnae along the rachis"),
        axial_base_deg=positive("Proximal leaflet angle","deg"),
        axial_tip_deg=positive("Distal leaflet angle","deg"),
        axial_slope=ModelParameterSpec(Float64;unit="deg",description="Initial angle slope"),
        pinna_drop_deg=positive("Typical leaflet drop at full opening","deg"),
        stub_ratio=ratio("Length of retained petiole bases relative to stem radius"),
    )
    _profile_model!(r,"AMAPSim.PinnateCohorts@1",ProfileModel{:cohort,:grouped},grouped)
    _profile_model!(r,"AMAPSim.PinnateCohorts@2",ProfileModel{:cohort,:ranked_tip},(;
        grouped...,
        rank_at_full_opening=ModelParameterSpec(Bool;
            description="Start rank one at complete unfolding instead of its onset"),
        tip_declinations_deg=series("Rachis tip angles from vertical by current rank, youngest first","deg"),
        curvature_shape=ModelParameterSpec(Float64;minimum=nextfloat(-1.0),unit="1",
            description="Concentration of prescribed bending near the rachis base"),
    ))
    _profile_model!(r,"AMAPSim.PendantCluster@1",ProfileModel{:bunch,:pendant},(
        first_rank=number("First rank at which the cluster starts to develop"),
        last_rank=number("Last retained cluster rank"),
        first_site=number("First insertion supporting a cluster, from the base"),
        bunch_interval=number("Distance between reproductive insertions"),
        bunch_duration=positive("Time from first eligible rank to full fruit size","development_time"),
        stalk_reach_m=positive("Horizontal reach of the curved fruit stalk","m"),
        cluster_radius_m=positive("Outer radius of the fruit-bearing strands","m"),
        strand_drop_m=positive("Vertical distance to the longest strand tip","m"),
        strands=ModelParameterSpec(Int; minimum=1,maximum=160,unit="count",description="Retained strands"),
        fruits_per_strand=ModelParameterSpec(Int; minimum=1,maximum=64,unit="count",description="Fruits on each strand"),
        fruit_length_m=positive("Length of a full-sized fruit","m"),
        fruit_radius_m=positive("Equatorial fruit radius","m"),
        fruit_material=ModelParameterSpec(Symbol; allowed=(:fruit,:husk,:fiber,:pollen),
            description="Display material of a full-sized fruit"),
    ))
    _profile_model!(r,"AMAPSim.AxillaryCluster@1",ProfileModel{:bunch,:cluster},(
        first_rank=number("First frond rank with a fruit cluster"),
        last_rank=number("Last frond rank with a fruit cluster"),
        bunch_interval=number("Attach a cluster every N insertions"),
        bunch_onset=positive("Earliest time with fruit clusters","development_time"),
        bunch_duration=positive("Expansion after first eligible rank","development_time"),
        fruits_per_cluster=number("Fruits per cluster"),
        cluster_radius_m=positive("Fruit attachment radius","m"),
        fruit_length_m=positive("Length of one fruit","m"),
        fruit_radius_m=positive("Equatorial fruit radius","m"),
    ))
end

function _check_cohort(models)
    c = models.cohort
    if haskey(c,:spine_pairs)
        c.retention_rate > 0 || throw(ArgumentError("A positive retention rate is required"))
        c.pinna_drop_deg <= 180 || throw(ArgumentError("Leaflet drop cannot exceed 180 degrees"))
    end
    haskey(c,:end_length_ratio) && return  # Both ratios are checked by the registry.
    for name in (:height_profile,:rachis_profile,:fresh_masses_kg,:inclination_profile,
                 :join_profile,:length_profile,:width_profile,:density_profile)
        _check_series(c[name],String(name))
    end
    n = length(c.rachis_profile)
    n <= models.shape.sites && all(k->length(c[k])==n,
        (:fresh_masses_kg,:length_profile,:width_profile,:density_profile)) ||
        throw(ArgumentError("Incompatible frond cohort lengths"))
    length(c.inclination_profile)==length(c.join_profile) ||
        throw(ArgumentError("Incompatible rank angle series"))
    if haskey(c,:tip_declinations_deg)
        length(c.tip_declinations_deg)==length(c.join_profile) ||
            throw(ArgumentError("Provide one tip angle for each junction angle"))
        all(x->x isa Real && !(x isa Bool) && 0<=x<=180, c.tip_declinations_deg) ||
            throw(ArgumentError("Rachis tip declinations must be between 0 and 180 degrees"))
    end
    length(c.height_profile)==models.shape.sites && last(c.height_profile)≈1 &&
        all(>(0),diff(c.height_profile)) ||
        throw(ArgumentError("Stem heights must strictly increase to one over all sites"))
    for name in (:upper_frequency,:lower_frequency,:pinna_length,:pinna_width)
        _check_series(c[name],String(name);probability=true)
    end
    length(c.upper_frequency)==length(c.lower_frequency) &&
        all(x->x<=1,c.upper_frequency.+c.lower_frequency) ||
        throw(ArgumentError("Incompatible leaflet frequency series"))
    all(v->length(v)==3 && 0<last(v)<1, (c.pinna_length,c.pinna_width)) ||
        throw(ArgumentError("Leaflet profiles require three fractions with an interior maximum"))
    c.group_offset < 0.5 || throw(ArgumentError("Leaflet group offset must be below half a spacing"))
    all(x->x*models.shape.leaflets_per_side <= 4096,c.density_profile) ||
        throw(ArgumentError("Too many leaflet pairs for the selected cohort"))
end

# The field clock refers to insertion identity, even after pruning. The
# reference vectors remain intact for inspection and parameter changes.
function _check_juvenile_allometry(models)
    c = get(models, :cohort, nothing)
    (!isnothing(c) && haskey(c, :rachis_profile)) ||
        throw(ArgumentError("JuvenileAllometry requires PinnateCohorts"))
    a, s = models.allometry, models.shape
    x = c.rachis_profile
    a.prior_sites < s.sites && a.last_juvenile_site < a.resume_site <= s.sites-a.prior_sites ||
        throw(ArgumentError("Require last_juvenile_site < resume_site ≤ sites − prior_sites"))
    stopsite = a.prior_sites+a.resume_site
    length(x) == s.sites && all(>(0), diff(x[1:stopsite])) && issorted(x) ||
        throw(ArgumentError("Rachis lengths must increase through the juvenile anchor and may plateau thereafter"))
    lo = x[max(1,a.prior_sites)] * s.rachis_length_m
    hi = x[a.prior_sites+a.resume_site] * s.rachis_length_m
    stop = a.first_length_m + (a.last_juvenile_site-1)*a.increment_m
    lo <= a.first_length_m && stop <= hi ||
        throw(ArgumentError("Juvenile lengths must lie within the reference table without shortening at either join"))
    return nothing
end

function _juvenile_cohort(c, s, a)
    # Interpolate dependent traits at the new length, not at the current
    # rank. Keep all other tables (stem, angles, exposure, etc.) untouched.
    x = c.rachis_profile
    target = Float64.(x)
    stop = a.first_length_m + (a.last_juvenile_site-1)*a.increment_m
    anchor = x[a.prior_sites+a.resume_site]*s.rachis_length_m
    indices = a.prior_sites+1:a.prior_sites+a.resume_site-1
    for j in indices
        i = j-a.prior_sites
        length_m = if i <= a.last_juvenile_site
            a.first_length_m + (i-1)*a.increment_m
        else
            w = (i-a.last_juvenile_site)/(a.resume_site-a.last_juvenile_site)
            (1-w)*stop + w*anchor
        end
        target[j] = clamp(length_m/s.rachis_length_m, first(x), last(x))
    end
    # Later cohorts may share a mature size. Interpolate only up to the anchor.
    reference = x[1:a.prior_sites+a.resume_site]
    function transfer(v)
        y = Float64.(v)
        for j in indices
            k = clamp(searchsortedlast(reference,target[j]),1,length(reference)-1)
            t = (target[j]-x[k])/(x[k+1]-x[k])
            y[j] = (1-t)*v[k] + t*v[k+1]
        end
        return y
    end
    return merge(c, (;rachis_profile=target, fresh_masses_kg=transfer(c.fresh_masses_kg),
        length_profile=transfer(c.length_profile), width_profile=transfer(c.width_profile),
        density_profile=transfer(c.density_profile)))
end

function _check_curvature(models, mode)
    rest = haskey(models, :rest_shape)
    (rest || haskey(models, :curvature)) || return
    haskey(models, :cohort) && haskey(models.cohort, :curvature_shape) ||
        throw(ArgumentError("OpeningCurvature and RachisRestShape require PinnateCohorts@2"))
    if rest
        mode === :gravity || throw(ArgumentError("RachisRestShape requires gravity bending"))
    elseif mode !== :prescribed
        throw(ArgumentError("OpeningCurvature requires prescribed bending or RachisRestShape with gravity bending"))
    end
end

function _check_pinnate_development(models)
    _check_curvature(models, models.rachis.mode)
    if haskey(models, :frond_posture)
        m = models.frond_posture
        haskey(models,:inclination) && models.expansion.opening_initial < 1 ||
            throw(ArgumentError("FrondPosture requires ExpandingInclination and a partial initial opening"))
        if m.rest_span != 1 || m.rest_shift_deg != 0
            haskey(models,:rest_shape) && haskey(models.rest_shape,:initial_drop_deg) ||
                throw(ArgumentError("Changing unloaded posture requires RachisRestShape@2"))
            abs(models.rest_shape.rest_drop_deg+m.rest_shift_deg) <= 90 ||
                throw(ArgumentError("Shifted unloaded tip drop must lie in [-90,90] degrees"))
        end
        w = m.posture_weights
        !isempty(w) && all(x -> x isa Real && !(x isa Bool) && 0 <= x <= 1, w) ||
            throw(ArgumentError("Supply at least one posture weight in [0,1]"))
    end
    if haskey(models, :axial_lengths)
        for key in (:rachis_factors,:petiole_factors)
            xs = models.axial_lengths[key]
            length(xs) in (1,models.shape.sites) &&
                all(x -> x isa Real && !(x isa Bool) && isfinite(x) && x>0, xs) ||
                throw(ArgumentError("Supply one positive $key multiplier or one per site"))
        end
    end
    if haskey(models, :departure)
        for key in (:bearing_offsets_deg,:lateral_peaks_deg)
            xs = models.departure[key]
            length(xs) in (1,models.shape.sites) &&
                all(x -> x isa Real && !(x isa Bool) && abs(x)<90, xs) ||
                throw(ArgumentError("Supply one signed $key angle or one per site, strictly between -90 and 90 degrees"))
        end
    end
    if haskey(models,:rachis_mass) || haskey(models,:rachis_sections)
        haskey(models,:attachment) && haskey(models,:cohort) && models.rachis.mode===:gravity ||
            throw(ArgumentError("RachisMass and RachisSections require attachment, cohort and gravity mode"))
        if haskey(models,:rachis_sections)
            a = models.rachis_sections
            for key in (:width_factors,:height_factors)
                _check_series(a[key],String(key))
                length(a[key]) in (5,5*length(models.cohort.rachis_profile)) ||
                    throw(ArgumentError("Supply five $key per profile or per cohort"))
            end
        end
    end
    if haskey(models,:stiffness)
        _check_series(models.stiffness.elastic_factors,"elastic_factors")
        models.rachis.mode === :gravity ||
            throw(ArgumentError("RachisStiffness requires gravity bending"))
    end
    haskey(models, :allometry) && _check_juvenile_allometry(models)
    if haskey(models,:mechanics) && models.rachis.mode !== :gravity
        throw(ArgumentError("RachisMechanics requires mode=gravity"))
    end
    if haskey(models,:loading)
        models.rachis.mode === :gravity ||
            throw(ArgumentError("LateralLoad requires mode=gravity"))
        load = models.loading
        for key in (:left_fractions,:lever_multipliers,:normal_ratios)
            length(load[key]) in (1,4) ||
                throw(ArgumentError("Supply one $key or one per nonempty rachis interval (4)"))
        end
        _check_series(load.left_fractions,"left_fractions";probability=true)
        _check_series(load.lever_multipliers,"lever_multipliers")
        all(x->x isa Real && !(x isa Bool) && isfinite(x),load.normal_ratios) ||
            throw(ArgumentError("Supply finite signed normal offsets"))
    end
    if haskey(models,:roll)
        a = models.roll
        for key in (:base_roll_deg,:tip_roll_deg)
            v = a[key]
            length(v) in (1,models.shape.sites) &&
                all(x -> x isa Real && !(x isa Bool) && -180 <= x <= 180,v) ||
                throw(ArgumentError("Supply a single $key or a signed angle per site in [-180,180]"))
        end
        for key in (:base_roll_fractions,:tip_roll_fractions)
            _check_series(a[key],String(key);probability=true)
        end
    end
    if haskey(models,:petiole) && haskey(models.petiole,:enclosed_fractions)
        xs = models.petiole.length_fractions
        ys = models.petiole.enclosed_fractions
        _check_series(xs,"length_fractions")
        _check_series(ys,"enclosed_fractions";probability=true)
        length(xs)==length(ys) && issorted(xs) && last(xs)<=1 && maximum(ys)<1 ||
            throw(ArgumentError("Use matching rank tables, nondecreasing length fractions up to one and enclosed fractions below one"))
    elseif haskey(models,:petiole)
        xs = models.petiole.exposed_fractions
        _check_series(xs,"exposed_fractions")
        issorted(xs) && last(xs)<=1 || throw(ArgumentError("Exposure must increase towards older ranks up to one"))
    end
    if haskey(models,:attachment)
        a = models.attachment
        _check_series(a.snag_dimensions_m,"snag_dimensions_m")
        length(a.snag_dimensions_m)==3 && a.min_apex_ratio>0 ||
            throw(ArgumentError("Supply three cut-base dimensions and a positive minimum apex ratio"))
    end
    if haskey(models,:pinna_profile)
        profile = models.pinna_profile
        profile.lateral_mass===:planform && !haskey(models,:rachis_mass) &&
            throw(ArgumentError("Planform-dependent lateral masses require RachisMass"))
        xs = profile.positions
        real_value(v) = v isa Real && !(v isa Bool) && isfinite(v)
        length(xs)>=2 && all(real_value,xs) && first(xs)==0 && last(xs)==1 &&
            all(i -> xs[i-1]<xs[i], 2:length(xs)) ||
            throw(ArgumentError("PinnaProfile positions must increase strictly from 0 to 1"))
        for key in (:length_factors,:axial_factors,:plane_factors,:plane_offsets_deg,:drop_factors)
            values = profile[key]
            length(values)==length(xs) && all(real_value,values) &&
                all(v -> key===:plane_offsets_deg ? abs(v)<=90 :
                         key===:length_factors ? v>0 : v>=0, values) ||
                throw(ArgumentError("Invalid PinnaProfile $key at position knots"))
        end
        length(profile.site_weights) in (1,models.shape.sites) &&
            all(v -> real_value(v) && 0<=v<=1,profile.site_weights) ||
            throw(ArgumentError("Supply one PinnaProfile weight in [0,1] or one per site"))
    end
    if haskey(models,:pinna)
        for k in (:peak_positions,:beta_scales)
            xs = models.pinna[k]
            _check_series(xs,String(k))
            length(xs)==2 && all(<(1),xs) ||
                throw(ArgumentError("Supply two $k values between zero and one"))
        end
    end
    if haskey(models,:support) && haskey(models,:cohort) && haskey(models.cohort,:spine_pairs)
        throw(ArgumentError("FrondSupport does not yet support petiole spines"))
    end
    if haskey(models,:establishment)
        ratios = models.establishment.basal_diameter_ratios
        _check_series(ratios,"basal_diameter_ratios")
        length(ratios)==models.shape.sites+1 && issorted(ratios) && last(ratios)<=1 ||
            throw(ArgumentError("Expected nondecreasing basal ratios in (0,1] from site zero through sites"))
    end
    if haskey(models,:frond_longevity)
        m = models.frond_longevity
        a,b = m.ageing_times,m.ageing_rates
        valid_age(v) = v isa Real && !(v isa Bool) && isfinite(v) && v >= 0
        !isempty(a) && length(a)==length(b) && all(valid_age,a) && all(valid_age,b) &&
            first(a)==0 && all(>(0),diff(a)) ||
            throw(ArgumentError("Pair increasing ageing times from zero with nonnegative relative rates"))
    end
    if haskey(models,:pruning)
        a,b = models.pruning.prune_at,models.pruning.keep_open
        valid(v) = v isa Integer && !(v isa Bool)
        !isempty(a) && length(a)==length(b) && all(valid,a) && all(valid,b) &&
            issorted(a) && allunique(a) &&
            all(i -> 2<=b[i]<a[i]<=models.shape.sites && b[i]<=models.shape.crown_size, eachindex(a)) ||
            throw(ArgumentError("Pair increasing opening indices with retained counts from 2 to the crown limit, below the opening index"))
    end
end
