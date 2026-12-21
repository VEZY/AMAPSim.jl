module NativePSEChecks

using Test
using AMAPSim
using PlantSimEngine

const ROOT = normpath(joinpath(@__DIR__, ".."))
include(joinpath(ROOT, "dev", "native", "native.jl"))
include(joinpath(ROOT, "dev", "native", "pse.jl"))
const Native = NativeAMAP
const Adapter = NativeAMAPPSE
const SCALES = (Axis=:Axis, GrowthUnit=:GU, Internode=:IN, Leaf=:Leaf)
const PROPERTIES = (Length=:length,)
const BRANCH46 = joinpath(@__DIR__, "fixtures", "native_arena", "branch46.fpa")
const MERISIER = joinpath(@__DIR__, "fixtures", "native_originals", "merisier.fpa")
const PRUNING = joinpath(@__DIR__, "fixtures", "reference",
    "synthetic_progressive_pruning_stage5", "input", "synthetic.fpa")

PlantSimEngine.@process "native_pse_length_observation" verbose=false
PlantSimEngine.@process "native_pse_count_observation" verbose=false
PlantSimEngine.@process "native_pse_plant_total" verbose=false
PlantSimEngine.@process "native_pse_leaf_area" verbose=false
PlantSimEngine.@process "native_pse_area_observation" verbose=false
PlantSimEngine.@process "native_pse_external_length" verbose=false
PlantSimEngine.@process "native_pse_clock" verbose=false
PlantSimEngine.@process "native_pse_distributed_length" verbose=false

struct ReadLength <: AbstractNative_Pse_Length_ObservationModel end
PlantSimEngine.inputs_(::ReadLength) = (Length=Required(Real),)
PlantSimEngine.outputs_(::ReadLength) = (length_seen=0.0,)
function PlantSimEngine.run!(::ReadLength, status, environment, constants, context)
    status.length_seen = status.Length
    return nothing
end

struct CountRuns <: AbstractNative_Pse_Count_ObservationModel end
PlantSimEngine.inputs_(::CountRuns) = NamedTuple()
PlantSimEngine.outputs_(::CountRuns) = (runs=0,)
function PlantSimEngine.run!(::CountRuns, status, environment, constants, context)
    status.runs += 1
    return nothing
end

struct PlantTotal <: AbstractNative_Pse_Plant_TotalModel end
PlantSimEngine.inputs_(::PlantTotal) = (lengths=Required(AbstractVector{<:Real}),)
PlantSimEngine.outputs_(::PlantTotal) = (total=0.0, count=0)
function PlantSimEngine.run!(::PlantTotal, status, environment, constants, context)
    status.total = sum(Float64, status.lengths; init=0.0)
    status.count = length(status.lengths)
    return nothing
end

"""Authored rectangular lamina law with width = length / 2; no calibration claim."""
struct LeafArea <: AbstractNative_Pse_Leaf_AreaModel end
PlantSimEngine.inputs_(::LeafArea) = (Length=Required(Real),)
PlantSimEngine.outputs_(::LeafArea) = (area=0.0,)
function PlantSimEngine.run!(::LeafArea, status, environment, constants, context)
    status.area = status.Length^2 / 2
    return nothing
end

struct ReadArea <: AbstractNative_Pse_Area_ObservationModel end
PlantSimEngine.inputs_(::ReadArea) = (area=Required(Real),)
PlantSimEngine.outputs_(::ReadArea) = (area_seen=0.0,)
function PlantSimEngine.run!(::ReadArea, status, environment, constants, context)
    status.area_seen = status.area
    return nothing
end

struct ExternalLength <: AbstractNative_Pse_External_LengthModel end
PlantSimEngine.inputs_(::ExternalLength) = NamedTuple()
PlantSimEngine.outputs_(::ExternalLength) = (Length=0.0,)
function PlantSimEngine.run!(::ExternalLength, status, environment, constants, context)
    status.Length += 1.0
    return nothing
end

struct NativeClock{T} <: AbstractNative_Pse_ClockModel
    increments::T
end
PlantSimEngine.inputs_(::NativeClock) = NamedTuple()
PlantSimEngine.outputs_(::NativeClock) = (development_increment=0.0, clock_calls=0)
function PlantSimEngine.run!(model::NativeClock, status, environment, constants, context)
    status.clock_calls += 1
    status.development_increment = model.increments[
        min(status.clock_calls, length(model.increments))]
    return nothing
end

struct DistributedLength <: AbstractNative_Pse_Distributed_LengthModel
    value::Float64
end
PlantSimEngine.inputs_(::DistributedLength) = NamedTuple()
PlantSimEngine.outputs_(::DistributedLength) = (Length=Distributed(Default(0.0)),)
function PlantSimEngine.run!(model::DistributedLength, status, environment, constants, context)
    targets = output_targets(context, (:Length,))
    for index in eachindex(object_ids(targets))
        targets.columns.Length[index] = model.value
    end
    return nothing
end

read_lengths(; scale=:IN, name=:length_reader) =
    ModelSpec(ReadLength(); name, on=Many(; scale))
count_runs(; scale=:GU, name=:counter) =
    ModelSpec(CountRuns(); name, on=Many(; scale))
plant_total(; scale=:IN, application=:length_reader) = ModelSpec(
    PlantTotal(); name=:plant_total, on=Many(scale=:Plant),
    inputs=(lengths=Many(; scale, within=Subtree(), application, var=:length_seen),),
)

native(model, plant_id=:p1) = Adapter.native_state(model, plant_id).native
objects(model, scale) = model_objects(model; scale)
object_ids_at(model, scale) = Set(object.id for object in objects(model, scale))
statuses(model, scale) = Dict(object.id => model_status(model, object)
    for object in objects(model, scale))

# Compare every changing arena field and the complete architecture RNG, including
# pending events and dead records. Observation tables alone cannot detect a
# materializer consuming a random word or modifying a future event.
snapshot(x::Union{Number,Symbol,AbstractString,Nothing,Missing}) = x
snapshot(x::AbstractArray) = (size(x), map(snapshot, collect(x)))
snapshot(x::Tuple) = map(snapshot, x)
snapshot(x) = NamedTuple{fieldnames(typeof(x))}(
    map(name -> snapshot(getfield(x, name)), fieldnames(typeof(x))))
function native_snapshot(model)
    plant = model.plant
    names = filter(!=(:parameters), fieldnames(typeof(plant)))
    return NamedTuple{names}(map(name -> snapshot(getfield(plant, name)), names))
end

function build(input=BRANCH46; id=:p1, seed=1, increment=1.0,
    applications=(), product_symbols=NamedTuple(), kwargs...)
    plant = Adapter.NativePlant(id, input; seed,
        development_increment=increment, product_symbols)
    return Adapter.scenario((plant,); applications, scales=SCALES,
        properties=PROPERTIES, kwargs...)
end

function expected_product_ids(model; plant_id=:p1, semantic=:Internode,
    leaf_lp_indices=())
    plant = native(model, plant_id).plant
    return Set(Adapter.native_object_id(plant_id, semantic, index)
        for (index, organ) in pairs(plant.organs)
        if organ.active && plant.axes[organ.axis].active &&
            ((plant.axes[organ.axis].lateral_index in leaf_lp_indices) ==
                (semantic === :Leaf)))
end

function check_direct_native_equivalence()
    @testset "Wrapper alone exposes no organs and preserves complete native state" begin
        for (input, seed, increment, steps) in (
            (BRANCH46, 1, 0.25, 4),
            (MERISIER, 17, 0.5, 4),
        )
            direct = Native.NativeModel(input; seed)
            model = build(input; seed, increment)
            @test length(objects(model, :Plant)) == 1
            @test isempty(objects(model, :Axis))
            @test isempty(objects(model, :GU))
            @test isempty(objects(model, :IN))
            @test isempty(objects(model, :Leaf))
            simulation = nothing
            for step in 1:steps
                if step == 1
                    simulation = run!(model; steps=1, outputs=:none)
                else
                    step!(simulation)
                end
                Native.advance_to!(direct, step * increment)
                @test isequal(native_snapshot(native(model)), native_snapshot(direct))
                @test Native.observations(native(model)) == Native.observations(direct)
                @test length(model_objects(model)) == 2 # Scene and native Plant only.
            end
        end
    end
end

function check_declared_scales_and_sparse_properties()
    @testset "Declared IN and GU consumers select actual native records" begin
        model = build(; applications=(read_lengths(),))
        run!(model; steps=1, outputs=:none)
        direct = Native.simulate(BRANCH46, 1.0)
        @test isequal(native_snapshot(native(model)), native_snapshot(direct))
        @test length(objects(model, :IN)) == 46
        @test object_ids_at(model, :IN) == expected_product_ids(model)
        @test isempty(objects(model, :Axis))
        @test isempty(objects(model, :GU))
        @test isempty(objects(model, :Leaf))
        for object in objects(model, :IN)
            status = model_status(model, object)
            @test status isa PlantSimEngine.Status
            @test Set(keys(status)) == Set((:Length, :length_seen))
            organ = native(model).plant.organs[object.id.value[3]]
            @test status.Length == Float64(organ.length)
            @test status.length_seen == Float64(organ.length)
            @test object.geometry !== organ
            @test !ismutable(object.geometry)
            for field in (:base, :tip, :frame, :length, :diameter_top, :diameter_bottom)
                @test getproperty(object.geometry, field) == getproperty(organ, field)
            end
        end

        gu_model = build(; applications=(count_runs(),))
        run!(gu_model; steps=1, outputs=:none)
        plant = native(gu_model).plant
        @test object_ids_at(gu_model, :GU) == Set(
            Adapter.native_object_id(:p1, :GrowthUnit, index)
            for (index, gu) in pairs(plant.growth_units)
            if gu.active && plant.axes[gu.axis].active)
        @test !isempty(objects(gu_model, :GU))
        @test all(status.runs == 1 for status in values(statuses(gu_model, :GU)))
        @test all(status isa PlantSimEngine.Status
            for status in values(statuses(gu_model, :GU)))
        @test all(Set(keys(status)) == Set((:runs,))
            for status in values(statuses(gu_model, :GU)))
        @test isempty(objects(gu_model, :IN))
        @test isempty(objects(gu_model, :Leaf))
        @test isempty(objects(gu_model, :Axis))
        @test all(object.geometry === nothing for object in objects(gu_model, :GU))

        axis_model = build(; applications=(count_runs(; scale=:Axis),))
        run!(axis_model; steps=1, outputs=:none)
        @test length(objects(axis_model, :Axis)) == 3
        @test all(object.geometry === nothing for object in objects(axis_model, :Axis))
        @test all(status.runs == 1 for status in values(statuses(axis_model, :Axis)))
        @test isempty(objects(axis_model, :IN))
        @test isempty(objects(axis_model, :GU))
        @test isempty(objects(axis_model, :Leaf))
    end
end

function check_explicit_leaf_roles_and_external_area()
    @testset "Explicit LP names classify products but do not request exposure" begin
        parameters = read_parameters(BRANCH46)
        lp_name = only(parameters.lateral_productions).name
        roles = Dict(lp_name => :Leaf)
        dormant = build(parameters; product_symbols=roles)
        run!(dormant; steps=1, outputs=:none)
        direct = Native.simulate(parameters, 1.0)
        @test count(organ -> organ.active, native(dormant).plant.organs) == 46
        @test isequal(native_snapshot(native(dormant)), native_snapshot(direct))
        @test Native.observations(native(dormant)) == Native.observations(direct)
        @test isempty(objects(dormant, :Leaf))
        @test isempty(objects(dormant, :IN))

        wood_only = build(parameters; product_symbols=roles,
            applications=(read_lengths(),))
        run!(wood_only; steps=1, outputs=:none)
        @test object_ids_at(wood_only, :IN) == expected_product_ids(wood_only;
            leaf_lp_indices=(1,))
        @test !isempty(objects(wood_only, :IN))
        @test length(objects(wood_only, :IN)) < 46
        @test isempty(objects(wood_only, :Leaf))

        leaves = build(parameters; product_symbols=roles,
            applications=(read_lengths(; scale=:Leaf),))
        run!(leaves; steps=1, outputs=:none)
        @test isequal(native_snapshot(native(leaves)), native_snapshot(direct))
        @test object_ids_at(leaves, :Leaf) == expected_product_ids(leaves;
            semantic=:Leaf, leaf_lp_indices=(1,))
        @test !isempty(objects(leaves, :Leaf))
        @test isempty(objects(leaves, :IN))
        @test all(:area ∉ keys(status) && :Area ∉ keys(status)
            for status in values(statuses(leaves, :Leaf)))

        missing_area = try
            build(parameters; product_symbols=roles,
                applications=(ModelSpec(ReadArea(); name=:area_reader,
                    on=Many(scale=:Leaf)),))
            nothing
        catch error
            error
        end
        @test missing_area isa ArgumentError
        @test occursin("area", lowercase(sprint(showerror, missing_area)))

        # The area consumer precedes its external writer in declaration order.
        area_model = build(parameters; product_symbols=roles, applications=(
            ModelSpec(ReadArea(); name=:area_reader, on=Many(scale=:Leaf)),
            ModelSpec(LeafArea(); name=:leaf_area, on=Many(scale=:Leaf)),
        ))
        run!(area_model; steps=1, outputs=:none)
        for status in values(statuses(area_model, :Leaf))
            @test status.area == status.Length^2 / 2
            @test status.area_seen == status.area
        end
    end
end

function check_lifecycle_order_and_ownership()
    @testset "Empty Many, newborn execution and reverse declaration order" begin
        empty_leaves = build(; applications=(plant_total(; scale=:Leaf),
            read_lengths(; scale=:Leaf)))
        run!(empty_leaves; steps=1, outputs=:none)
        empty_status = model_status(empty_leaves, only(objects(empty_leaves, :Plant)))
        @test empty_status.count == 0
        @test empty_status.total == 0.0
        @test isempty(objects(empty_leaves, :Leaf))
        @test isempty(objects(empty_leaves, :IN))
        @test count(organ -> organ.active, native(empty_leaves).plant.organs) == 46

        model = build(; increment=0.25,
            applications=(plant_total(), read_lengths()))
        @test isempty(objects(model, :IN))
        simulation = run!(model; steps=1, outputs=:none)
        for step in 1:4
            step > 1 && step!(simulation)
            plant_status = model_status(model, only(objects(model, :Plant)))
            @test object_ids_at(model, :IN) == expected_product_ids(model)
            @test plant_status.count == length(objects(model, :IN))
            @test plant_status.total == sum(
                Float64(organ.length) for organ in native(model).plant.organs
                if organ.active; init=0.0)
            @test all(status.Length == status.length_seen
                for status in values(statuses(model, :IN)))
        end
        @test length(objects(model, :IN)) == 46

        owned = build(; increment=0.5, applications=(
            read_lengths(),
            ModelSpec(ExternalLength(); name=:external_length, on=Many(scale=:IN)),
        ))
        owned_simulation = run!(owned; steps=1, outputs=:none)
        first_statuses = statuses(owned, :IN)
        @test !isempty(first_statuses)
        @test all(status.Length == status.length_seen == 1.0
            for status in values(first_statuses))
        step!(owned_simulation)
        @test isequal(native_snapshot(native(owned)),
            native_snapshot(Native.simulate(BRANCH46, 1.0)))
        after = statuses(owned, :IN)
        for (id, status) in first_statuses
            @test after[id] === status
            @test status.Length == status.length_seen == 2.0
        end
    end
end

function check_external_clock_and_full_seed()
    @testset "A PSE producer controls each native coupling horizon" begin
        increments = (0.25, 0.5, 0.25)
        model = build(; increment=99.0, applications=(
            plant_total(),
            read_lengths(),
            ModelSpec(NativeClock(increments); name=:clock, on=Many(scale=:Plant)),
        ))
        direct = Native.NativeModel(BRANCH46)
        simulation = nothing
        horizon = 0.0
        for step in eachindex(increments)
            if step == 1
                simulation = run!(model; steps=1, outputs=:none)
            else
                step!(simulation)
            end
            horizon += increments[step]
            Native.advance_to!(direct, horizon)
            plant_status = model_status(model, only(objects(model, :Plant)))
            @test plant_status.clock_calls == step
            @test plant_status.development_increment == increments[step]
            @test native(model).plant.time == horizon
            @test isequal(native_snapshot(native(model)), native_snapshot(direct))
            @test plant_status.count == length(objects(model, :IN))
            @test plant_status.total == sum(
                Float64(organ.length) for organ in direct.plant.organs
                if organ.active; init=0.0)
        end
    end

    @testset "Output-only newborns follow public PSE lifecycle order" begin
        # With no value dependency on architecture, this GU application is
        # ready before the external clock. New GUs are registered after its
        # first invocation and participate starting at the following step.
        model = build(; increment=99.0, applications=(
            count_runs(),
            ModelSpec(NativeClock((0.5, 0.5)); name=:clock,
                on=Many(scale=:Plant)),
        ))
        direct = Native.NativeModel(BRANCH46)
        simulation = run!(model; steps=1, outputs=:none)
        Native.advance_to!(direct, 0.5)
        @test isequal(native_snapshot(native(model)), native_snapshot(direct))
        first_statuses = statuses(model, :GU)
        @test !isempty(first_statuses)
        @test all(status.runs == 0 for status in values(first_statuses))
        step!(simulation)
        Native.advance_to!(direct, 1.0)
        @test isequal(native_snapshot(native(model)), native_snapshot(direct))
        for (id, status) in first_statuses
            @test model_status(model, id) === status
            @test status.runs == 1
        end
        plant = native(model).plant
        @test object_ids_at(model, :GU) == Set(
            Adapter.native_object_id(:p1, :GrowthUnit, index)
            for (index, gu) in pairs(plant.growth_units)
            if gu.active && plant.axes[gu.axis].active)
    end

    @testset "Native declarations preserve seeds above signed Int range" begin
        seed = (UInt64(1) << 63) + UInt64(37)
        @test seed > typemax(Int)
        model = build(MERISIER; seed, increment=0.5)
        direct = Native.NativeModel(MERISIER; seed)
        simulation = run!(model; steps=1, outputs=:none)
        Native.advance_to!(direct, 0.5)
        @test native(model).plant.rng.seed == seed
        @test isequal(native_snapshot(native(model)), native_snapshot(direct))
        step!(simulation)
        Native.advance_to!(direct, 1.0)
        @test isequal(native_snapshot(native(model)), native_snapshot(direct))
    end
end

function check_restricted_selectors()
    @testset "Explicit internode IDs limit projection and execution" begin
        ids = ntuple(i -> Adapter.native_object_id(:p1, :Internode, i), 2)
        for (requested, expected) in ((ids[1], (ids[1],)), (ids, ids))
            application = ModelSpec(CountRuns(); name=:restricted,
                on=Many(scale=:IN, id=requested))
            model = build(MERISIER; applications=(application,))
            run!(model; steps=4, outputs=:none)
            @test object_ids_at(model, :IN) == Set(expected)
            @test all(status.runs == 4 for status in values(statuses(model, :IN)))
        end
    end

    @testset "Explicit scopes, kinds and species constrain exposure" begin
        parameters = read_parameters(BRANCH46)
        plants = (
            Adapter.NativePlant(:p1, parameters; species=:target),
            Adapter.NativePlant(:p2, parameters; species=:target),
            Adapter.NativePlant(:p3, parameters; species=:other),
        )
        scales = (Axis=:Axis, GrowthUnit=:GU,
            Internode=(scale=:IN, kind=:wood), Leaf=:Leaf)
        for (selector, expected_plants) in (
            (Many(scale=:IN, kind=:wood, species=:target,
                within=Scope(ObjectId(:p2))), (:p2,)),
            (Many(scale=:IN, kind=:wood, species=:other), (:p3,)),
            (Many(scale=:IN, kind=:other, species=:target), ()),
        )
            model = Adapter.scenario(plants; scales, root_id=:custom_scene,
                applications=(ModelSpec(CountRuns(); name=:restricted,
                    on=selector),))
            run!(model; steps=1, outputs=:none)
            expected_ids = Set{ObjectId}()
            for plant_id in expected_plants
                union!(expected_ids, expected_product_ids(model; plant_id))
            end
            @test object_ids_at(model, :IN) == expected_ids
            @test all(object.kind === :wood for object in objects(model, :IN))
            @test all(status.runs == 1 for status in values(statuses(model, :IN)))
            @test isempty(objects(model, :Leaf))
            for plant_id in (:p1, :p2, :p3)
                @test count(organ -> organ.active,
                    native(model, plant_id).plant.organs) == 46
            end
        end
    end

    @testset "Distributed ownership follows each producer's relative output scope" begin
        parameters = read_parameters(BRANCH46)
        plants = (Adapter.NativePlant(:p1, parameters), Adapter.NativePlant(:p2, parameters))
        for (scope, externally_owned) in (
            (Subtree(), (:p1,)),
            (SelfPlant(), (:p1,)),
            (Self(), ()),
            (Ancestor(; scale=:Scene), (:p1, :p2)),
        )
            writer = ModelSpec(DistributedLength(987.0); name=:external_length,
                on=One(id=:p1), outputs_to=(OutputTo(Many(scale=:IN, within=scope)),))
            model = Adapter.scenario(plants; scales=SCALES, properties=PROPERTIES,
                applications=(read_lengths(), writer))
            run!(model; steps=1, outputs=:none)
            @test length(objects(model, :IN)) == 92
            for object in objects(model, :IN)
                plant_id, _, slot = object.id.value
                status = model_status(model, object)
                expected = plant_id in externally_owned ? 987.0 :
                    Float64(native(model, plant_id).plant.organs[slot].length)
                @test status.Length == status.length_seen == expected
            end
        end
        invalid = ModelSpec(DistributedLength(987.0); name=:invalid_scene_writer,
            on=One(scale=:Scene),
            outputs_to=(OutputTo(Many(scale=:IN, within=SelfPlant())),))
        @test_throws ArgumentError Adapter.scenario(plants; scales=SCALES,
            properties=PROPERTIES, applications=(read_lengths(), invalid))
        relation_writer = ModelSpec(DistributedLength(987.0); name=:relation_writer,
            on=One(id=:p1),
            outputs_to=(OutputTo(Many(scale=:IN, relation=:children)),))
        @test_throws ArgumentError Adapter.scenario(plants; scales=SCALES,
            properties=PROPERTIES, applications=(read_lengths(), relation_writer))
    end

    @testset "Foreign Plant instances do not receive native architecture" begin
        foreign = Object(:foreign_plant; scale=:Plant, parent=:scene,
            status=PlantSimEngine.Status((sentinel=7,)))
        template = CompositeModelTemplate((ModelSpec(CountRuns();
            name=:foreign_counter, on=One(scale=:Plant)),))
        instance = ObjectInstance(:foreign, template; root=foreign)
        model = build(; applications=(read_lengths(),), instances=(instance,))
        run!(model; steps=1, outputs=:none)
        foreign_status = model_status(model, :foreign_plant)
        @test foreign_status.sentinel == 7
        @test foreign_status.runs == 1
        @test :_native_pse_state ∉ keys(foreign_status)
        @test :development_increment ∉ keys(foreign_status)
        @test native(model).plant.time == 1.0
        @test length(objects(model, :IN)) == 46
    end

    @testset "Unborn organ-relative input scopes are explicit unsupported cases" begin
        parameters = read_parameters(BRANCH46)
        roles = Dict(only(parameters.lateral_productions).name => :Leaf)
        consumer = ModelSpec(PlantTotal(); name=:organ_area_total, on=Many(scale=:IN),
            inputs=(lengths=Many(scale=:Leaf, within=Subtree(), var=:area),))
        error = try
            build(parameters; product_symbols=roles,
                applications=(consumer, count_runs(; scale=:Leaf)))
            nothing
        catch caught
            caught
        end
        @test error isa ArgumentError
        @test occursin("unborn", lowercase(sprint(showerror, error)))

        # PSE defaults an unscoped plant input to Self(), so a Leaf selection
        # here is empty and must not demand a fictitious area on every leaf.
        plant_consumer = ModelSpec(PlantTotal(); name=:empty_plant_area,
            on=Many(scale=:Plant),
            inputs=(lengths=Many(scale=:Leaf, var=:area, from_status=true),))
        model = build(parameters; product_symbols=roles,
            applications=(plant_consumer, count_runs(; scale=:Leaf)))
        run!(model; steps=1, outputs=:none)
        status = model_status(model, :p1)
        @test status.count == 0
        @test status.total == 0.0
        @test !isempty(objects(model, :Leaf))
        @test all(:area ∉ keys(status) for status in values(statuses(model, :Leaf)))
    end
end

function check_independent_plants_and_identity()
    @testset "Repeated raw native IDs are namespaced and plant states are owned" begin
        parameters = read_parameters(BRANCH46)
        first_plant = Adapter.NativePlant(:p1, parameters; seed=31,
            development_increment=0.5)
        second_plant = Adapter.NativePlant(:p2, parameters; seed=31,
            development_increment=0.5)
        model = Adapter.scenario((first_plant, second_plant);
            applications=(plant_total(), read_lengths()), scales=SCALES,
            properties=PROPERTIES)
        first_native = native(model, :p1)
        second_native = native(model, :p2)
        @test first_native !== second_native
        @test first_native.plant !== second_native.plant
        @test first_native.plant.rng !== second_native.plant.rng
        @test first_native.plant.organs !== second_native.plant.organs
        simulation = run!(model; steps=1, outputs=:none)
        @test isequal(native_snapshot(first_native), native_snapshot(second_native))
        first_ids = expected_product_ids(model; plant_id=:p1)
        second_ids = expected_product_ids(model; plant_id=:p2)
        @test !isempty(first_ids)
        @test isempty(intersect(first_ids, second_ids))
        @test Set(id.value[3] for id in first_ids) ==
            Set(id.value[3] for id in second_ids)
        @test all(model_status(model, id) !== model_status(model,
            Adapter.native_object_id(:p2, :Internode, id.value[3])) for id in first_ids)
        for plant_object in objects(model, :Plant)
            plant_id = plant_object.id.value
            plant_status = model_status(model, plant_object)
            plant_ids = expected_product_ids(model; plant_id)
            @test plant_status.count == length(plant_ids)
            @test plant_status.total == sum(
                model_status(model, id).length_seen for id in plant_ids; init=0.0)
        end
        surviving = statuses(model, :IN)
        old_geometry = Dict(id => model_object(model, id).geometry
            for id in keys(surviving))
        old_geometry_values = Dict(id => snapshot(geometry)
            for (id, geometry) in old_geometry)
        step!(simulation)
        @test isequal(native_snapshot(first_native), native_snapshot(second_native))
        for (id, status) in surviving
            @test model_status(model, id) === status
            @test isequal(snapshot(old_geometry[id]), old_geometry_values[id])
            object = model_object(model, id)
            plant_id, _, slot = id.value
            organ = native(model, plant_id).plant.organs[slot]
            @test object.geometry !== organ
            for field in (:base, :tip, :frame, :length, :diameter_top, :diameter_bottom)
                @test getproperty(object.geometry, field) == getproperty(organ, field)
            end
        end
        second_before = native_snapshot(second_native)
        Native.advance_to!(first_native, 1.25)
        @test isequal(native_snapshot(second_native), second_before)
        @test first_native.plant.time != second_native.plant.time
    end

    @testset "Plant identity retains raw ID types when display spellings coincide" begin
        parameters = read_parameters(BRANCH46)
        integer_id = 1
        symbolic_id = Symbol("1")
        model = Adapter.scenario((
            Adapter.NativePlant(integer_id, parameters; seed=31),
            Adapter.NativePlant(symbolic_id, parameters; seed=31),
        ); applications=(read_lengths(),), scales=SCALES, properties=PROPERTIES)
        run!(model; steps=1, outputs=:none)
        integer_ids = expected_product_ids(model; plant_id=ObjectId(integer_id))
        symbolic_ids = expected_product_ids(model; plant_id=ObjectId(symbolic_id))
        @test length(integer_ids) == length(symbolic_ids) == 46
        @test isempty(intersect(integer_ids, symbolic_ids))
        @test object_ids_at(model, :IN) == union(integer_ids, symbolic_ids)
        @test native(model, ObjectId(integer_id)) !== native(model, ObjectId(symbolic_id))
        @test all(id.value[1] isa Int for id in integer_ids)
        @test all(id.value[1] isa Symbol for id in symbolic_ids)
        @test all(status.Length == status.length_seen
            for status in values(statuses(model, :IN)))
    end

    @testset "Pruning lifecycle removes objects and preserves survivor identity" begin
        # This byte-exact authored fixture has bearer deviations outside the
        # native analytic-geometry lane. Exercise its actual pruning rules with
        # geometry explicitly disabled on both sides; geometry has separate
        # qualified fixtures above.
        model = build(PRUNING; seed=709, geometry=false, applications=(
            count_runs(; scale=:IN, name=:internode_counter),
            count_runs(; scale=:GU, name=:gu_counter),
        ))
        direct = Native.NativeModel(PRUNING; seed=709)
        simulation = nothing
        previous = Dict{ObjectId,Any}()
        saw_removal = false
        saw_survivor = false
        for horizon in 1:5
            if horizon == 1
                simulation = run!(model; steps=1, outputs=:none)
            else
                step!(simulation)
            end
            Native.advance_to!(direct, horizon; geometry=false)
            @test isequal(native_snapshot(native(model)), native_snapshot(direct))
            @test object_ids_at(model, :IN) == expected_product_ids(model)
            current = merge(statuses(model, :IN), statuses(model, :GU))
            @test all(status isa PlantSimEngine.Status for status in values(current))
            removed = setdiff(Set(keys(previous)), Set(keys(current)))
            saw_removal |= !isempty(removed)
            for (id, status) in previous
                if haskey(current, id)
                    saw_survivor = true
                    @test current[id] === status
                else
                    @test id ∉ Set(object.id for object in model_objects(model))
                end
            end
            previous = current
        end
        @test saw_removal
        @test saw_survivor
        @test isempty(objects(model, :IN))
        @test isempty(objects(model, :GU))
    end
end

function check_rejected_selectors()
    @testset "Unsupported selectors fail clearly before simulation" begin
        for selector in (Many(scale=:UnknownNativeScale), Many())
            error = try
                build(; applications=(ModelSpec(CountRuns(); name=:invalid,
                    on=selector),))
                nothing
            catch caught
                caught
            end
            @test error isa ArgumentError
            @test occursin(r"(?i)scale|selector|ambiguous", sprint(showerror, error))
        end
        @test_throws ArgumentError build(; product_symbols=Dict("absent LP" => :Leaf))
    end

    @testset "Native property publication cannot overwrite foreign instance objects" begin
        for foreign_id in (:foreign_internode, (:other_plant, :Internode, 1),
            (:p1, :Internode, 123456))
            foreign_status = PlantSimEngine.Status((Length=987.0,))
            foreign = Object(foreign_id; scale=:IN, kind=:internode,
                parent=:p1, status=foreign_status)
            instance = ObjectInstance(:foreign, CompositeModelTemplate();
                root=:p1, objects=(foreign,))
            error = try
                build(; applications=(read_lengths(),), instances=(instance,))
                nothing
            catch caught
                caught
            end
            @test error isa ArgumentError
            @test occursin("foreign", lowercase(sprint(showerror, error)))
            @test foreign_status.Length == 987.0
        end
    end
end

function run_checks()
    @testset "Experimental native PSE selective boundary" begin
        check_direct_native_equivalence()
        check_declared_scales_and_sparse_properties()
        check_explicit_leaf_roles_and_external_area()
        check_lifecycle_order_and_ownership()
        check_external_clock_and_full_seed()
        check_restricted_selectors()
        check_independent_plants_and_identity()
        check_rejected_selectors()
    end
end

end # module NativePSEChecks
