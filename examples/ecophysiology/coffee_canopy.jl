# Included by CoffeeCarbon. Each optical object has one geometry node.
# Its runtime identity is independent of its position in the original plant.
struct CoffeeReadout{L,T,W}
    light::L
    tips::T
    widths::W
end

function (snapshot::CoffeeReadout)(model)
    collect_exchange(model, snapshot.light.scene, snapshot.tips, snapshot.widths)
end

canopy_tips(plants) = [t for (i,p) in enumerate(plants) for t in C.apices(p,i)]

function prepare_canopy(plants, weather; pixel_size_m, domain, interception_backend=:raster_cpu,
                        leaf_executor=nothing, cache_radiation=false, performance=false)
    tips = canopy_tips(plants)
    scene = C.light_scene(plants, tips; domain)
    options = optical_options(pixel_size_m; cache_radiation)
    light = Light.light_simulation(scene, options; interception_backend)
    return FixedCanopy.prepare(light, weather; executor=leaf_executor, performance) do sim, rows
        model, widths = exchange_model(sim, plants, rows)
        return model, CoffeeReadout(sim, tips, widths)
    end
end

bud_key(t) = (:bud, t.plant, Int(t.bud_id))

function optical_key(root, tips)
    if MTG.symbol(only(MTG.children(root))) === :Bud
        return bud_key(tips[root[:id]])
    end
    return (:organ, root[:coffee_plant], Int(root[:coffee_organ]))
end

# The original optical mesh is a snapshot in world cm, before the conversion
# to metres. Compare all vertices and oriented faces, including changes in roll.
function same_mesh(a, b)
    GB.coordinates(a) == GB.coordinates(b) && GB.faces(a) == GB.faces(b)
end

function add_optical!(run, key, symbol, serial, geometry, width)
    scene = run.scene.mtg
    group = symbol === :Bud ? "apex" : "coffee"
    attributes = (; group, functional_group=group, id=serial, object_id=serial,
        plantID=serial, coffee_plant=key[2], coffee_organ=key[3])
    PSE.add_organ!(scene, run.model, :/, :Object, 1; index=1, attributes)
    root = last(MTG.children(scene))
    PSE.add_organ!(root, run.model, :+, symbol, 2; index=2,
        attributes=(; geometry, type=String(symbol)),
        initial_status=isnothing(width) ? (;) : (; d=width))
end

function update_optical!(run, roots, key, symbol, serial, mesh, width, tip=nothing)
    root = pop!(roots, key, nothing)
    if !isnothing(root)
        node = only(MTG.children(root))
        MTG.symbol(node) === symbol || error("changed optical type for $key")
        unchanged = if symbol === :Bud
            run.readout.tips[root[:id]].tip_cm == tip.tip_cm
        else
            same_mesh(node[:geometry].ref_mesh.mesh, mesh)
        end
        # Probe ordinals can change when a different bud disappears.
        if root[:id] != serial
            root[:id] = root[:object_id] = root[:plantID] = serial
        end
        if !isnothing(width) && width != run.readout.widths[(key[2],key[3])]
            PSE.model_status(run.model,node).d = width
        end
        unchanged && return :kept
    end
    pose = isnothing(tip) ? PG.pose(scale=0.01) : PG.pose(at=C.probe_position(tip))
    geometry = PG.Geometry(ref_mesh=PG.RefMesh("object",mesh), transformation=pose)
    if isnothing(root)
        add_optical!(run, key, symbol, serial, geometry, width)
        return :added
    end
    node[:geometry] = geometry
    PSE.update_geometry!(run.model, PSE.object_id(run.model,node), geometry;
        invalidate_environment=false)
    return :updated
end

# A fresh light_scene emits plant organs in traversal order, then bud probes.
# Equal-depth hits are resolved in face order. Appending new leaves after
# older trees can therefore change which leaf receives a pixel. Restore the
# same traversal without renumbering surviving MTG nodes or PSE objects.
function order_optical_roots!(mtg, organ_count)
    roots = MTG.children(mtg)
    ordered = similar(roots)
    changed = false
    for (i, root) in enumerate(roots)
        probe = MTG.symbol(only(MTG.children(root))) === :Bud
        slot = Int(root[:id]) + (probe ? organ_count : 0)
        ordered[slot] = root
        changed |= slot != i
    end
    changed && MTG.rechildren!(mtg, ordered)
    return changed
end

"""
Reconcile the current plants with the optical MTG before the next weather row.
Return the new trajectory handle and a count of the changes. Reuse the PSE
simulation, model, and every surviving object. Only the optical surface needs
reassembly after a physical change.
"""
function refresh_canopy!(run, plants; partial_mesh=isdefined(PG, :refresh_scene))
    FixedCanopy.check_next(run)
    old = run.scene
    mtg = old.mtg
    roots = Dict(optical_key(r,run.readout.tips) => r for r in MTG.children(mtg))
    length(roots) == length(MTG.children(mtg)) || error("duplicate optical identity")
    tips = canopy_tips(plants)
    widths = empty(run.readout.widths)
    serial = added = updated = 0
    for (i,p) in enumerate(plants), node in MTG.traverse(p.topology.plant,identity)
        PG.has_geometry(node) || continue
        serial += 1
        id = MTG.node_id(node)
        symbol = MTG.symbol(node)
        width = if symbol === :Leaf
            widths[(i,id)] = DynamicPhysiologyModels.leaf_dimension_m(node[:Width])
        end
        result = update_optical!(run, roots, (:organ,i,Int(id)), symbol, serial,
            PG.refmesh_to_mesh(node), width)
        added += result === :added
        updated += result === :updated
    end
    for (i,tip) in enumerate(tips)
        result = update_optical!(run, roots, bud_key(tip), :Bud, i, C.PROBE, nothing, tip)
        added += result === :added
        updated += result === :updated
    end
    for root in values(roots)
        PSE.remove_object!(run.model, PSE.object_id(run.model,root))
        MTG.prune!(root)
    end
    removed = length(roots)
    total = serial + length(tips)
    reordered = order_optical_roots!(mtg, serial)
    if reordered || added + updated + removed > 0
        # One invalidation for the entire change set. Never reuse obsolete shadows.
        PG.bump_scene_version!(mtg)
        scene = if partial_mesh
            # update_optical! replaces each modified Geometry. None is edited in place.
            PG.refresh_scene(old; changed_nodes=Int[])
        else
            PG.prepare_scene(mtg; domain=old.scene_xy_bounds, units=old.units,
                source_path=old.source_path)
        end
        AL.update_scene!(run.light, scene)
    end
    scene = run.light.scene
    readout = CoffeeReadout(run.light,tips,widths)
    next = FixedCanopy.Trajectory(run.light,scene,scene.face2node,PG.scene_version(scene),
        run.model,run.simulation,readout,run.steps)
    return next, (; added, updated, removed, kept=total-added-updated, total)
end
