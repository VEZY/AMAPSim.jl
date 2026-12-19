# SPDX-License-Identifier: GPL-3.0-or-later
# The LP64 stream uses the routines and constants of dev/native/random.jl,
# derived from A. Fog's AMAPsim mersenne.cpp (2001–2004, GNU GPL).
# Growth and geometry follow AMAPsim by Jean-François Barczi and contributors
# (LGPL-3.0-or-later). See dev/native and the build instructions in README.md.
module Cherry
import AMAPSim as A
import ..NativeAMAP as Native
const RNG = Native.NativeAMAPLegacyRNG
const Geo = Native.NativeAMAPPlantGeometry
const Bending = Native.NativeAMAPGeometryBending
const Scalars = Native.NativeAMAPGeometryScalars
const MAX_AXES = 4096
const MAX_STAGE = 6
const MAX_SEED = 100
const LEAF = 600
# Offsets in the packed profile, shared with the table generator.
const UNIT = (count=1, occurrence=2, length=3, diameter=4, thickening=5,
              thickening_zone=6, angle=7, angle_ratio=8, angle_zone=9, young=10,
              noise=11, straightening=12, terminal_zone=13, inflexion=14,
              divergence=15, phase=16)
const SITE = (initial=1, stay0=2, stay1=3, child=4, leaf=5, ratio=6)

# One LP64 growth stream. Geometry draws use separate structural indices.
# The historical generator twists *before* returning its first word.
function stream(seed)
    words = Vector{UInt64}(undef, RNG.STATE_WORDS)
    words[1] = UInt64(seed)
    for i in 1:RNG.STATE_WORDS-1
        word = words[i]
        words[i+1] = UInt64(1812433253) * (word ⊻ (word >> 30)) + UInt64(i)
    end
    return words
end

function uniform(words, index)
    n = RNG.STATE_WORDS
    at = mod(index-1, n) + 1
    if at == 1
        for i in 1:n
            y = (words[i] & RNG.UPPER_MASK) | (words[i == n ? 1 : i+1] & RNG.LOWER_MASK)
            j = i + RNG.SPLIT
            words[i] = words[j > n ? j-n : j] ⊻ (y >> 1) ⊻ (isodd(y) ? RNG.MAG : UInt64(0))
        end
    end
    return Float32(Float64(RNG.temper(words[at])) * RNG.INV_UINT64_RANGE)
end

# The two guaranteed residence draws at initialization and one on completion
# advance the cursor as well. Never skip a twist crossed by those draws.
function skip(words, draws, amount)
    for i in draws+1:draws+amount
        mod(i-1, RNG.STATE_WORDS) == 0 && uniform(words, i)
    end
    return draws + amount
end

struct Axis
    id::Int
    parent::Int       # local index, including axes waiting for their first unit
    bearer::Int       # one-based rank on the parent
    order::Int
    age::Int          # zero-based initial reference age
    year::Int         # first season
    birth::Float64
end

unit(table, age) = Int(table[age+1])
site(offset, i) = offset + length(UNIT) + length(SITE) * (i-1)
count_at(table, age) = Int(table[unit(table, age)+UNIT.count])

# A complete season has one growth unit on each existing woody axis. At a
# common time the native queue visits deeper axes, then later births first.
# A leaf dispatches before the next wood event and lives for one season.
function develop!(axes, table, stage, seed)
    words = stream(seed)
    draws = skip(words, 0, 2)
    axes[1] = Axis(1, 0, 0, 0, 0, 1, 0.)
    id = total = 1
    ranks = zeros(Int, MAX_AXES)
    for year in 1:stage
        cohort = total
        longest = deepest = 0
        for k in 1:cohort
            a = axes[k]
            longest = max(longest, count_at(table, a.age+year-a.year))
            deepest = max(deepest, a.order)
        end
        time = Float64(year-1)
        for i in 1:longest
            time += 1/400
            for order in deepest:-1:0, k in cohort:-1:1
                a = axes[k]
                a.order == order || continue
                age = a.age + year - a.year
                u = unit(table, age)
                n = Int(table[u+UNIT.count])
                i <= n || continue
                ranks[k] += 1
                if i == n
                    draws = skip(words, draws, 1)
                    occurrence = Float32(table[u+UNIT.occurrence])
                    if occurrence > 0 && order < 6
                        # LP1 scans from the tip back to the base. Markov
                        # state is updated even if the axillary trial fails.
                        branched = false
                        prior = -1.0
                        for j in n:-1:1
                            s = site(u, j)
                            initial = table[s+SITE.initial]
                            reset = initial != prior
                            threshold = Float32(reset ? initial : table[s+(branched ? SITE.stay1 : SITE.stay0)])
                            stay = threshold >= 1
                            if 0 < threshold < 1
                                draws += 1
                                stay = uniform(words, draws) < threshold
                            end
                            branched = (reset || !branched) ? !stay : stay
                            prior = initial
                            branched || continue
                            draws += 1
                            uniform(words, draws) < occurrence || continue
                            draws = skip(words, draws, 2)
                            id += 1
                            total += 1
                            total <= MAX_AXES || return (0, 0)
                            axes[total] = Axis(id, k, ranks[k]-n+j, order+1,
                                Int(table[s+SITE.child]), year+1, Float64(year))
                        end
                    end
                end
                if table[site(u,i)+SITE.leaf] == 1
                    # LP2 follows the LP1 scan, including on the last node.
                    # Pruned leaves still consumed three draws and an ID.
                    draws = skip(words, draws, 3)
                    id += 1
                    if year == stage
                        total += 1
                        total <= MAX_AXES || return (0, 0)
                        axes[total] = Axis(id, k, ranks[k], order, LEAF, year, time-1/400)
                    end
                end
            end
        end
    end
    return total, draws
end

# Rows are grouped by axis. Zero rank is a delayed axis that has not
# elongated yet. Preserve full frames for the LineTree drawing convention.
const STRIDE = 27
const META = 4
function row!(out, offset, axis, parent, rank, age, gu, base, tip, bottom, top, frame, length_cm)
    out[offset+1] = axis.id
    out[offset+2] = parent
    out[offset+3] = axis.bearer
    out[offset+4] = axis.order
    out[offset+5] = axis.age
    out[offset+6] = axis.birth
    out[offset+7] = rank
    out[offset+8] = age
    out[offset+9] = gu
    out[offset+16] = bottom
    out[offset+17] = top
    out[offset+27] = length_cm
    for j in 1:3
        out[offset+9+j] = base[j]
        out[offset+12+j] = tip[j]
        out[offset+17+j] = frame[1][j]
        out[offset+20+j] = frame[2][j]
        out[offset+23+j] = frame[3][j]
    end
    return nothing
end
point(data, i) = (Float32(data[i+1]), Float32(data[i+2]), Float32(data[i+3]))

function geometry!(out, start, table, axes, k, stage, seed)
    axis = axes[k]
    leaf = axis.age == LEAF
    units = stage-axis.year+1
    parent = axis.parent == 0 ? 0 : axes[axis.parent].id
    offset = start[k]
    if units == 0
        row!(out, offset, axis, parent, 0, axis.age, 0, Geo.Core.ZERO3, Geo.Core.ZERO3,
            0f0, 0f0, Geo.Core.INITIAL_FRAME, 0f0)
        return
    end
    n = (start[k+1]-offset) ÷ STRIDE
    u = unit(table, axis.age)
    final = unit(table, axis.age+units-1)
    angle = Float32(table[u+UNIT.angle])
    phase = 0f0
    reference = Geo.Core.INITIAL_FRAME
    base = Geo.Core.ZERO3
    d = axis.order + Int(leaf)
    draw = RNG.geometry_alea(seed, 3 + mod(d+max(1, axis.bearer), RNG.STREAMS-3))
    if parent != 0
        b = start[axis.parent] + (axis.bearer-1)*STRIDE
        reference = (point(out, b+17), point(out, b+20), point(out, b+23))
        # Repeated Float32 additions are significant for mature shoots.
        for j in 0:axis.bearer-2
            age = Int(out[start[axis.parent]+j*STRIDE+8])
            phase += Float32(table[unit(table, age)+UNIT.divergence])
        end
        phase += Float32(table[unit(table, Int(out[b+8]))+UNIT.phase])
        pos = stage-axes[axis.parent].year-Int(out[b+9])+Int(leaf)
        if pos > 0
            angle = Scalars.reversed_linear(1, 0, angle*Float32(table[u+UNIT.angle_ratio]),
                trunc(Int, table[u+UNIT.angle_zone]), angle, pos)
        end
    end
    noise = Float32(table[u+UNIT.noise])
    frame = leaf ? Geo.insertion_frame(reference, angle, phase, 6, noise, draw) :
                   Geo.insertion_frame(reference, angle, phase, 1, noise, draw)
    if leaf
        # The single-organ bending angle is zero in merisier, but the
        # operation levels the transverse axes before insertion.
        frame = Geo.bend(frame, 0f0)
    end
    if parent != 0
        b = start[axis.parent] + (axis.bearer-1)*STRIDE
        bearer = (; base=point(out, b+9), length=Float32(out[b+27]),
                    diameter_top=Float32(out[b+17]), frame=reference)
        base = Geo.attachment_base(bearer, frame, leaf ? 6 : 1, angle)
    end
    young = Float32(table[u+UNIT.young])
    effective = parent == 0 ? young : Scalars.young_effective(young, noise, draw)
    target = leaf ? 0f0 : Bending.bending(1f0/sqrt(effective), frame[1][3], Float32(n), 0f0)
    angle_end = Float32(table[final+UNIT.straightening])
    zone = Float32(table[final+UNIT.terminal_zone])
    inflexion = Float32(table[u+UNIT.inflexion])
    terminal = diameter = 0f0
    rank = 0
    for gu in 1:units
        age = axis.age + gu - 1
        g = unit(table, age)
        size = Int(table[g+UNIT.count])
        for i in 1:size
            frame = Geo.normalized(frame)
            z = clamp(frame[1][3], -1f0, 1f0)
            distance = n-rank-1
            if rank == 0
                denominator = min(Float32(distance), zone)
                terminal = Bending.terminal_increment(z, angle_end, iszero(denominator) ? 1f0 : denominator)
            else
                increment = Bending.flexion_increment(young, 0f0, rank, z, target, size)
                rank >= trunc(Int, abs(inflexion)*n) && (increment = -increment)
                if zone > 0 && distance <= zone
                    if distance == zone
                        terminal = Bending.terminal_increment(z, angle_end, zone)
                    else
                        increment = terminal
                    end
                end
                frame = Geo.bend(frame, -increment)
            end
            length_cm = Float32(table[u+UNIT.length] * table[site(g,i)+SITE.ratio])
            bottom = diameter
            factor = A._maturation_factor(distance, 0., table[u+UNIT.thickening_zone],
                                          table[u+UNIT.thickening])
            diameter = Float32(table[u+UNIT.diameter] * factor)
            tip = Geo.add(base, Geo.scale(frame[1], length_cm))
            rank += 1
            row!(out, offset, axis, parent, rank, age, gu, base, tip,
                rank == 1 ? diameter : bottom, diameter, frame, length_cm)
            base = tip
            offset += STRIDE
        end
    end
    return
end

function grow(table::Vector{Float64}, stage::Int32, seed::Int32)
    1 <= stage <= MAX_STAGE && 1 <= seed <= MAX_SEED || return Float64[]
    axes = Vector{Axis}(undef, MAX_AXES)
    total, draws = develop!(axes, table, Int(stage), Int(seed))
    total == 0 && return Float64[]
    start = Vector{Int}(undef, total+1)
    rows = segments = 0
    for k in 1:total
        a = axes[k]
        start[k] = META + rows*STRIDE
        n = 0
        for year in a.year:Int(stage)
            n += count_at(table, a.age+year-a.year)
        end
        rows += max(1,n)
        segments += n
    end
    start[total+1] = META + rows*STRIDE
    out = Vector{Float64}(undef, start[total+1])
    out[1] = rows
    out[2] = total
    out[3] = segments
    out[4] = draws
    for k in 1:total
        geometry!(out, start, table, axes, k, Int(stage), Int(seed))
    end
    return out
end

allocate(n::Int32) = Vector{Float64}(undef, Int(n))
function set_value(data::Vector{Float64}, index::Int32, value::Float64)
    data[Int(index)+1] = value
    return nothing
end
read_value(data::Vector{Float64}, index::Int32) = data[Int(index)+1]
end
