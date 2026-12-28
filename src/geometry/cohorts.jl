# Additional organ models for pinnate crowns. Dimensions are fractions of the
# reference frond. One table is indexed by insertion, another by current rank.
function _register_cohorts!(r)
    series(label,unit="fraction") = ModelParameterSpec(AbstractVector; unit,description=label)
    positive(label,unit="1") = ModelParameterSpec(Float64;minimum=nextfloat(0.),unit,description=label)
    ratio(label) = ModelParameterSpec(Float64;minimum=0.,maximum=1.,unit="fraction",description=label)
    number(label) = ModelParameterSpec(Int; minimum=1,maximum=1024,unit="count",description=label)
    _profile_model!(r,"AMAPSim.UniformCrown@1",ProfileModel{:cohort,:uniform},(
        end_length_ratio=ratio("Relative leaflet length at the ends of the rachis"),
        end_width_ratio=ratio("Relative leaflet width at the ends of the rachis"),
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
    _profile_model!(r,"AMAPSim.PinnateCohorts@1",ProfileModel{:cohort,:grouped},(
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
