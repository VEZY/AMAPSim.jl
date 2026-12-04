@testset "PlantSimEngine merisier lateral production and bearer sites" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    draft = ext.AxisDraft(read(path), basename(path))
    production_names = [p.name for p in draft.parameters.lateral_productions]
    leaf = only(findall(==("feuilles"), production_names))
    short_shoot = only(findall(==("rameaux_courts_et_fleurs"), production_names))

    function realization(parameters)
        plant = generate_plant(parameters; stage=2, seed=1)
        snapshot = snapshot_table(plant; attributes=(:LateralProductionIndex, :BearerAxisID,
            :BearerAxisInternodeIndex, :WhorlSlot, :BranchingType))
        axes = Dict(row.node_id => row for row in snapshot if row.symbol === :Axis)
        function botanical_address(axis)
            production = axis.attr_LateralProductionIndex
            isnothing(production) && return ()
            bearer = axes[axis.attr_BearerAxisID]
            site = (production, axis.attr_BranchingType, axis.attr_BearerAxisInternodeIndex,
                axis.attr_WhorlSlot)
            return (botanical_address(bearer)..., site)
        end
        organs = geometry_table(plant; require_geometry=false)
        owner = [axes[organ.axis_id].attr_LateralProductionIndex for organ in organs]
        counts = (founder=count(isnothing, owner), short_shoot=count(isequal(short_shoot), owner),
            leaf=count(isequal(leaf), owner))
        leaves = Set(botanical_address(a) for a in values(axes) if a.attr_LateralProductionIndex == leaf)
        return (; counts, leaves)
    end

    baseline = realization(draft.parameters)
    @test baseline.counts == (founder=27, short_shoot=19, leaf=25)
    @test length(baseline.leaves) == 25

    whorl = ext._lateral_parameter(draft, leaf, 0, :axillary_probability)
    suppressed = ext._lateral_set_point(draft, whorl.provenance.legacy_index, 1, nothing, 0.0)
    exported = ext.AxisDraft(copy(suppressed.bytes), "edited-merisier.fpa")
    off = realization(exported.parameters)
    @test off.counts == (founder=27, short_shoot=19, leaf=0)
    @test isempty(off.leaves)

    function zero_initial_probability(zone)
        surface = ext._lateral_parameter(draft, leaf, zone, :immediate_initial_probability)
        ext._lateral_set_point(draft, surface.provenance.legacy_index, 1, 1, 0.0)
    end
    @test realization(zero_initial_probability(1).parameters) == baseline
    neoformed = zero_initial_probability(2)
    reopened = ext._axis_read_project(ext._axis_project(neoformed))
    changed = realization(reopened.parameters)
    @test changed.counts == (founder=27, short_shoot=19, leaf=24)
    # MTG node IDs can change after an emission is suppressed. Identify the
    # leaf by the ranks and whorl slots along its path from the founding axis.
    lost_site = ((short_shoot, "delayed_type_1", 9, 1), (leaf, "immediate", 6, 1))
    @test setdiff(baseline.leaves, changed.leaves) == Set([lost_site])
    @test isempty(setdiff(changed.leaves, baseline.leaves))
    displayed = only(ext._axis_frames(reopened.parameters, [2.0], UInt64(1); compare_sites=true))
    reference = only(ext._axis_frames(draft.parameters, [2.0], UInt64(1); compare_sites=true))
    @test length(displayed.points) ÷ 2 == length(displayed.production) == 70
    @test count(==(leaf), displayed.production) == changed.counts.leaf
    address = only(ext._changed_sites(displayed, reference, leaf))
    @test address == [(production=short_shoot, fate="delayed_type_1", rank=9, slot=1),
                      (production=leaf, fate="immediate", rank=6, slot=1)]
    @test reference.sites[address] == 1
    @test get(displayed.sites, address, 0) == 0
end

include(joinpath(pkgdir(AMAPSim), "examples", "reference_axis", "historical_replay.jl"))

@testset "Historical merisier lateral replay against the C++ stage-2 output" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    draft = ext.AxisDraft(read(path), basename(path))
    production_names = [p.name for p in draft.parameters.lateral_productions]
    leaf = only(findall(==("feuilles"), production_names))
    short_shoot = only(findall(==("rameaux_courts_et_fleurs"), production_names))
    replay = HistoricalWorkshopReplay.historical_axis_frames
    final_frame(d) = last(replay(d.parameters, [0.0, 1.0, 2.0], UInt64(1); compare_sites=true))
    function zero_probability(zone, law, position)
        parameter = ext._lateral_parameter(draft, leaf, zone, law)
        ext._lateral_set_point(draft, parameter.provenance.legacy_index, 1, position, 0.0)
    end
    counts(frame) = [count(==(origin), frame.production) for origin in (0, short_shoot, leaf)]
    source = final_frame(draft)
    no_leaves = final_frame(zero_probability(0, :axillary_probability, nothing))
    preformed = final_frame(zero_probability(1, :immediate_initial_probability, 1))
    neoformed = final_frame(zero_probability(2, :immediate_initial_probability, 1))
    @test counts(source) == [27, 19, 25]
    @test counts(no_leaves) == [27, 57, 0]
    @test counts(preformed) == [27, 19, 25]
    @test preformed.sites == source.sites
    @test preformed.points == source.points
    @test counts(neoformed) == [27, 19, 24]

    lost = ext._changed_sites(neoformed, source, leaf)
    address = only(lost)
    @test address == [(production=short_shoot, fate="delayed_type_1", rank=11, slot=1),
                      (production=leaf, fate="immediate", rank=6, slot=1)]
    @test source.sites[address] == 1
    @test !haskey(neoformed.sites, address)
    other, orange, changed = ext._production_segments(source, leaf, lost)
    @test length(other) == 2 * (27 + 19)
    @test length(orange) == 2 * 24
    # Endpoints from the archived C++ audit executable, matched by physical
    # bearer and whorl slot, in centimetres. Both points belong to the same leaf.
    @test length(changed) == 2
    @test collect(first(changed)) ≈ [0.229538992, -1.475465655, 19.428888321] atol=1e-5
    @test collect(last(changed)) ≈ [17.485265732, -14.672294617, 15.952728271] atol=1e-5
    @test isempty(last(ext._production_segments(neoformed, leaf, lost)))

    plain = only(replay(draft.parameters, [2.0], UInt64(1)))
    @test plain.points == source.points
    @test plain.production == source.production
    @test isempty(plain.segment_sites) && isempty(plain.sites)
    third = ext._lateral_duplicate(draft, leaf, "Feuilles supplémentaires")
    fourth = ext._lateral_duplicate(third, leaf, "Quatrième production")
    @test_throws ArgumentError replay(fourth.parameters, [2.0], UInt64(1))
end

@testset "Captured stages are independent of earlier displayed stages" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    parameters = AMAPSim.read_parameters(path)
    for replay in (ext._axis_frames, HistoricalWorkshopReplay.historical_axis_frames)
        reference = replay(parameters, 0:4, UInt64(1); compare_sites=true)
        for requested in ([0, 3, 4], [3, 4], [2.5, 3, 4])
            frames = replay(parameters, requested, UInt64(1); compare_sites=true)
            @test length(frames) == length(requested)
            for (stage, frame) in zip(requested, frames)
                # The additional fractional preview must preserve the later integer-stage poses.
                isinteger(stage) || continue
                expected = reference[Int(stage) + 1]
                @test frame.points == expected.points
                @test frame.placements == expected.placements
                @test frame.production == expected.production
                @test frame.sources == expected.sources
                @test frame.segment_sites == expected.segment_sites
                @test frame.sites == expected.sites
            end
        end
    end
end
