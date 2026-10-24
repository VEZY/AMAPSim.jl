@testmodule AMAPSimFrustumMeshAudit begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom
    using LinearAlgebra: cross, dot, norm
    using SHA: sha256

    const GB = PlantGeom.GeometryBasics
    # Only this exact released source has the known inward-winding defect.
    # Every other source is tested strictly, including corrected development
    # checkouts that still report 0.20.0. No mesh observation selects this flag.
    const KNOWN_RELEASED_INWARD_WINDING = Base.pkgversion(PlantGeom) == v"0.20.0" &&
        bytes2hex(sha256(read(joinpath(pkgdir(PlantGeom), "src", "meshes", "extrusion.jl")))) ==
        "4943797e5cfb3a72769df9429ae4cc3bce6fadb1acb8db5f485a7c7fc77080b4"
    # Geometry and dimensions are centimetres. These small, well-conditioned
    # meshes use Float64 materialization; this is not a tolerance on C++ frames.
    const AREA_ATOL = 1.0e-10
    const AREA_RTOL = 1.0e-10
    const LENGTH_ATOL = 1.0e-11
    const DEGENERATE_TWICE_AREA = 1.0e-12

    function fixture(bottom_radius, top_radius, height)
        topology = build_initial_topology(;
            position=(1.25, -2.5, 0.75), internode_length=0.8,
            internode_width=2 * bottom_radius,
        )
        # A successor's basal diameter comes from its predecessor's top
        # diameter. Build a genuine second botanical owner to exercise that
        # AMAPSim rule instead of supplying a tapered PlantGeom tube directly.
        phytomer = AMAPSim._amapsim_node(
            topology.phytomer, :<, :Phytomer, 2, AMAPSIM_MTG_SCALES.phytomer;
            attributes=(AxisPhytomerIndex=2, GrowthUnitPhytomerIndex=2,
                CyclePhytomerIndex=2, ZonePhytomerIndex=2,
                LegacyAxisTestIndex=2, LegacyGrowthUnitTestIndex=2,
                LegacyCycleTestIndex=2, LegacyZoneTestIndex=2,
                AxisInternodeIndex=2, GrowthUnitInternodeIndex=2,
                CycleInternodeIndex=2),
        )
        organ = PlantGeom.emit_internode!(phytomer;
            index=1, scale=AMAPSIM_MTG_SCALES.organ, link=:/,
            length=height, width=2 * top_radius, thickness=2 * top_radius,
            attributes=(OrganIndex=1, RuntimeScaffold=false), bump_scene=false,
        )
        return topology, organ
    end

    function boundary_components(edges)
        adjacent = Dict{Int,Vector{Int}}()
        for ((a, b), orientations) in edges
            length(orientations) == 1 || continue
            push!(get!(adjacent, a, Int[]), b)
            push!(get!(adjacent, b, Int[]), a)
        end
        pending = Set(keys(adjacent))
        components = 0
        while !isempty(pending)
            components += 1
            stack = [first(pending)]
            while !isempty(stack)
                vertex = pop!(stack)
                vertex in pending || continue
                delete!(pending, vertex)
                append!(stack, adjacent[vertex])
            end
        end
        return components, all(length(neighbors) == 2 for neighbors in values(adjacent))
    end

    function inspect_mesh(organ)
        geometry = organ[:geometry]
        mesh = PlantGeom.refmesh_to_mesh(organ)
        points = [Float64.(collect(point)) for point in GB.coordinates(mesh)]
        faces = [Tuple(Int.(collect(face))) for face in GB.faces(mesh)]
        all(length(face) == 3 for face in faces) || error("expected triangle mesh")
        all(all(index -> 1 <= index <= length(points), face) for face in faces) ||
            error("out-of-range mesh index")
        base = Float64.(collect(geometry.transformation(first(geometry.path))))
        tip = Float64.(collect(geometry.transformation(last(geometry.path))))
        height = norm(tip - base)
        main = height > LENGTH_ATOL ? (tip - base) / height : [0.0, 0.0, 1.0]
        origin = reduce(+, points) / length(points)
        edges = Dict{Tuple{Int,Int},Vector{Int}}()
        area = volume = lateral_area = 0.0
        degenerate = 0
        side_outward = cap_outward = true
        for face in faces
            a, b, c = points[collect(face)]
            twice_normal = cross(b - a, c - a)
            twice_area = norm(twice_normal)
            triangle_area = twice_area / 2
            area += triangle_area
            volume += dot(a - origin, cross(b - origin, c - origin)) / 6
            for (u, v) in ((face[1], face[2]), (face[2], face[3]), (face[3], face[1]))
                push!(get!(edges, minmax(u, v), Int[]), u < v ? 1 : -1)
            end
            if twice_area <= DEGENERATE_TWICE_AREA
                degenerate += 1
                continue
            end
            normal = twice_normal / twice_area
            centroid = (a + b + c) / 3
            distances = [dot(point - base, main) for point in (a, b, c)]
            bottom_cap = all(abs(distance) <= LENGTH_ATOL for distance in distances)
            top_cap = all(abs(distance - height) <= LENGTH_ATOL for distance in distances)
            if bottom_cap
                cap_outward &= dot(normal, -main) > 1 - LENGTH_ATOL
            elseif top_cap
                cap_outward &= dot(normal, main) > 1 - LENGTH_ATOL
            else
                radial = centroid - base - dot(centroid - base, main) * main
                side_outward &= dot(normal, radial) > LENGTH_ATOL
                lateral_area += triangle_area
            end
        end
        components, boundary_cycles = boundary_components(edges)
        orientation_conflicts = count(values(edges)) do orientations
            length(orientations) == 2 && sum(orientations) != 0
        end
        return (; points, faces, area, volume, lateral_area, degenerate,
            side_outward, cap_outward, boundary_components=components,
            boundary_cycles,
            boundary_edges=count(orientations -> length(orientations) == 1, values(edges)),
            nonmanifold_edges=count(orientations -> length(orientations) > 2, values(edges)),
            orientation_conflicts,
            euler_characteristic=length(points) - length(edges) + length(faces),
        )
    end

    function analytic_frustum(bottom_radius, top_radius, height, sides, capped)
        # Independent regular-polygon geometry: each lateral face is a
        # trapezoid whose apothem changes by (R-r)*cos(pi/n).
        polygon_lateral = sides * (bottom_radius + top_radius) * sin(pi / sides) *
            hypot(height, (bottom_radius - top_radius) * cos(pi / sides))
        polygon_factor = sides * sin(2pi / sides) / 2
        caps = capped ? polygon_factor * (bottom_radius^2 + top_radius^2) : 0.0
        round_lateral = pi * (bottom_radius + top_radius) *
            hypot(height, bottom_radius - top_radius)
        round_caps = capped ? pi * (bottom_radius^2 + top_radius^2) : 0.0
        radial_sum = bottom_radius^2 + bottom_radius * top_radius + top_radius^2
        return (; area=polygon_lateral + caps, lateral_area=polygon_lateral,
            round_area=round_lateral + round_caps,
            volume=polygon_factor * height * radial_sum / 3,
            round_volume=pi * height * radial_sum / 3)
    end
end

@testitem "AMAPSim internode meshes converge to independent frustum geometry" setup=[AMAPSimFrustumMeshAudit] begin
    using AMAPSim, AMAPSim.Modeling, MultiScaleTreeGraph, PlantGeom
    Audit = AMAPSimFrustumMeshAudit

    for (bottom_radius, top_radius) in ((0.5, 0.5), (0.75, 0.25)), capped in (false, true)
        @testset "radii $bottom_radius/$top_radius, capped=$capped" begin
            height = 2.5
            topology, organ = Audit.fixture(bottom_radius, top_radius, height)
            signature = topology_signature(topology.scene)
            area_errors, volume_errors = Float64[], Float64[]
            for sides in (4, 8, 16, 32)
                build_geometry!(topology; internode_sides=sides, cap_ends=capped)
                observed = Audit.inspect_mesh(organ)
                expected = Audit.analytic_frustum(bottom_radius, top_radius, height, sides, capped)
                @test organ[:geometry] isa PlantGeom.ExtrudedTubeGeometry
                @test topology_signature(topology.scene) == signature
                @test all(all(isfinite, point) for point in observed.points)
                @test observed.degenerate == 0
                @test observed.area ≈ expected.area atol=Audit.AREA_ATOL rtol=Audit.AREA_RTOL
                @test observed.lateral_area ≈ expected.lateral_area atol=Audit.AREA_ATOL rtol=Audit.AREA_RTOL
                @test observed.area < expected.round_area
                @test observed.nonmanifold_edges == 0
                @test observed.orientation_conflicts == 0
                @test observed.boundary_components == (capped ? 0 : 2)
                @test observed.boundary_cycles
                @test observed.boundary_edges == (capped ? 0 : 2 * sides)
                @test observed.euler_characteristic == (capped ? 2 : 0)
                # Preserve known failures only for the authenticated old source;
                # all other dependencies must satisfy the scientific gates.
                # Do not repair triangles or use abs(volume) to claim success.
                @test observed.side_outward broken=Audit.KNOWN_RELEASED_INWARD_WINDING
                push!(area_errors, (expected.round_area - observed.area) / expected.round_area)
                if capped
                    @test observed.cap_outward broken=Audit.KNOWN_RELEASED_INWARD_WINDING
                    @test observed.volume > 0 broken=Audit.KNOWN_RELEASED_INWARD_WINDING
                    @test isapprox(observed.volume, expected.volume;
                        atol=Audit.AREA_ATOL, rtol=Audit.AREA_RTOL) broken=Audit.KNOWN_RELEASED_INWARD_WINDING
                    push!(volume_errors, abs(expected.round_volume - observed.volume) / expected.round_volume)
                end
            end
            @test all(diff(area_errors) .< 0)
            @test last(area_errors) < 0.01
            if capped
                @test all(diff(volume_errors) .< 0) broken=Audit.KNOWN_RELEASED_INWARD_WINDING
                @test last(volume_errors) < 0.01 broken=Audit.KNOWN_RELEASED_INWARD_WINDING
            end
        end
    end
end

@testitem "Collapsed AMAPSim internodes retain explicit degenerate mesh diagnostics" setup=[AMAPSimFrustumMeshAudit] begin
    using AMAPSim, AMAPSim.Modeling, PlantGeom
    Audit = AMAPSimFrustumMeshAudit

    for (radius, height) in ((0.0, 2.5), (0.5, 0.0)), capped in (false, true)
        topology, organ = Audit.fixture(radius, radius, height)
        build_geometry!(topology; internode_sides=8, cap_ends=capped)
        observed = Audit.inspect_mesh(organ)
        @test all(all(isfinite, point) for point in observed.points)
        @test isfinite(observed.area)
        @test isfinite(observed.volume)
        @test !isempty(observed.faces)
        # Zero radius collapses every face. Zero length collapses the lateral
        # surface, but two coincident, opposite cap fans can retain positive
        # surface area. Neither is a regular closed three-dimensional solid.
        @test observed.degenerate > 0
        if iszero(radius) || !capped
            @test observed.degenerate == length(observed.faces)
            @test observed.area ≈ 0.0 atol=Audit.AREA_ATOL
        else
            @test observed.degenerate < length(observed.faces)
            @test observed.area ≈ 8 * sin(2pi / 8) * radius^2 atol=Audit.AREA_ATOL
        end
        @test observed.volume ≈ 0.0 atol=Audit.AREA_ATOL
    end
end
