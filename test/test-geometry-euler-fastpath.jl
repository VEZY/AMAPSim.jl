@testitem "Neutral Euler reconstruction preserves geometry, aliases, and RNG" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using Random: Xoshiro
    using Serialization: serialize

    euler_aliases = (
        :XEuler, :x_euler, :xeuler,
        :YEuler, :y_euler, :yeuler,
        :ZEuler, :z_euler, :zeuler,
    )

    function rng_state(rng)
        buffer = IOBuffer()
        serialize(buffer, copy(rng))
        return take!(buffer)
    end

    function two_plants()
        first_plant = build_initial_topology(
            internode_length=1.3,
            internode_width=0.2,
        )
        second_plant = add_initial_plant!(
            first_plant.scene;
            plant_index=2,
            position=(2.0, 0.0, 0.0),
            internode_length=0.9,
            internode_width=0.15,
        )
        return first_plant, second_plant
    end

    function euler_state(scene)
        return [
            (
                node_id(node),
                [(haskey(node_attributes(node), name),
                  get(node_attributes(node), name, nothing)) for name in euler_aliases],
            ) for node in traverse(scene, identity)
        ]
    end

    function geometry_state(scene)
        organs = sort!(filter(traverse(scene, identity)) do node
            symbol(node) == :Internode
        end; by=node_id)
        return map(organs) do organ
            geometry = organ[:geometry]
            mesh = PlantGeom.refmesh_to_mesh(organ)
            return (
                node_id(organ),
                PlantGeom.get_transformation_matrix(
                    geometry.transformation;
                    coordinate_scale=1.0,
                ),
                collect(PlantGeom.GeometryBasics.coordinates(mesh)),
                collect(PlantGeom.GeometryBasics.faces(mesh)),
            )
        end
    end

    function compare_default_to_unadapted!(scene)
        reference = deepcopy(scene)
        prior_euler = euler_state(scene)
        actual_rng = Xoshiro(47)
        reference_rng = Xoshiro(47)
        actual_error = try
            build_geometry!(scene; rng=actual_rng)
            nothing
        catch exception
            exception
        end
        # An empty explicit prototype dictionary retains the same default
        # internode prototype while exercising ordinary attribute resolution.
        reference_error = try
            build_geometry!(
                reference;
                rng=reference_rng,
                organ_prototypes=Dict{Symbol,PlantGeom.AbstractMeshPrototype}(),
            )
            nothing
        catch exception
            exception
        end
        # Ordinary PlantGeom behavior is the reference, including explicit
        # validation errors. Unexpected identical exceptions must still fail.
        @test actual_error === nothing || actual_error isa ArgumentError
        @test reference_error === nothing || reference_error isa ArgumentError
        @test typeof(actual_error) === typeof(reference_error)
        if actual_error === nothing && reference_error === nothing
            @test isequal(geometry_state(scene), geometry_state(reference))
        elseif actual_error isa ArgumentError && reference_error isa ArgumentError
            @test sprint(showerror, actual_error) == sprint(showerror, reference_error)
        end
        @test isequal(euler_state(scene), prior_euler)
        @test isequal(euler_state(reference), prior_euler)
        @test rng_state(actual_rng) == rng_state(reference_rng)
        return scene
    end

    plain, _ = two_plants()
    @test all(traverse(plain.scene, identity)) do node
        all(name -> !haskey(node_attributes(node), name), euler_aliases)
    end
    compare_default_to_unadapted!(plain.scene)

    # Existing uppercase and lowercase aliases must retain their actual
    # effect, including on a later organ after a completely Euler-free one.
    # A synthetic uppercase column on the first organ would shadow the later
    # lowercase alias in the shared columnar store.
    for name in euler_aliases
        actual, later = two_plants()
        later.internode[name] = pi / 5
        unrotated, _ = two_plants()
        build_geometry!(unrotated.scene)
        compare_default_to_unadapted!(actual.scene)
        @test !isequal(
            last(geometry_state(actual.scene)),
            last(geometry_state(unrotated.scene)),
        )
    end

    # Null columns and nonnumeric aliases retain ordinary PlantGeom behavior;
    # no invalid value may silently turn into an injected numeric rotation.
    for value in (nothing, missing, "not an angle")
        for name in euler_aliases
            actual, later = two_plants()
            later.internode[name] = value
            compare_default_to_unadapted!(actual.scene)
        end
    end

    # Values on containers are outside the drawable geometry, but still
    # create columns shared with drawable nodes. They disable the adapter for
    # the whole requested scope, rather than only for the particular organ.
    for name in euler_aliases
        actual, _ = two_plants()
        actual.growth_unit[name] = 0.23
        before = euler_state(actual.scene)
        _, source_by_view, _, _, _, _ = AMAPSim._build_geometry_view(
            actual.scene, 8, false, Xoshiro(0), StandardSampling(),
            nothing, nothing, nothing,
        )
        @test isequal(euler_state(actual.scene), before)
        @test all(keys(source_by_view)) do view_organ
            get(node_attributes(view_organ), :ZEuler, nothing) !== 0.0
        end
        compare_default_to_unadapted!(actual.scene)
    end

    # Copying source attributes omits `nothing`, while `missing` survives and
    # is invalid for sympodial realization. Preserve both the successful and
    # error paths, including the complete RNG state after the direction draw.
    for invalid_z in (nothing, missing)
        actual, _ = two_plants()
        actual.internode[:SympodialTransition] = true
        actual.internode[:SympodialPlanar] = true
        actual.internode[:SympodialAngle] = 0.2
        actual.internode[:ZEuler] = invalid_z
        reference = deepcopy(actual.scene)
        actual_rng = Xoshiro(52)
        reference_rng = Xoshiro(52)
        prototypes = Dict{Symbol,PlantGeom.AbstractMeshPrototype}()
        if invalid_z === nothing
            @test build_geometry!(actual.scene; rng=actual_rng) === actual.scene
            @test build_geometry!(reference; rng=reference_rng,
                organ_prototypes=prototypes) === reference
            @test isequal(geometry_state(actual.scene), geometry_state(reference))
        else
            @test_throws ArgumentError build_geometry!(actual.scene; rng=actual_rng)
            @test_throws ArgumentError build_geometry!(reference; rng=reference_rng,
                organ_prototypes=prototypes)
        end
        @test rng_state(actual_rng) == rng_state(reference_rng)
        @test isequal(euler_state(actual.scene), euler_state(reference))
    end
end

@testitem "Custom geometry prototypes retain absent Euler parameter aliases" begin
    using AMAPSim
    using AMAPSim.Modeling
    using MultiScaleTreeGraph
    using PlantGeom
    using Random: Xoshiro

    topology = build_initial_topology(
        internode_length=1.0,
        internode_width=0.2,
    )
    resolved_offset = Ref{Any}(nothing)
    prototype = PlantGeom.PointMapPrototype(
        PlantGeom.lamina_refmesh("Euler alias regression"; n_long=4, n_half=2);
        defaults=(offset=0.37,),
        attr_aliases=(offset=(:ZEuler,),),
        intrinsic_shape=params -> begin
            resolved_offset[] = params.offset
            return point -> (point[1], point[2], point[3] + params.offset * point[1])
        end,
        normalize=true,
        warn=false,
    )
    prototypes = Dict(:Internode => prototype)
    _, source_by_view, _, _, _, _ = AMAPSim._build_geometry_view(
        topology.scene, 8, false, Xoshiro(0), StandardSampling(),
        nothing, nothing, prototypes,
    )
    view_organ = only(keys(source_by_view))
    @test resolved_offset[] === 0.37
    @test !haskey(node_attributes(view_organ), :ZEuler)
    @test !haskey(node_attributes(topology.internode), :ZEuler)
    @test PlantGeom.effective_parameters(view_organ, prototype).offset === 0.37

    build_geometry!(topology; organ_prototypes=prototypes)
    @test resolved_offset[] === 0.37
    @test topology.internode[:geometry] isa PlantGeom.PointMappedGeometry
    @test !haskey(node_attributes(topology.internode), :ZEuler)
    @test PlantGeom.nvertices(PlantGeom.refmesh_to_mesh(topology.internode)) > 0
end
