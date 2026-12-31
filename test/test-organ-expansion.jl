@testitem "Dimension expansion validates inputs and saturates at maturity" begin
    linear = AMAPSim.ExpansionLaw(duration=4, delay=1, initial=0.2, curve=:linear)
    smooth = AMAPSim.ExpansionLaw(duration=4, delay=1)
    fraction = AMAPSim.expansion_fraction
    @test fraction(linear, 0) == fraction(linear, 1) == 0.2
    @test fraction(linear, 2) ≈ 0.4
    @test fraction(smooth, 2) ≈ 0.15625
    @test fraction(smooth, 3) == 0.5
    @test fraction(smooth, 4) ≈ 0.84375
    @test fraction(smooth, 5) == fraction(linear, 6) == 1
    @test fraction(AMAPSim.ExpansionLaw(duration=1, initial=1), 0) == 1
    @test_throws DomainError AMAPSim.ExpansionLaw(duration=0)
    @test_throws DomainError AMAPSim.ExpansionLaw(duration=1, delay=-1)
    @test_throws DomainError AMAPSim.ExpansionLaw(duration=1, initial=1.1)
    @test_throws DomainError AMAPSim.ExpansionLaw(duration=1, initial=-0.1)
    @test_throws DomainError fraction(linear, -1)
    @test_throws ArgumentError AMAPSim.ExpansionLaw(duration=1, curve=:other)
    for bad in (NaN, Inf, -Inf, true, nothing, missing)
        @test_throws ArgumentError AMAPSim.ExpansionLaw(duration=bad)
        @test_throws ArgumentError AMAPSim.ExpansionLaw(duration=1, delay=bad)
        @test_throws ArgumentError AMAPSim.ExpansionLaw(duration=1, initial=bad)
        @test_throws ArgumentError fraction(smooth, bad)
    end
end

@testitem "Detached expansion follows live emission times and moves adjoining organs" begin
    using MultiScaleTreeGraph
    using PlantSimEngine

    input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_arena", "branch46.fpa")
    plant = generate_plant(input; stage=0)
    law = AMAPSim.ExpansionLaw(duration=0.25, initial=0.2, curve=:linear)
    laws = (Internode=(length=law,),)
    internodes(top) = filter(traverse(top.plant, identity)) do node
        symbol(node) === :Internode && !AMAPSim._is_runtime_scaffold(node)
    end
    @test isempty(internodes(AMAPSim.expanded_geometry(plant; laws)))
    advance_to!(plant.simulation, 0.125)
    first_live, second_live = internodes(plant.topology)
    @test first_live[:EmissionTime] == 0.0625
    @test second_live[:EmissionTime] == 0.125
    target = first_live[:Length]
    step = current_step(plant.simulation)
    status = model_status(plant.model, plant.topology.plant)
    rng = copy(status.rng)
    frame = AMAPSim.expanded_geometry(plant; laws, internode_sides=6)
    @test frame isa AMAPSimTopology
    @test frame.scene !== plant.topology.scene
    a, b = internodes(frame)
    @test a[:Length] ≈ 0.4 * target
    @test b[:Length] ≈ 0.2 * second_live[:Length]
    @test a[:Width] == first_live[:Width]
    @test a[:geometry].n_sides == 6
    zero_laws = (Internode=(length=AMAPSim.ExpansionLaw(duration=1),),)
    newborn = last(internodes(AMAPSim.expanded_geometry(plant; laws=zero_laws)))
    @test newborn[:Length] == 0
    geometry = newborn[:geometry]
    @test geometry.transformation(first(geometry.path)) ≈
          geometry.transformation(last(geometry.path))
    tip = a[:geometry].transformation(last(a[:geometry].path))
    base = b[:geometry].transformation(first(b[:geometry].path))
    @test tip ≈ base
    @test first(internodes(AMAPSim.expanded_geometry(plant; laws)))[:Length] == a[:Length]
    @test first_live[:Length] == target
    @test isnothing(get(node_attributes(first_live), :geometry, nothing))
    @test current_step(plant.simulation) == step
    @test status.rng == rng
    advance_to!(plant.simulation, 0.15625)
    @test first(internodes(AMAPSim.expanded_geometry(plant; laws)))[:Length] ≈ 0.5 * target
    @test a[:Length] ≈ 0.4 * target
    @test_throws ArgumentError AMAPSim.expanded_geometry(plant; laws=(Leaf=(typo=law,),))
    @test_throws ArgumentError AMAPSim.expanded_geometry(plant; laws=(Axis=(length=law,),))
    @test_throws ArgumentError AMAPSim.expanded_geometry(plant; laws=(Leaf=(length=1,),))
    advance_to!(plant.simulation, 1)
    products = internodes(plant.topology)
    # Emulate a retrospectively scheduled lateral on a real attachment.
    lateral = first(n for n in products if
        get(node_attributes(n), :BearerInternodeID, nothing) isa Integer)
    bearer = only(n for n in products if node_id(n) == lateral[:BearerInternodeID])
    lateral[:EmissionTime] = 0.125
    bearer[:EmissionTime] = 1.0
    view = AMAPSim.expanded_geometry(plant; laws)
    child = only(n for n in internodes(view) if node_id(n) == node_id(lateral))
    @test child[:Length] ≈ law.initial * lateral[:Length]
    first_live[:EmissionTime] = 2.0
    @test_throws DomainError AMAPSim.expanded_geometry(plant; laws)
    first_live[:EmissionTime] = nothing
    @test_throws ArgumentError AMAPSim.expanded_geometry(plant; laws)
end

@testitem "Leaf dimensions expand independently on active axes" begin
    using MultiScaleTreeGraph

    input = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_arena", "branch46.fpa")
    plant = generate_plant(input; stage=1, product_symbols=Dict(1 => :Leaf))
    blade = AMAPSim.ExpansionLaw(duration=1, initial=0.1)
    width = AMAPSim.ExpansionLaw(duration=0.5, initial=0.2, curve=:linear)
    laws = (Leaf=(length=blade, width=width),)
    leaves(top) = filter(n -> symbol(n) === :Leaf, traverse(top.plant, identity))
    live = last(leaves(plant.topology))
    @test live[:EmissionTime] == 1
    frame = AMAPSim.expanded_geometry(plant; laws)
    leaf = last(leaves(frame))
    @test node_id(leaf) == node_id(live)
    @test leaf[:Length] ≈ 0.1 * live[:Length]
    @test leaf[:Width] ≈ 0.2 * live[:Width]
    @test leaf[:Thickness] == live[:Thickness]
    @test !isnothing(leaf[:geometry])

    # An inactive leaf or its inactive axis needs no expansion clock.
    live[:EmissionTime] = nothing
    live[:OrganState] = :dead
    inactive = last(leaves(AMAPSim.expanded_geometry(plant; laws)))
    @test inactive[:Length] == live[:Length]
    @test isnothing(get(node_attributes(inactive), :geometry, nothing))
    live[:OrganState] = :active
    axis = AMAPSim._ancestor_with_symbol(live, :Axis)
    axis[:OrganState] = :dead
    skipped = last(leaves(AMAPSim.expanded_geometry(plant; laws)))
    @test skipped[:Length] == live[:Length]
    @test skipped[:Width] == live[:Width]
    @test isnothing(get(node_attributes(skipped), :geometry, nothing))
end
