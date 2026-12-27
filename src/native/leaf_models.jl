# Parameter schemas belong to the registry so CLI, editor and Julia agree.
struct LeafModel{Slot,Kind,P} <: AbstractLeafModel{Slot}
    values::P
end
LeafModel{S,K}(v) where {S,K} = LeafModel{S,K,typeof(v)}(v)
_leaf_slot(::Type{<:AbstractLeafModel{S}}) where {S} = S

function _leaf_model!(r, reference, T, schema)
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
    series(label, unit) = ModelParameterSpec(AbstractVector; unit, description=label)
    _leaf_model!(r, "AMAPSim.Expansion@1", LeafModel{:expansion,:development}, (
        duration=measure("development_time", "Time to reach the final length"),
        initial=measure("fraction", "Length fraction at emission"; maximum=1.0, default=0.4),
        opening_duration=measure("development_time", "Time to unfold the leaflets"),
        opening_initial=measure("fraction", "Initial opening"; minimum=0.0, maximum=1.0, default=0.08),
        opening_delay=measure("development_time", "Delay before unfolding"; minimum=0.0, default=0.0),
    ))
    _leaf_model!(r, "AMAPSim.PinnateLeaf@1", LeafModel{:shape,:pinnate}, (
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
    _leaf_model!(r, "PlantGeom.BendAxis@1", LeafModel{:rachis,:bending}, (
        mode=ModelParameterSpec(Symbol; allowed=(:prescribed,:planar,:vpalm,:balanced),
            description="Posture model for the same unloaded geometry"),
        twist_deg=angle("Prescribed tip twist at full opening"),
        rigidity_nm2=measure("N m^2", "Effective bending stiffness for the planar beam"),
        load_n_m=measure("N/m", "Weight per unit length at maturity"; minimum=0.0),
        elastic_modulus_pa=measure("Pa", "Young's modulus for spatial bending"),
        shear_modulus_pa=measure("Pa", "Shear modulus for spatial torsion"),
        taper=measure("1", "Cubic taper coefficient"; minimum=nextfloat(-1.0)),
    ))
    _leaf_model!(r, "AMAPSim.RankedBlade@1", LeafModel{:shape,:ranked}, (
        lengths_m=series("Lengths by insertion from the base, starting at 1", "m"),
        widths_m=series("Maximum widths by insertion from the base, starting at 1", "m"),
        bend_deg=angle("Prescribed tip bend"),
    ))
    _leaf_model!(r, "AMAPSim.SimpleLeaf@1", LeafModel{:shape,:simple}, (
        blade_cm=series("Blade lengths by physiological age and rank from the apex", "cm"),
        areas_cm2=series("Lamina areas on the same grid", "cm^2"),
        retention=series("Retention probabilities on the same grid", "fraction"),
        length_ratio=measure("1", "Total length divided by blade length"),
        area_factor=measure("1", "Area divided by blade length times width"; maximum=1.0),
        bend_deg=angle("Prescribed tip bend"),
        stage=count("Development stage of the observations"),
        seed_offset=ModelParameterSpec(Int; minimum=0, description="Offset for a separate retention stream"),
    ))
    return r
end

"""List discoverable model references, optionally restricting them to a botanical organ."""
function available_models(organ=nothing; registry=profile_registry())
    return [m.reference for m in registered_models(registry) if isnothing(organ) ||
        (organ === :Leaf && m.model_type <: AbstractLeafModel)]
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
    leaf = m.model_type <: AbstractLeafModel
    return (; reference=text, organ=leaf ? "Leaf" : nothing,
            slot=leaf ? String(_leaf_slot(m.model_type)) : nothing,
            parameters=[_describe_field(k, s) for (k,s) in pairs(m.parameters)])
end

function _check_series(xs, name; probability=false)
    xs isa AbstractVector && !isempty(xs) || throw(ArgumentError("$name must be a non-empty array"))
    for v in xs
        v isa Real && !(v isa Bool) && isfinite(v) &&
            (probability ? 0 <= v <= 1 : v > 0) || throw(ArgumentError("Invalid $name value $v"))
    end
end

function _check_leaf_models(models, shape)
    if shape isa LeafModel{:shape,:pinnate}
        all(k -> haskey(models, k), (:expansion, :rachis)) ||
            throw(ArgumentError("PinnateLeaf requires both Leaf.expansion and Leaf.rachis"))
        return
    end
    length(models) == 1 || throw(ArgumentError("Only PinnateLeaf accepts opening and rachis models"))
    s = models.shape
    if shape isa LeafModel{:shape,:ranked}
        _check_series(s.lengths_m, "lengths_m")
        _check_series(s.widths_m, "widths_m")
        length(s.lengths_m) == length(s.widths_m) ||
            throw(ArgumentError("Blade lengths and widths must use the same ranks"))
    elseif shape isa LeafModel{:shape,:simple}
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
