@testset "Incremental optical MTG across weather and growth" begin
    function check_apices(tree)
        tips = M.C.apices(tree, 1)
        states = PSE.model_status(tree.model, tree.topology.plant).bud_states
        by_id = Dict(M.MTG.node_id(n) => n for n in M.MTG.traverse(tree.topology.plant, identity))
        expected = NamedTuple[]
        for r in M.C.geometry_table(tree)
            r.organ_symbol === :Internode || continue
            for bud in M.MTG.children(parent(by_id[r.organ_id]))
                M.MTG.symbol(bud) === :Bud || continue
                id = UInt64(M.MTG.node_id(bud))
                states[id].ended && continue
                push!(expected, (; plant=1, bud_id=id, axis_id=r.axis_id,
                                  bearer_id=r.organ_id, tip_cm=(r.tip_x, r.tip_y, r.tip_z)))
            end
        end
        @test !isempty(tips)
        @test isequal(tips, expected)
    end
    function check_mesh(run)
        scene = run.scene
        # A rebuild on this same MTG alone would preserve any ordering error.
        @test issorted(M.MTG.children(scene.mtg); by=root ->
            (M.MTG.symbol(only(M.MTG.children(root))) === :Bud, root[:id]))
        reference = M.PG.prepare_scene(scene.mtg; domain=scene.scene_xy_bounds, units=scene.units)
        @test M.GB.coordinates(scene.merged_mesh) == M.GB.coordinates(reference.merged_mesh)
        @test M.GB.faces(scene.merged_mesh) == M.GB.faces(reference.merged_mesh)
        @test scene.face2node == reference.face2node
        @test isequal(scene.nodes, reference.nodes)
    end
    function seedling()
        allocator = M.PhotosyntheticReserveAllocation(initial_reserve_gC=0.5)
        return M.establish(2, 0., allocator, M.Rubi.coffee_parameters(), nothing), allocator
    end
    tree, allocation = seedling()
    check_apices(tree)
    options = (; pixel_size_m=0.002, domain=(-2., -2., 2., 2.))
    weather = [M.weather(i, par, 24. + i) for (i, par) in enumerate((400., 280., 370., 320., 310.))]
    run = M.prepare_canopy([tree], weather; options...)
    @test !run.light.options.store_node_metadata
    initial = M.FixedCanopy.step!(run)
    leaf = first(n for n in M.MTG.traverse(tree.topology.plant, identity)
        if M.MTG.symbol(n) === :Leaf && M.PG.has_geometry(n))
    # A corrected Monteith input alone must not trigger a projection rebuild.
    original_width = leaf[:Width]
    leaf[:Width] = 0.9 * original_width
    unchanged, counts = M.refresh_canopy!(run, [tree])
    @test counts.kept == counts.total
    @test unchanged.scene === run.scene
    @test unchanged.faces === run.faces
    @test unchanged.version == run.version
    cloudy = M.FixedCanopy.step!(unchanged)
    @test first(cloudy.leaves).d ≈ 0.9 * first(initial.leaves).d
    @test first(cloudy.leaves).aPPFD ≈ 0.7 * first(initial.leaves).aPPFD
    @test cloudy == M.sample([tree], weather[2]; options...)
    leaf[:Width] = original_width

    M.grow!(tree, 1, 2. + 1/16, cloudy, 0.3, true, nothing, allocation)
    check_apices(tree)
    grown, delta = M.refresh_canopy!(unchanged, [tree])
    @test delta.added > 0 && delta.updated > 0
    @test delta.total == counts.total + delta.added - delta.removed
    @test grown.model === run.model && grown.simulation === run.simulation
    @test grown.scene.mtg === run.scene.mtg
    @test grown.faces !== run.faces
    check_mesh(grown)
    @test_throws ArgumentError M.FixedCanopy.step!(unchanged)
    after = M.FixedCanopy.step!(grown)
    @test length(after.leaves) > length(initial.leaves)
    @test after == M.sample([tree], weather[3]; options...)

    # Replay the smaller canopy to exercise removal of newly born organs.
    smaller, _ = seedling()
    pruned, removed = M.refresh_canopy!(grown, [smaller])
    @test removed.removed == delta.added
    @test removed.total == counts.total
    check_mesh(pruned)
    @test M.FixedCanopy.step!(pruned) == M.sample([smaller], weather[4]; options...)
    restored, inserted = M.refresh_canopy!(pruned, [tree])
    @test inserted.added == removed.removed
    @test inserted.total == delta.total
    check_mesh(restored)
    @test M.FixedCanopy.step!(restored) == M.sample([tree], weather[5]; options...)
    @test_throws ArgumentError M.FixedCanopy.step!(restored)
    @test_throws ArgumentError M.refresh_canopy!(restored, [tree])

    invalid = M.prepare_canopy([smaller], weather; options...)
    faces = invalid.scene.face2node
    invalid.scene.face2node = copy(faces)
    @test_throws "scene changed" M.FixedCanopy.step!(invalid)
    invalid.scene.face2node = faces
    M.PG.bump_scene_version!(invalid.scene.mtg)
    @test_throws "scene changed" M.FixedCanopy.step!(invalid)
    @test PSE.current_step(invalid.simulation) == 0
    @test_throws ArgumentError M.refresh_canopy!(invalid, [smaller])
end

@testset "A fixed canopy follows the sun with and without cached radiation" begin
    plants = [M.C.coffee(1, x) for x in (0., 0.20)]
    initial = [PSE.current_step(p.simulation) for p in plants]
    opts = (; pixel_size_m=0.002, domain=(-2., -2., 2., 2.))
    sky = [(400., 270.), (280., 270.), (280., 90.), (0., 90.), (400., 270.)]
    rows = [merge(M.weather(i, par, 25.),
                  (; sun_azimuth_deg=az, sun_elevation_deg=iszero(par) ? -10. : 45.,
                     direct_fraction=iszero(par) ? 0. : 0.65))
            for (i, (par, az)) in enumerate(sky)]
    reference = [M.sample(plants, row; opts...) for row in rows]
    for cache_radiation in (false, true)
        run = M.prepare_canopy(plants, rows; opts..., cache_radiation)
        frames = [M.FixedCanopy.step!(run) for _ in rows]
        for (frame, fresh) in zip(frames, reference)
            @test key.(frame.leaves) == key.(fresh.leaves)
            @test bud.(frame.measurements) == bud.(fresh.measurements)
            for field in (:aPPFD, :A, :carbon_step_gC)
                @test getproperty.(frame.leaves, field) ≈ getproperty.(fresh.leaves, field) atol=1e-8 rtol=1e-7
            end
            @test getproperty.(frame.measurements, :par_total) ≈ getproperty.(fresh.measurements, :par_total) atol=1e-8
        end
        start, dim, east, night, again = frames
        @test any(a.aPPFD != b.aPPFD for (a, b) in zip(dim.leaves, east.leaves))
        @test all(x -> iszero(x.aPPFD) && x.carbon_step_gC < 0, night.leaves)
        @test all(x -> iszero(x.light_vector), night.measurements)
        @test start.leaves !== again.leaves
        @test start.measurements !== again.measurements
    end
    @test [PSE.current_step(p.simulation) for p in plants] == initial
end


@testset "Incremental stand keeps each clone's carbon budget" begin
    plots = M.planting_grid(2, 0.5)
    opts = (; hours=3, pixel_size_m=0.002, leaf_executor=nothing)
    fresh = M.stand(plots; opts..., incremental=false, threaded_growth=false)
    reused = M.stand(plots; opts..., threaded_growth=false)
    threaded = M.stand(plots; opts..., threaded_growth=true)
    for (a, b) in zip(fresh.frames, reused.frames)
        @test a.leaves == b.leaves
        @test a.measurements == b.measurements
        @test a.budgets == b.budgets
        @test a.growth == b.growth
    end
    @test length(threaded.frames) == length(reused.frames)
    for (a, b) in zip(reused.frames, threaded.frames)
        @test isequal(a.leaves, b.leaves)
        @test isequal(a.measurements, b.measurements)
        @test isequal(a.budgets, b.budgets)
        @test isequal(a.growth, b.growth)
        @test isequal(a.leaf_growth, b.leaf_growth)
        @test isequal(a.wood_growth, b.wood_growth)
    end
    @test allunique(objectid(t.topology.plant) for t in threaded.plants)
    for (a, b) in zip(reused.plants, threaded.plants)
        @test isequal(M.C.event_table(a), M.C.event_table(b))
        @test isequal(M.C.geometry_table(a), M.C.geometry_table(b))
    end
end

@testset "Plant tasks preserve order and join before returning" begin
    @test M.map_growth(identity, (3, 1, 2), true) === (3, 1, 2)
    @test M.map_growth(_ -> current_task(), (1,), true) === (current_task(),)
    @test M.map_growth(_ -> current_task(), 1:3, false) == fill(current_task(), 3)
    if Threads.nthreads(:default) > 1
        parent = current_task()
        @test all(t -> t !== parent, M.map_growth(_ -> current_task(), 1:3, true))
        finished = zeros(Int, 3)
        @test_throws CompositeException M.map_growth(1:3, true) do i
            i == 1 && error("failed plant")
            yield()
            finished[i] = i
        end
        @test finished == [0, 2, 3]
    end
end
