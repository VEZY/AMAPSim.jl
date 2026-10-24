"""Geometry preparation for the bounded, growing ecophysiology example."""
module DynamicLightGeometry

import AMAPSim
import MultiScaleTreeGraph
import PlantGeom
import PlantSimEngine

export DynamicSceneProvider, prepare_scene, source_roots, leaf_prototype

const CENTIMETRES_TO_METRES = 0.01

"""A small shared lamina; native Leaf dimensions scale each instance in cm."""
function leaf_prototype()
    reference = PlantGeom.lamina_refmesh(
        "dynamic_native_leaf";
        length=1.0,
        max_width=1.0,
        n_long=8,
        n_half=2,
    )
    return PlantGeom.RefMeshPrototype(
        reference; normalize=true, warn=false, length_axis=:x,
    )
end

function _positive_measure(value, label)
    value isa Real && !(value isa Bool) && isfinite(value) && value > 0 ||
        throw(ArgumentError("$label must be a finite positive length in cm"))
    converted = Float64(value)
    isfinite(converted) && converted > 0 || throw(ArgumentError(
        "$label cannot be represented as a finite positive Float64",
    ))
    return converted
end

function _domain(value)
    length(value) == 4 || throw(ArgumentError("domain needs four bounds in metres"))
    all(bound -> bound isa Real && !(bound isa Bool) && isfinite(bound), value) ||
        throw(ArgumentError("domain bounds must be finite real values in metres"))
    bounds = Tuple(Float64.(value))
    all(isfinite, bounds) && bounds[1] < bounds[3] && bounds[2] < bounds[4] ||
        throw(ArgumentError("domain needs increasing finite x/y bounds"))
    return bounds
end

function _materialize_metres!(plant)
    for node in MultiScaleTreeGraph.traverse(plant, identity)
        PlantGeom.has_geometry(node) || continue
        # Materialize the complete cm-space placement exactly once, then apply
        # the sole cm -> m conversion at the radiative scene boundary.
        mesh_cm = PlantGeom.refmesh_to_mesh(node)
        node[:type] = MultiScaleTreeGraph.symbol(node) === :Leaf ? "Leaf" : "Internode"
        node[:geometry] = PlantGeom.Geometry(
            ref_mesh=PlantGeom.RefMesh(
                "dynamic_component_$(MultiScaleTreeGraph.node_id(node))", mesh_cm,
            ),
            transformation=PlantGeom.scale3(CENTIMETRES_TO_METRES),
        )
    end
    return plant
end

function _prepare_scene(
    topology,
    parameters,
    organ_prototypes,
    geometry_seed,
    internode_sides,
    seed_stem_length_cm,
    seed_stem_diameter_cm,
    domain,
)
    AMAPSim.build_geometry!(
        topology;
        parameters,
        rng=AMAPSim.stochastic_stream(geometry_seed, :dynamic_geometry),
        internode_sides,
        cap_ends=true,
        organ_prototypes,
    )
    plant = deepcopy(topology.plant)
    MultiScaleTreeGraph.reparent!(plant, nothing)
    seed_stem_used = !any(PlantGeom.has_geometry, MultiScaleTreeGraph.traverse(plant, identity))
    if seed_stem_used
        # The AMAPSim seed has an existing registered scaffold Internode but
        # no developed geometry. This explicitly authored nonphotosynthetic
        # collar is an initial radiative condition, not a growth event or Leaf.
        # Its geometry exists only in the disposable radiative copy. It is
        # omitted once the plant has real organ geometry.
        seed_id = MultiScaleTreeGraph.node_id(topology.internode)
        seed_nodes = filter(MultiScaleTreeGraph.traverse(plant, identity)) do node
            MultiScaleTreeGraph.node_id(node) == seed_id
        end
        length(seed_nodes) == 1 || throw(ArgumentError(
            "the radiative seed collar requires the existing unique scaffold Internode",
        ))
        seed = only(seed_nodes)
        MultiScaleTreeGraph.symbol(seed) === :Internode || throw(ArgumentError(
            "the radiative seed collar owner must be an Internode",
        ))
        seed[:geometry] = PlantGeom.ExtrudedTubeGeometry(
            [(0.0, 0.0, 0.0), (0.0, 0.0, seed_stem_length_cm)];
            n_sides=internode_sides,
            radius=seed_stem_diameter_cm / 2,
            cap_ends=true,
        )
    end
    _materialize_metres!(plant)
    scene = PlantGeom.make_scene(
        domain=domain,
        source_path="AMAPSim bounded dynamic ecophysiology",
    ) do builder
        PlantGeom.add_plant!(
            builder, plant;
            group="dynamic",
            id=1,
            source_length_unit="cm",
            scene_length_unit="m",
            source_to_scene_scale=CENTIMETRES_TO_METRES,
            seed_stem_initial_condition=seed_stem_used,
        )
    end
    return (; scene, seed_stem_used)
end

"""
    DynamicSceneProvider(topology, parameters; geometry_seed=7,
        internode_sides=6, seed_stem_length_cm=1.0,
        seed_stem_diameter_cm=0.1, domain=(-0.1, -0.1, 0.1, 0.1))

Prepare the initial real radiative scene and retain a callable scene provider
for `ArchimedLightModel`. `provider(context)` rebuilds the geometry and returns
the refreshed scene. The provider caches geometry only; biological state and
physiology remain in AMAPSim and PlantSimEngine statuses. Its dedicated named
geometry stream never consumes the architecture stream.

The empty architectural seed is represented by a nonphotosynthetic stem
collar, explicitly assumed to be 1 cm long and 0.1 cm in diameter by default.
It uses the existing seed Internode's complete owner identity, creates no
botanical organ or assimilation, and disappears when developed geometry is
available. These dimensions are illustrative initial conditions, not inferred
from FPA or calibrated data. Source dimensions and physiology fields are not
changed by the collar.

Use `provider.last_scene` to construct the initial `LightSimulation`, and
`source_roots=context -> DynamicLightGeometry.source_roots(provider, context)`
for the matching exact botanical roots. Rebuild counters are diagnostics,
not biological variables. No light solver or physiology kernel is called here.
"""
mutable struct DynamicSceneProvider{T,P,O,S}
    topology::T
    parameters::P
    organ_prototypes::O
    geometry_seed::Int
    internode_sides::Int
    seed_stem_length_cm::Float64
    seed_stem_diameter_cm::Float64
    domain::NTuple{4,Float64}
    last_scene::S
    rebuild_count::Int
    seed_stem_used::Bool
end

function DynamicSceneProvider(
    topology,
    parameters;
    geometry_seed::Integer=7,
    internode_sides::Integer=6,
    seed_stem_length_cm=1.0,
    seed_stem_diameter_cm=0.1,
    domain=(-0.1, -0.1, 0.1, 0.1),
)
    3 <= internode_sides <= typemax(Int) || throw(ArgumentError(
        "internode_sides must be an integer between 3 and typemax(Int)",
    ))
    stem_length = _positive_measure(seed_stem_length_cm, "seed_stem_length_cm")
    stem_diameter = _positive_measure(seed_stem_diameter_cm, "seed_stem_diameter_cm")
    bounds = _domain(domain)
    prototypes = Dict(:Leaf => leaf_prototype())
    seed = Int(geometry_seed)
    sides = Int(internode_sides)
    prepared = _prepare_scene(
        topology, parameters, prototypes, seed, sides, stem_length, stem_diameter, bounds,
    )
    return DynamicSceneProvider(
        topology, parameters, prototypes, seed, sides, stem_length, stem_diameter,
        bounds, prepared.scene, 1, prepared.seed_stem_used,
    )
end

function (provider::DynamicSceneProvider)(context)
    # Require the exact live botanical root, rather than accepting a foreign
    # MTG whose raw identifiers happen to be the same.
    PlantSimEngine.object_id(context, provider.topology.plant)
    prepared = _prepare_scene(
        provider.topology, provider.parameters, provider.organ_prototypes,
        provider.geometry_seed, provider.internode_sides,
        provider.seed_stem_length_cm, provider.seed_stem_diameter_cm, provider.domain,
    )
    provider.last_scene = prepared.scene
    provider.seed_stem_used = prepared.seed_stem_used
    provider.rebuild_count += 1
    return provider.last_scene
end

"""Build one scene with the same explicit conditions as `DynamicSceneProvider`."""
function prepare_scene(topology, parameters; kwargs...)
    return DynamicSceneProvider(topology, parameters; kwargs...).last_scene
end

"""Map the actual scene namespace to the exact registered botanical root."""
function source_roots(provider::DynamicSceneProvider, context=nothing)
    context === nothing || PlantSimEngine.object_id(context, provider.topology.plant)
    instances = Set(
        owner.source_instance_id for owner in values(PlantGeom.source_owners(provider.last_scene))
        if owner !== nothing
    )
    length(instances) == 1 || throw(ArgumentError(
        "the dynamic scene must contain exactly one source-instance namespace",
    ))
    return Dict(only(instances) => provider.topology.plant)
end

end
