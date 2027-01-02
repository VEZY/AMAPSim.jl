# Parameter schemas belong to the registry so CLI, editor and Julia agree.
const _PROFILE_ORGANS = (shape=:Leaf, expansion=:Leaf, rachis=:Leaf, cohort=:Leaf,
                         surface=:Leaf, orientation=:Leaf, branch=:Axis, culm=:Internode,
                         establishment=:Internode, pruning=:Leaf, frond_longevity=:Leaf, allometry=:Leaf, deployment=:Leaf, inclination=:Leaf,
                         frond_posture=:Leaf, curvature=:Leaf, rest_shape=:Leaf, stiffness=:Leaf,
                         rachis_mass=:Leaf, rachis_sections=:Leaf, axial_lengths=:Leaf, departure=:Leaf,
                         attachment=:Leaf, support=:Leaf, pinna=:Leaf, pinna_profile=:Leaf, petiole=:Leaf, roll=:Leaf, loading=:Leaf, mechanics=:Leaf,
                         ear=:Ear, panicle=:Panicle, bunch=:Infructescence,
                         division=:Leaf, transition=:Leaf, cluster=:Cluster, head=:Head,
                         leader=:Axis, posture=:Leaf, outline=:Leaf, longevity=:Leaf, management=:Axis,
                         bearing=:Axis, spray=:Leaf, crown=:Axis, branching=:Axis, growth=:Axis,
                         coordination=:Axis)
struct ProfileModel{Slot,Kind,P} <: AbstractProfileModel{Slot}
    values::P
end
ProfileModel{S,K}(v) where {S,K} = ProfileModel{S,K,typeof(v)}(v)
_profile_slot(::Type{<:AbstractProfileModel{S}}) where {S} = S

function _profile_model!(r, reference, T, schema)
    register_model!(r, reference, T; parameters=schema, construct=T, extract=m -> m.values)
end

"""
    profile_registry()

Construct the profile palette. The version-1 scene editor keeps its own
default palette. Both use the same registry, coercion and range checking API.
"""
function profile_registry()
    r = ModelRegistry()
    measure(unit, description; minimum=nextfloat(0.0), kw...) =
        ModelParameterSpec(Float64; unit, description, minimum, kw...)
    metres(label) = measure("m", label)
    angle(label) = measure("deg", label; minimum=-180.0, maximum=180.0)
    count(label, minimum=1) = ModelParameterSpec(Int; minimum, unit="count", description=label)
    bearer = (
        branch_production=count("One-based lateral production index for branch emission"),
        bearer_age_knots=ModelParameterSpec(AbstractVector; unit="development_time",
            description="Local age of the bearing axis at the branch decision"),
        bearer_age_factors=ModelParameterSpec(AbstractVector; unit="fraction",
            description="Axillary probability multipliers at the local ages"),
        bearer_rank_knots=ModelParameterSpec(AbstractVector; unit="rank",
            description="Insertion rank of the bearer on its parent, zero for the main axis"),
        bearer_rank_factors=ModelParameterSpec(AbstractVector; unit="fraction",
            description="Axillary probability multipliers at the insertion ranks"),
    )
    _profile_model!(r, "AMAPSim.BearerBranching@1", ProfileModel{:branching,:bearer}, bearer)
    series(label, unit) = ModelParameterSpec(AbstractVector; unit, description=label)
    response(label) = ModelParameterSpec(Float64; unit="1", description=label, default=0.)
    growth = (
        growth_age=count("Initial physiological age of target axes"),
        growth_unit_knots=series("Growth unit indices, starting at unit 2", "rank"),
        growth_rate_factors=series("Rhythm relative to FPA initialization", "fraction"),
        rate_response=response("Log rhythm per unit of axis signal at renewal"),
        length_response=response("Log internode length per unit of signal at emission"),
        blade_response=response("Log blade area per unit of signal at bearer emission"),
        branch_response=response("Probit shift per unit of external signal"),
        length_log_sd=measure("1", "Within-axis log length residual SD"; minimum=0., default=0.),
        blade_log_sd=measure("1", "Independent log blade area residual SD per site"; minimum=0., default=0.),
        blade_elasticity=response("Log blade area response to local log length residual"),
    )
    _profile_model!(r, "AMAPSim.AxisGrowth@1", ProfileModel{:growth,:axis}, growth)
    unit_growth = (;
        growth...,
        length_unit_knots=series("Growth unit indices for internode length, starting at unit 1", "rank"),
        length_unit_factors=series("Mean length relative to FPA per growth unit", "fraction"),
        axis_length_log_sd=series("Log length SD shared by axis, evaluated per growth unit", "1"),
    )
    _profile_model!(r, "AMAPSim.AxisGrowth@2", ProfileModel{:growth,:units}, unit_growth)
    _profile_model!(r, "AMAPSim.AxisGrowth@3", ProfileModel{:growth,:plant_units}, (;
        unit_growth...,
        plant_length_log_sd=series("Log length SD shared by plant, evaluated per growth unit", "1"),
    ))
    site = (;
        bearer...,
        branch_site_knots=series("One-based internode ranks on the bearing axis", "rank"),
        branch_site_factors=series("Axillary probability multipliers at the local sites", "fraction"),
    )
    _profile_model!(r, "AMAPSim.BearerBranching@2", ProfileModel{:branching,:site}, site)
    vigor = (;
        site...,
        plant_vigor_share=measure("fraction", "Latent probit variance shared across the plant";
                                   minimum=0.0, maximum=prevfloat(1.0)),
        axis_vigor_share=measure("fraction", "Additional variance shared on a bearing axis";
                                  minimum=0.0, maximum=prevfloat(1.0)),
        whorl_vigor_share=measure("fraction", "Variance shared by bearers at one parent internode";
                                  minimum=0.0, maximum=prevfloat(1.0), default=0.0),
    )
    _profile_model!(r, "AMAPSim.BearerBranching@3", ProfileModel{:branching,:vigor}, vigor)
    bud_break = (;
        vigor...,
        branch_site_knots=ModelParameterSpec(AbstractVector; unit="rank", default=[1],
            description="One-based internode ranks on the bearing axis"),
        branch_site_factors=ModelParameterSpec(AbstractVector; unit="fraction", default=[1.0],
            description="Axillary probability multipliers at the local sites"),
        plant_vigor_share=measure("fraction", "Shared plant variance"; minimum=0., maximum=prevfloat(1.), default=0.),
        axis_vigor_share=measure("fraction", "Shared bearer variance"; minimum=0., maximum=prevfloat(1.), default=0.),
        bud_break_probabilities=series("Conditional break at successive bearer growth-unit ends", "fraction"),
    )
    _profile_model!(r, "AMAPSim.BearerBranching@4", ProfileModel{:branching,:bud_break}, bud_break)
    unit_site = (;
        bud_break...,
        unit_site_knots=series("Realised internode ranks from the base of each growth unit", "rank"),
        unit_site_factors=series("Slot selection multipliers within a growth unit", "fraction"),
        bud_break_probabilities=ModelParameterSpec(AbstractVector; unit="fraction", default=[1.0],
            description="Conditional break at successive bearer growth-unit ends"),
    )
    _profile_model!(r, "AMAPSim.BearerBranching@5", ProfileModel{:branching,:unit_site}, unit_site)
    wave = (;
        unit_site...,
        unit_site_knots=ModelParameterSpec(AbstractVector; unit="rank", default=[1],
            description="Realised internode ranks from the base of each growth unit"),
        unit_site_factors=ModelParameterSpec(AbstractVector; unit="fraction", default=[1.0],
            description="Slot selection multipliers within a growth unit"),
        bud_break_probabilities=bud_break.bud_break_probabilities,
        bud_break_share=measure("fraction", "Latent release variance shared at each simultaneous growth-unit end";
                                minimum=0.0, maximum=prevfloat(1.0)),
    )
    _profile_model!(r, "AMAPSim.BearerBranching@6", ProfileModel{:branching,:wave}, wave)
    _profile_model!(r, "AMAPSim.BearerBranching@7", ProfileModel{:branching,:selection_wave}, (;
        wave...,
        bud_break_probabilities=unit_site.bud_break_probabilities,
        bud_break_share=measure("fraction", "Latent release variance shared at each simultaneous growth-unit end";
                                minimum=0.0, maximum=prevfloat(1.0), default=0.0),
        selection_wave_share=measure("fraction", "Latent selection variance shared at each simultaneous growth-unit end";
                                     minimum=0.0, maximum=prevfloat(1.0)),
    ))
    _profile_model!(r, "AMAPSim.Expansion@1", ProfileModel{:expansion,:development}, (
        duration=measure("development_time", "Time to reach the final length"),
        initial=measure("fraction", "Length fraction at emission"; maximum=1.0, default=0.4),
        opening_duration=measure("development_time", "Time to unfold the leaflets"),
        opening_initial=measure("fraction", "Initial opening"; minimum=0.0, maximum=1.0, default=0.08),
        opening_delay=measure("development_time", "Delay before unfolding"; minimum=0.0, default=0.0),
    ))
    _profile_model!(r, "AMAPSim.PinnateLeaf@1", ProfileModel{:shape,:pinnate}, (
        petiole_length_m=metres("Mature petiole length"),
        rachis_length_m=metres("Mature rachis length, excluding petiole"),
        leaflets_per_side=count("Leaflet pairs on the rachis"),
        leaflet_length_m=metres("Maximum leaflet length"),
        leaflet_width_m=metres("Maximum leaflet width"),
        leaflet_exponent=measure("1", "Leaflet taper exponent"),
        fold_deg=angle("Fold about the midrib"),
        droop_deg=angle("Distal droop in prescribed mode"),
        declination_deg=angle("Range of rachis insertion angles"),
        crown_size=count("Retained fronds", 2),
        stem_height_m=metres("Stem height at the reference stage"),
        stem_diameter_m=metres("Adult stem diameter"),
        sites=count("Leaf sites at the reference stage"),
    ))
    _profile_model!(r, "PlantGeom.BendAxis@1", ProfileModel{:rachis,:bending}, (
        mode=ModelParameterSpec(Symbol; allowed=(:prescribed,:planar,:vpalm,:balanced,:gravity),
            description="Use gravity for loaded equilibrium or prescribed for a drawing. Other modes replay earlier profiles."),
        twist_deg=angle("Legacy tip twist in prescribed views or initial material roll in spatial views"),
        rigidity_nm2=measure("N m^2", "Effective bending stiffness for the planar beam"),
        load_n_m=measure("N/m", "Weight per unit length at maturity"; minimum=0.0),
        elastic_modulus_pa=measure("Pa", "Young's modulus for spatial bending"),
        shear_modulus_pa=measure("Pa", "Shear modulus for spatial torsion"),
        taper=measure("1", "Cubic taper coefficient"; minimum=nextfloat(-1.0)),
    ))
    _profile_model!(r, "AMAPSim.RankedBlade@1", ProfileModel{:shape,:ranked}, (
        lengths_m=series("Lengths by insertion from the base, starting at 1", "m"),
        widths_m=series("Maximum widths by insertion from the base, starting at 1", "m"),
        bend_deg=angle("Prescribed tip bend"),
    ))
    _profile_model!(r, "AMAPSim.SimpleLeaf@1", ProfileModel{:shape,:simple}, (
        blade_cm=series("Blade lengths by physiological age and rank from the apex", "cm"),
        areas_cm2=series("Lamina areas on the same grid", "cm^2"),
        retention=series("Retention probabilities on the same grid", "fraction"),
        length_ratio=measure("1", "Total length divided by blade length"),
        area_factor=measure("1", "Area divided by blade length times width"; maximum=1.0),
        bend_deg=angle("Prescribed tip bend"),
        stage=count("Development stage of the observations"),
        seed_offset=ModelParameterSpec(Int; minimum=0, description="Offset for a separate retention stream"),
    ))
    _register_grass!(r)
    _register_tillering!(r)
    _register_sheathing!(r)
    _register_woody!(r)
    _register_management!(r)
    _register_bearing!(r)
    _register_broadleaf_parts!(r)
    _register_head!(r)
    _register_cohorts!(r)
    return r
end

"""List discoverable model references, optionally restricting them to a botanical organ."""
function available_models(organ=nothing; registry=profile_registry())
    return [m.reference for m in registered_models(registry) if isnothing(organ) ||
        (m.model_type <: AbstractProfileModel && _PROFILE_ORGANS[_profile_slot(m.model_type)] === organ)]
end

function _describe_field(name, s)
    required = _parameter_is_required(s)
    return (; name=String(name), type=string(s.value_type), s.unit, s.description, required,
            default=required ? nothing : s.default, s.minimum, s.maximum, s.allowed)
end

"""Describe a versioned model without constructing it or executing any simulation."""
function describe_model(ref; registry=profile_registry())
    text = String(ref)
    if !occursin('@', text)
        matches = filter(r -> split(first(split(r, '@')), '.')[end] == text, keys(registry))
        length(matches) == 1 || throw(ArgumentError("Use a unique versioned reference for $text"))
        text = only(matches)
    end
    m = get(registry.entries, _model_reference(text), nothing)
    isnothing(m) && throw(ArgumentError("Unknown model $text, see available_models()"))
    profile = m.model_type <: AbstractProfileModel
    return (; reference=text, organ=profile ? String(_PROFILE_ORGANS[_profile_slot(m.model_type)]) : nothing,
            slot=profile ? String(_profile_slot(m.model_type)) : nothing,
            parameters=[_describe_field(k, s) for (k,s) in pairs(m.parameters)])
end

function _check_series(xs, name; probability=false)
    xs isa AbstractVector && !isempty(xs) || throw(ArgumentError("$name must be a non-empty array"))
    for v in xs
        v isa Real && !(v isa Bool) && isfinite(v) &&
            (probability ? 0 <= v <= 1 : v > 0) || throw(ArgumentError("Invalid $name value $v"))
    end
end

const _TilleringShape = Union{ProfileModel{:shape,:tillering},ProfileModel{:shape,:nodding},
                               ProfileModel{:shape,:mixed_culm}}
const _SheathingShape = Union{ProfileModel{:shape,:sheathing},ProfileModel{:shape,:pendant}}

function _check_profile_models(models, shape)
    if shape isa _TilleringShape
        all(k -> k in (:shape,:posture,:outline),keys(models)) ||
            throw(ArgumentError("Only leaf posture and outline can accompany a tillering culm"))
        _check_tillering(shape)
        return _check_lamina_tables(models)
    elseif shape isa _SheathingShape
        length(models) == 1 || throw(ArgumentError(
            "A complete axis assembly must be the only organ model in the profile"))
        return _check_sheathing(shape)
    end
    if shape isa ProfileModel{:shape,:pinnate}
        all(k -> k in (:shape,:expansion,:rachis,:cohort,:bunch,:establishment,:pruning,:frond_longevity,:attachment,:support,:pinna,:pinna_profile,:petiole,:roll,:loading,:mechanics,:allometry,:deployment,:inclination,:frond_posture,:curvature,:rest_shape,:stiffness,:rachis_mass,:rachis_sections,:axial_lengths,:departure), keys(models)) ||
            throw(ArgumentError("Unsupported organ model for PinnateLeaf"))
        all(k -> haskey(models, k), (:expansion, :rachis)) ||
            throw(ArgumentError("PinnateLeaf requires both Leaf.expansion and Leaf.rachis"))
        haskey(models,:cohort) && _check_cohort(models)
        _check_pinnate_development(models)
        if haskey(models,:bunch)
            models.bunch.first_rank <= models.bunch.last_rank <= models.shape.crown_size ||
                throw(ArgumentError("Fruit cluster ranks must lie inside the retained crown"))
        end
        return
    end
    if shape isa ProfileModel{:shape,:ranked}
        all(k -> k in (:shape,:culm,:ear,:panicle), keys(models)) ||
            throw(ArgumentError("Only a culm and inflorescences can accompany RankedBlade"))
        if length(models)>1
            haskey(models,:culm) || throw(ArgumentError("An ear or panicle requires Internode.culm"))
            _check_grass(models)
        end
    elseif shape isa ProfileModel{:shape,:foliage} || length(models)>1
        all(k -> k in (:shape,:branch,:surface,:orientation,:division,:transition,:cluster,:head,:leader,:longevity,:management,:bearing,:spray,:crown,:coordination),keys(models)) ||
            throw(ArgumentError("Branch posture and blade surface must be provided together"))
        haskey(models,:bearing) && _check_bearing(models)
        haskey(models,:management) && _check_management(models.management)
        _check_woody(models)
        _check_broadleaf_parts(models)
        haskey(models, :head) && _check_head(models)
    end
    s = models.shape
    if shape isa ProfileModel{:shape,:ranked}
        _check_series(s.lengths_m, "lengths_m")
        _check_series(s.widths_m, "widths_m")
        length(s.lengths_m) == length(s.widths_m) ||
            throw(ArgumentError("Blade lengths and widths must use the same ranks"))
    elseif shape isa ProfileModel{:shape,:simple}
        n = length(s.blade_cm)
        n > 0 && n == length(s.areas_cm2) == length(s.retention) ||
            throw(ArgumentError("Inconsistent physiological ages in Leaf.shape"))
        for i in 1:n
            _check_series(s.blade_cm[i], "blade_cm[$i]")
            _check_series(s.areas_cm2[i], "areas_cm2[$i]")
            _check_series(s.retention[i], "retention[$i]"; probability=true)
            length(s.blade_cm[i]) == length(s.areas_cm2[i]) == length(s.retention[i]) ||
                throw(ArgumentError("Inconsistent ranks at physiological age $i"))
        end
    end
end
