module FieldTree

import AMAPSim as A

# Small constant laws substitute for the one-point curves and surfaces of the
# field-tree exercise. The full FPA reader runs at build time only.
struct Fixed
    value::Float64
end
A.valueat(f::Fixed, ::Real) = f.value
A.valueat(f::Fixed, ::Real, ::Real) = f.value

const ASSETS = joinpath(@__DIR__, "..", "src", "assets")
const BASE = A.read_parameters(joinpath(ASSETS, "tree-delayed.fpa"))
const RHYTHM = A.valueat(BASE.axis.growth.local_growth_rhythm, 0)
const TESTS = A.valueat(BASE.axis.growth.maximum_test_count, 0)
const IMMEDIATE_LIMIT = A.valueat(BASE.axis.topology.maximum_immediate_branching_order, 0)
const DIAMETER = A.valueat(BASE.axis.geometry.initial_organ_diameter, 0)
const RAD = A.LEGACY_DEGREE_TO_RADIAN

const MAX_STAGE = 12
# At most one child per segment. An immediate child can start in the
# same growth unit. Its own children are inhibited in these files.
const MAX_AXES = 1 + MAX_STAGE + MAX_STAGE * (MAX_STAGE + 1) ÷ 2
const STRIDE = 18

function dimensions(length_cm, degrees)
    one = Fixed(1.0)
    zero = Fixed(0.0)
    geometry = A.ParameterGroup((;
        initial_organ_length=Fixed(length_cm), initial_length_ratio_along_growth_unit=one,
        length_variation_lag=zero, length_variation_zone=zero, length_variation_ratio=one,
        initial_organ_diameter=Fixed(DIAMETER), initial_diameter_ratio_along_growth_unit=one,
        diameter_variation_lag=zero, diameter_variation_zone=zero, diameter_variation_ratio=one,
        initial_organ_insertion_angle=Fixed(degrees * RAD), insertion_angle_variation_ratio=one,
        insertion_angle_variation_lag=zero, insertion_angle_variation_zone=zero,
    ))
    return A.internode_dimensions(geometry, 0.0, 0.0, 0.0, 0.0),
           A.branch_insertion_angle(geometry, 1.0, 0.0)
end

# Orthonormal frame with the same axial and transverse directions as the
# legacy relative insertion used by the teaching models (mode 9).
const Point = NTuple{3,Float64}
const ORIGIN = (0.0, 0.0, 0.0)
point(v) = (Float64(v[1]), Float64(v[2]), Float64(v[3]))
small(v) = (Float32(v[1]), Float32(v[2]), Float32(v[3]))
dot(a, b) = a[1]*b[1] + a[2]*b[2] + a[3]*b[3]
cross(a, b) = (a[2]*b[3] - a[3]*b[2], a[3]*b[1] - a[1]*b[3], a[1]*b[2] - a[2]*b[1])
unit(a) = a ./ sqrt(dot(a, a))

struct Frame
    main::Point
    side::Point
end
function frame(main, side)
    e = unit(point(main))
    s = point(side)
    return Frame(e, unit(s .- dot(s, e) .* e))
end
function guarded(v)
    x, y, z = small(v)
    return (abs(x) < 1e-4 && abs(y) < 1e-4 ? 1f-4 : x, y, z)
end
function turn(v, normal, axis, angle, phase)
    tilt = A._legacy_bending_rotate(small(v), normal, -Float32(angle))
    return A._legacy_bending_rotate(tilt, axis, Float32(phase))
end
function insert(parent, angle, phase)
    normal = small(cross(parent.main, parent.side))
    axis = guarded(parent.main)
    return frame(turn(parent.main, normal, axis, angle, phase),
                 turn(parent.side, normal, axis, angle, phase))
end
function bend(direction, angle)
    main = guarded(direction)
    side = A._legacy_bending_secondary(main, 100f0)
    normal = A._legacy_bending_rotate(side, main, Float32(π/2); vector_order=true)
    bent = A._legacy_bending_rotate(main, normal, Float32(angle))
    return frame(bent, A._legacy_bending_secondary(bent, 1f0))
end

struct Axis
    parent::Int
    rank::Int
    order::Int
    birth::Float64
    attachment::Point
    bearer::Frame
end

# Header: row count, axis count, segment count. One row per segment plus a
# rank-zero point for every axis that has not elongated, including stage zero.
function record!(out, row, id, axis, rank, base, tip, radial, diameter, ornament)
    i = 3 + STRIDE * (row - 1)
    out[i+1] = id
    out[i+2] = axis.parent
    out[i+3] = axis.rank
    out[i+4] = axis.order
    out[i+5] = axis.birth
    out[i+6] = rank
    for j in 1:3
        out[i+6+j] = base[j]
        out[i+9+j] = tip[j]
        out[i+12+j] = radial[j]
    end
    out[i+16] = diameter
    out[i+17] = diameter
    out[i+18] = ornament
    return nothing
end

function grow(stage::Int32, order::Int32, immediate::Int32, length_cm::Float64,
              angle::Float64, divergence::Float64, young::Float64, nodes_per_unit::Int32)
    0 <= stage <= MAX_STAGE && 0 <= order <= 2 && 0 <= immediate <= 1 &&
        (nodes_per_unit == 1 || (nodes_per_unit == 2 && order == 1 && stage <= 3)) &&
        0.5 <= length_cm <= 2.0 && 20 <= angle <= 80 && 90 <= divergence <= 180 &&
        100 <= young <= 10000 || return Float64[]

    # In the node-by-node lesson both tests of a two-step unit succeed.
    # The workshop files realize only the first test of each unit.
    paired = nodes_per_unit == 2
    growth = A.ParameterGroup((local_growth_rhythm=Fixed(paired ? 0.5 : RHYTHM),
                               maximum_test_count=Fixed(paired ? 2.0 : TESTS)))
    timing = A.growth_unit_timing(growth, 0.0)
    interval = paired ? timing.time_per_test : timing.duration
    topology = (; maximum_branching_order_nature_zero=Fixed(Float64(order)),
                 maximum_immediate_branching_order=Fixed(IMMEDIATE_LIMIT))
    parameters = (; axis=(; topology))
    limit = A._maximum_nature_zero_branching_order(parameters, 0.0)
    size, insertion = dimensions(length_cm, angle)
    axes = Vector{Axis}(undef, MAX_AXES)
    axes[1] = Axis(0, 0, 0, 0.0, ORIGIN, Frame((0.,0.,1.), (1.,0.,0.)))
    out = zeros(Float64, 3 + STRIDE * MAX_AXES * MAX_STAGE)
    id = total = 1
    rows = segments = 0
    while id <= total
        axis = axes[id]
        # A new lateral waits for its own first apical test in both profiles.
        state = (; immediate_branching_order=immediate == 1 ? axis.order : 0,
                  growth_unit_index=0, initial_dormancy=nothing, vigor=(; reference_age=0.0))
        n = 0
        first_test = axis.birth + timing.time_per_test
        if !A._immediate_branching_limit(state, parameters, 0).exceeded
            while first_test + n * interval <= stage
                n += 1
            end
        end
        base = axis.attachment
        if n == 0
            rows += 1
            record!(out, rows, id, axis, 0, base, base, ORIGIN, 0.0, 0)
        else
            f = axis.bearer
            if id != 1
                phase = mod((axis.rank - 1) * (divergence * RAD), 2π)
                f = insert(axis.bearer, insertion, phase)
                offset = A._legacy_radial_attachment_offset(axis.bearer.main, f.main, size.diameter)
                base = base .+ point(offset)
            end
            profile = A.initialize_axis_bending(young, f.main[3], n, 0.0)
            for rank in 1:n
                unit = paired ? ((rank + 1) >> 1) : rank
                if rank > 1
                    # The last unit can still be incomplete at this observation.
                    in_unit = paired ? min(2, n - 2*(unit-1)) : 1
                    step = A.axis_bending_increment(profile, f.main[3], young, rank-1, in_unit, n, 1.0)
                    f = bend(f.main, -step)
                end
                tip = base .+ size.length .* f.main
                rows += 1
                segments += 1
                # Optional display layer E. One blade at the tip of each
                # internode. The second node of a lateral bears a flower,
                # then a fruit once the next internode extends. These
                # illustrative organs never enter the FPA branching queue.
                turn_angle = (rank - 1) * (divergence * RAD)
                radial = -cos(turn_angle) .* f.side .- sin(turn_angle) .* cross(f.main, f.side)
                ornament = axis.order > 0 && rank == 2 ? (n == 2 ? 1 : 2) : 0
                record!(out, rows, id, axis, rank, base, tip, radial, size.diameter, ornament)
                if axis.order < limit
                    # Immediate at emission, delayed at the end of the bearing unit.
                    birth = immediate == 1 ? first_test + (rank-1) * interval :
                            axis.birth + unit * timing.duration
                    if birth <= stage
                        total += 1
                        axes[total] = Axis(id, rank, axis.order+1, birth, tip, f)
                    end
                end
                base = tip
            end
        end
        id += 1
    end
    out[1] = rows
    out[2] = total
    out[3] = segments
    return out
end

read_value(data::Vector{Float64}, index::Int32) = data[Int(index)+1]

end
