@testset "Workshop organ surfaces in centimetres" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    gb, makie = ext._ShapeGB, ext.Makie
    draft = ext._new_axis_draft("Test geometry")
    library = ext._workshop_shape_library(draft)
    frame = ext.StageSkeleton()
    function segment!(id, product, bottom, top)
        push!(frame.points, makie.Point3f(2, 3, 5), makie.Point3f(12, 3, 5))
        push!(frame.production, product)
        push!(frame.sources, ext.SegmentSource(1, :Internode, 1, 1, 1, 1, 1))
        push!(frame.placements, ext.OrganPlacement(bottom, top,
            makie.Vec3f(0, 1, 0), makie.Vec3f(0, 0, 1), id))
    end
    segment!(1, 0, 4, 2)
    segment!(77, 1, 8, 8)
    segment!(1, 0, 0, 0)
    shape = ext._organ_surfaces(frame, library, draft.product_symbols)
    @test shape.lines == [false, true, true]
    @test shape.missing_ids == Set([77])
    @test all(==(1), shape.owners)
    # Independent reference radii in the transverse plane, at both ends.
    for (x, radius) in [(2, 2), (12, 1)]
        radii = [hypot(v[2]-3, v[3]-5) for v in gb.coordinates(shape.mesh) if v[1] == x]
        @test count(r -> isapprox(r, radius; rtol=1e-5), radii) == 10
        @test count(r -> r < 1e-6, radii) == 1 # cap centre
    end
    # A named drawing shape uses its original LineTree basis. An off-plane
    # reference point exercises both transverse directions and the taper.
    symbol = gb.Mesh(makie.Point3f[(0, 0, 0), (1, 0, 0), (.5, .25, .125)],
        gb.GLTriangleFace[(1, 2, 3)])
    custom = (; meshes=Dict(1=>symbol), kinds=Dict(1=>:leaf), complete=true)
    custom_surface = ext._organ_surfaces(frame, custom, draft.product_symbols)
    @test gb.coordinates(custom_surface.mesh)[3] ≈ makie.Point3f(7, 3.375, 5.75)
    @test Tuple(Base.to_index.(first(gb.faces(custom_surface.mesh)))) == (1, 3, 2)
    @test custom_surface.leaves == [true, false, true]
    leaf_draft = ext._axis_set_role(draft, 1, :Leaf)
    hinted = ext._organ_surfaces(frame, library, leaf_draft.product_symbols)
    @test hinted.leaves == [false, true, false]
    @test hinted.schematic == 1
    generic = ext.PlantGeom.reference_mesh(:broadleaf; length=1.0, width=1.0).mesh
    @test count(==(2), hinted.owners) == length(gb.coordinates(generic))
    expected = [makie.Point3f(2+10x, 3+8y, 5+8z) for (x,y,z) in gb.coordinates(generic)]
    @test gb.coordinates(hinted.mesh)[hinted.owners .== 2] ≈ expected
    @test ext._organ_surfaces(frame, custom, leaf_draft.product_symbols).missing_ids == Set([77])
    for (role, name) in ((:Flower, :blossom), (:Inflorescence, :blossom), (:Fruit, :berry))
        declared = ext._axis_set_role(draft, 1, role)
        surface = ext._organ_surfaces(frame, library, declared.product_symbols; show_leaves=false)
        @test !any(surface.leaves)
        @test isempty(surface.missing_ids)
        ref = ext.PlantGeom.reference_mesh(name)
        @test count(==(2), surface.owners) == length(gb.coordinates(ref.mesh))
    end
    lower, upper = ext._organ_view_bounds((([frame], leaf_draft),))
    @test all(v -> all(lower .<= v .<= upper), gb.coordinates(hinted.mesh))
    # The 8 cm blade spans the secondary axis (Y), centred on Y = 3.
    @test lower[2] <= -1 && upper[2] >= 7
    groups = ext._segment_groups(frame, 1, [])
    for face in gb.faces(hinted.mesh)
        @test allequal(hinted.owners[Base.to_index.(collect(face))])
    end
    highlighted = ext._surface_colors(hinted, groups, 1)
    @test all(==(makie.to_color(:darkorange2)), highlighted[hinted.owners .== 2])
    @test all(==(makie.to_color(:dodgerblue)), highlighted[hinted.owners .== 1])
    # A comparison may share the same frame but carry different roles.
    view = ext._surface_view(makie.Axis3(makie.Figure()[1, 1]))
    @test view.render!(frame, draft, groups, nothing, true, true)[2] == [2]
    @test isnothing(view.pick_vertex(length(shape.owners) + 1))
    @test isempty(view.render!(frame, leaf_draft, groups, nothing, true, true)[2])
    @test view.pick_vertex(length(shape.owners) + 1) == 2
    @test view.leaf(2)
    @test isempty(view.render!(frame, leaf_draft, groups, nothing, true, false)[2])
    @test isnothing(view.pick_vertex(length(shape.owners) + 1))
    @test occursin("1 leaf segment hidden", view.notice[])
    @test frame.production == [0, 1, 0]
    @test view.render!(frame, leaf_draft, groups, nothing, false, false) == groups

    fpa = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    merisier = ext._axis_open_local(fpa)
    library = ext._workshop_shape_library(merisier)
    cherry_blade = ext.PlantGeom.reference_mesh("feumeri2").mesh
    @test gb.coordinates(library.meshes[4]) == gb.coordinates(cherry_blade)
    @test gb.faces(library.meshes[4]) == gb.faces(cherry_blade)
    for replay in (ext._axis_frames, HistoricalWorkshopReplay.historical_axis_frames)
        snapshot = only(replay(merisier.parameters, [2.0], 1))
        surface = ext._organ_surfaces(snapshot, library, merisier.product_symbols)
        hidden = ext._organ_surfaces(snapshot, library, merisier.product_symbols; show_leaves=false)
        @test length(snapshot.production) == length(snapshot.placements) == 71
        @test count(surface.leaves) == 25
        @test Set(surface.owners) == Set(1:71)
        @test Set(hidden.owners) == Set(findall(!, surface.leaves))
        @test !any(hidden.lines)
        i = findfirst(surface.leaves)
        # A declared botanical role can disagree with the original profile.
        flowering = ext._axis_set_role(merisier, 2, :Flower)
        alternative, kind = ext._organ_shape(library, flowering.product_symbols, snapshot, i)
        @test kind === :flower
        @test gb.coordinates(alternative) == gb.coordinates(ext.PlantGeom.reference_mesh(:blossom).mesh)
        p = snapshot.placements[i]
        # Stage 2 carries Feumeri's 4th symbol. Its 18 cm transverse scale
        # multiplies the normalized blade. It is not a cylinder diameter.
        @test p.symbol_id == 4
        @test p.bottom ≈ p.top ≈ 18
        scale = snapshot.points[2i] - snapshot.points[2i-1]
        @test sqrt(sum(abs2, scale)) ≈ 22
        @test abs(sum(scale .* p.normal)) < 1e-4
        @test abs(sum(scale .* p.secondary)) < 1e-4
        reference = gb.coordinates(library.meshes[p.symbol_id])
        selected = gb.coordinates(surface.mesh)[surface.owners .== i]
        @test length(selected) == length(reference)
        lateral_span = extrema(v -> sum((v - snapshot.points[2i-1]) .* p.normal), selected)
        ref_span = extrema(v -> v[2], reference)
        @test lateral_span[2] - lateral_span[1] ≈ 18 * (ref_span[2] - ref_span[1]) rtol=1e-5
    end
    # Rauh's original header binds IDs 1–4 to the same woody symbol and
    # 5 to fleu101 and 6 to feulit2. A detached FPA recovers both drawings.
    rauh = ext._axis_open_local(joinpath(dirname(fpa), "mod_Rauh.fpa"))
    profile = ext._workshop_shape_library(rauh)
    flower = ext.PlantGeom.reference_mesh("fleu101").mesh
    @test gb.coordinates(profile.meshes[5]) == gb.coordinates(flower)
    @test gb.coordinates(profile.meshes[6]) == gb.coordinates(ext.PlantGeom.reference_mesh("feulit2").mesh)
    for replay in (ext._axis_frames, HistoricalWorkshopReplay.historical_axis_frames)
        snapshot = only(replay(rauh.parameters, [2.0], 1))
        surface = ext._organ_surfaces(snapshot, profile, rauh.product_symbols)
        @test length(snapshot.production) == 195
        @test count(surface.leaves) == 54
        @test isempty(surface.missing_ids)
        @test !any(surface.lines)
        flowers = findall(p -> p.symbol_id == 5, snapshot.placements)
        @test length(flowers) == 5
        classified = ext._axis_set_role(rauh, 2, :Inflorescence)
        typed = ext._organ_surfaces(snapshot, profile, classified.product_symbols)
        @test gb.coordinates(typed.mesh) == gb.coordinates(surface.mesh)
        @test typed.base_colors == surface.base_colors
        hidden = ext._organ_surfaces(snapshot, profile, rauh.product_symbols; show_leaves=false)
        for i in flowers
            @test surface.base_colors[i] == makie.to_color("#f5c6cb")
            @test count(==(i), hidden.owners) == length(gb.coordinates(flower))
        end
        blades = [i for i in eachindex(snapshot.production) if surface.leaves[i]]
        @test all(i -> snapshot.placements[i].symbol_id == 6, blades)
        i = first(blades)
        p = snapshot.placements[i]
        selected = gb.coordinates(surface.mesh)[surface.owners .== i]
        lateral_span = extrema(v -> sum((v - snapshot.points[2i-1]) .* p.normal), selected)
        @test lateral_span[2] - lateral_span[1] ≈ 9 rtol=1e-5
    end
end

@testset "Organ appearance changes the rendered symbol and survives reopening" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    fpa = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    d = ext._axis_open_local(fpa)
    frame = only(HistoricalWorkshopReplay.historical_axis_frames(d.parameters, [2.0], 1))
    id = frame.placements[findfirst(==(2), frame.production)].symbol_id
    appearance = ext._organ_appearance(1.2, 1.8, 0.3, "#9437ad")
    edited = ext._set_organ_appearance(d, id, appearance)
    reopened = ext._axis_read_project(ext._axis_project(edited))
    @test edited.parameters === d.parameters
    @test reopened.bytes == d.bytes
    @test reopened.drawing.appearances == Dict(id => appearance)
    surface(draft) = ext._organ_surfaces(frame, ext._workshop_shape_library(draft), draft.product_symbols)
    original, modified = surface(d), surface(reopened)
    gb = ext._ShapeGB
    @test original.owners == modified.owners
    changed = [frame.placements[i].symbol_id == id for i in original.owners]
    @test gb.coordinates(original.mesh)[changed] != gb.coordinates(modified.mesh)[changed]
    @test gb.coordinates(original.mesh)[.!changed] == gb.coordinates(modified.mesh)[.!changed]
    @test all(i -> modified.base_colors[i] == ext.Makie.to_color("#9437ad"),
        findall(p -> p.symbol_id == id, frame.placements))
    reset = ext._set_organ_appearance(reopened, id, ext.DEFAULT_ORGAN_APPEARANCE)
    @test isempty(reset.drawing.appearances)
    @test gb.coordinates(surface(reset).mesh) == gb.coordinates(original.mesh)
end
