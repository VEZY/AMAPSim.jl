# Allometry changes a detached plant, never the source status or stochastic stream.
function _profile_blade!(leaf, length_cm, width_cm)
    leaf[:Length] = length_cm
    leaf[:Width] = width_cm
    leaf[:Thickness] = 0.045 * width_cm
end

function _profile_prototypes!(shape::ProfileModel{:shape,:ranked}, topology, plant)
    s = shape.values
    for node in traverse(topology.plant, identity)
        symbol(node) === :Leaf || continue
        i = Int(node[:BearerAxisInternodeIndex])
        i in eachindex(s.lengths_m) || throw(ArgumentError("No dimensions for blade at rank $i"))
        _profile_blade!(node, 100 * s.lengths_m[i], 100 * s.widths_m[i])
    end
    return Dict(:Leaf => PlantGeom.organ_prototype(:cereal; bend=s.bend_deg))
end

function _profile_prototypes!(shape::ProfileModel{:shape,:simple}, topology, plant)
    s = shape.values
    time = PlantSimEngine.model_status(plant.result.model, plant.result.topology.plant).development_time
    time == s.stage || throw(ArgumentError(
        "Leaf observations apply only at stage $(s.stage), got development time $time"))
    nodes = collect(traverse(topology.plant, identity))
    by_id = Dict(node_id(n) => n for n in nodes)
    leaves = sort!(filter(n -> symbol(n) === :Leaf, nodes); by=node_id)
    last_site = Dict{Int,Int}()
    for n in leaves
        id = Int(n[:BearerAxisID])
        last_site[id] = max(Int(n[:BearerAxisInternodeIndex]), get(last_site, id, 0))
    end
    rng = Xoshiro(plant.result.seed + UInt64(s.seed_offset))
    for n in leaves
        bearer = by_id[n[:BearerInternodeID]]
        a = Int(bearer[:PhysiologicalAge])
        a in eachindex(s.blade_cm) || throw(ArgumentError("No leaf data for physiological age $a"))
        # The last measured rank represents the tail of each age class.
        rank = last_site[n[:BearerAxisID]] - Int(n[:BearerAxisInternodeIndex]) + 1
        i = min(rank, length(s.blade_cm[a]))
        blade, area = s.blade_cm[a][i], s.areas_cm2[a][i]
        retained = rand(rng) < s.retention[a][i] && organ_is_active(n)
        n[:CrownRetained] = retained
        n[:EstimatedLeafAreaCm2] = retained ? area : 0.0
        retained || (n[:OrganState] = :abscised)
        _profile_blade!(n, blade * s.length_ratio, area / (s.area_factor * blade))
    end
    return Dict(:Leaf => PlantGeom.organ_prototype(:broadleaf; bend=s.bend_deg))
end

_profile_prototypes!(::ProfileModel{:shape,:foliage}, topology, plant) =
    Dict(:Leaf=>PlantGeom.organ_prototype(:broadleaf))

function build_geometry!(p::ProfiledPlant; kwargs...)
    p.frame = nothing
    topology = deepcopy(p.result.topology)
    shape = p.profile.shape
    if isnothing(shape)
        build_geometry!(topology; parameters=p.result.parameters, kwargs...)
    else
        shape isa Union{ProfileModel{:shape,:pinnate},_TilleringShape,_SheathingShape} && throw(ArgumentError(
            "This profile uses a detached assembly. Use profile_geometry instead of native OPF."))
        haskey(kwargs,:organ_prototypes) && throw(ArgumentError(
            "The leaf model already defines its prototype"))
        prototypes = _profile_prototypes!(shape, topology, p)
        haskey(p.profile.models,:branch) && _woody_prepare!(topology,p)
        PlantGeom.bump_scene_version!(topology.scene)
        build_geometry!(topology; parameters=p.result.parameters, organ_prototypes=prototypes, kwargs...)
    end
    p.frame = topology
    p.frame_step = PlantSimEngine.current_step(p.result.simulation)
    return p
end

function _current_frame(p::ProfiledPlant)
    if isnothing(p.frame) || p.frame_step != PlantSimEngine.current_step(p.result.simulation)
        build_geometry!(p)
    end
    return p.frame
end

geometry_table(p::ProfiledPlant; kwargs...) = geometry_table(_current_frame(p); kwargs...)
function write_plant(path::AbstractString, p::ProfiledPlant; format=nothing, kwargs...)
    topology = _plant_io_format(path, format) === :opf ? _current_frame(p) : p.result.topology
    return write_plant(path, topology; format, kwargs...)
end

"""
    profile_geometry(plant::ProfiledPlant; bending=nothing, kwargs...)

Build a new visual tree from the current state without advancing growth.
A visual tree can be passed to PlantGeom. Native organ dimensions use cm.
Specialized compound leaves can supply a detached assembly.
For simple broad leaves, `foliage_detail=:canopy` reduces blade tessellation
and omits the raised midrib in distant views. The default is `:full`.
"""
function profile_geometry(plant::ProfiledPlant; bending=nothing, kwargs...)
    return profile_geometry(plant.profile.shape, plant; bending, kwargs...)
end

function profile_geometry(shape, plant::ProfiledPlant; bending=nothing, detailed=true,
                          foliage_detail=:full, kwargs...)
    isnothing(bending) || throw(ArgumentError("This leaf does not support a bending override"))
    foliage_detail in (:full,:canopy) || throw(ArgumentError("Use :canopy or :full for foliage_detail"))
    if foliage_detail === :canopy
        models = plant.profile.models
        detailed && haskey(models,:branch) && !haskey(models,:division) ||
            throw(ArgumentError("The canopy approximation requires simple broad leaves"))
    end
    build_geometry!(plant; kwargs...)
    scene = plant.frame.scene
    models = plant.profile.models
    if detailed && (haskey(models, :culm) || haskey(models, :branch))
        # A visual part must never enter the export topology or event trace.
        scene = deepcopy(scene)
        haskey(models,:culm) && _grass_geometry!(scene,plant)
        haskey(models,:branch) && _woody_geometry!(scene,plant; foliage_detail)
        PlantGeom.bump_scene_version!(scene)
    end
    return scene
end
