# SPDX-License-Identifier: GPL-3.0-or-later
# The LP64 stream uses the routines and constants of dev/native/random.jl,
# derived from A. Fog's AMAPsim mersenne.cpp (2001–2004, GNU GPL).
# Growth and geometry follow AMAPsim by Jean-François Barczi and contributors
# (LGPL-3.0-or-later). See dev/native and the build instructions in README.md.
module Historical
import AMAPSim as A
import ..NativeAMAP as Native
const RNG = Native.NativeAMAPLegacyRNG
const Geo = Native.NativeAMAPPlantGeometry
const Bending = Native.NativeAMAPGeometryBending
const Scalars = Native.NativeAMAPGeometryScalars
const MAX_AXES = 24576
const MAX_SEED = 100
# A profile starts with this header, then offsets indexed by reference age.
# The same module accepts both reviewed files. No simulated axes are stored.
const PROFILE = (stages=1, max_order=2, interval=3, leaf_age=4)
const UNIT = (count=1, occurrence=2, length=3, diameter=4, thickening=5,
              thickening_zone=6, angle=7, angle_ratio=8, angle_zone=9, young=10,
              noise=11, straightening=12, terminal_zone=13, inflexion=14,
              divergence=15, phase=16, bend=17, lifetime=18, lag=19, elongation=20,
              secondary=21)
const SITE = (leaf=1, ratio=2)
const SCAN = (initial=1, stay0=2, stay1=3, child=4)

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

unit(table, age) = Int(table[length(PROFILE)+age+1])
site(offset, i) = offset + length(UNIT) + (length(SITE)+2*length(SCAN)) * (i-1)
count_at(table, age) = Int(table[unit(table, age)+UNIT.count])
# The native planner fixes both limits when an axis is born. Looking up
# the current age instead would extend the life of short cherry shoots.
ended(table, axis, units) = units >= table[unit(table, axis.age)+UNIT.lifetime]

# Both profiles use one unit per season on a common clock. Equal-time
# dispatch visits deeper axes, then later births first. A leaf has a faster
# first dispatch and finishes before the next woody event.
function develop!(axes, ranks, units, table, stage, seed)
    words = stream(seed)
    draws = skip(words, 0, 2)
    axes[1] = Axis(1, 0, 0, 0, 0, 1, 0.)
    id = total = 1
    interval = table[PROFILE.interval]
    leaf_age = Int(table[PROFILE.leaf_age])
    for year in 1:stage
        cohort = total
        longest = deepest = 0
        for k in 1:cohort
            a = axes[k]
            if ended(table, a, units[k])
                continue
            end
            longest = max(longest, count_at(table, a.age+year-a.year))
            deepest = max(deepest, a.order)
        end
        time = Float64(year-1)
        for i in 1:longest
            time += interval
            for order in deepest:-1:0, k in cohort:-1:1
                a = axes[k]
                a.order == order || continue
                year > a.year && ended(table, a, units[k]) && continue
                age = a.age + year - a.year
                u = unit(table, age)
                n = Int(table[u+UNIT.count])
                i <= n || continue
                # A one-test production can complete its unit without
                # elongating. Keep the axis and its draw even if it fails.
                probability = Float32(table[u+UNIT.elongation])
                if probability < 1
                    draws += 1
                    if uniform(words,draws) >= probability
                        draws = skip(words,draws,1)
                        units[k] += 1
                        continue
                    end
                end
                ranks[k] += 1
                if i == n
                    units[k] += 1
                    draws = skip(words, draws, 1)
                    # Ordered delayed productions, tip first then base first.
                    # A zero occurrence disables a scan without using a draw.
                    for lane in 1:2
                        occurrence = Float32(table[u+(lane == 1 ? UNIT.occurrence : UNIT.secondary)])
                        occurrence > 0 && order < table[PROFILE.max_order] || continue
                        branched = false
                        prior = -1.0
                        for step in 1:n
                            j = lane == 1 ? n-step+1 : step
                            s = site(u, j) + length(SITE) + (lane-1)*length(SCAN)
                            initial = table[s+SCAN.initial]
                            reset = initial != prior
                            threshold = Float32(reset ? initial : table[s+(branched ? SCAN.stay1 : SCAN.stay0)])
                            stay = threshold >= 1
                            if 0 < threshold < 1
                                draws += 1
                                stay = uniform(words, draws) < threshold
                            end
                            branched = (reset || !branched) ? !stay : stay
                            prior = initial
                            branched || continue
                            if occurrence < 1
                                draws += 1
                                uniform(words, draws) < occurrence || continue
                            end
                            draws = skip(words, draws, 2)
                            id += 1
                            total += 1
                            total <= length(axes) || return (0, 0)
                            axes[total] = Axis(id, k, ranks[k]-n+j, order+1,
                                Int(table[s+SCAN.child]), year+1, Float64(year))
                        end
                    end
                end
                if table[site(u,i)+SITE.leaf] == 1
                    # Pruned leaves still consumed three draws and an ID.
                    draws = skip(words, draws, 3)
                    id += 1
                    if year == stage
                        total += 1
                        total <= length(axes) || return (0, 0)
                        axes[total] = Axis(id, k, ranks[k], order, leaf_age, year, time-interval)
                        ranks[total] = units[total] = 1
                    end
                end
            end
        end
    end
    return total, draws
end

# Rows are grouped by axis. Zero rank means the axis has not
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

function geometry!(out, start, table, axes, k, units, n, stage, seed)
    axis = axes[k]
    leaf = axis.age == table[PROFILE.leaf_age]
    parent = axis.parent == 0 ? 0 : axes[axis.parent].id
    offset = start[k]
    if n == 0
        row!(out, offset, axis, parent, 0, axis.age, units, Geo.Core.ZERO3, Geo.Core.ZERO3,
            0f0, 0f0, Geo.Core.INITIAL_FRAME, 0f0)
        return
    end
    # For a retained terminal organ, project maturation to the current stage.
    projected = n + stage - axis.year + 1 - units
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
        z = frame[1][3]
        bend = Float32(table[u+UNIT.bend])
        frame = Geo.bend(frame, bend < 0 ? bend*(z-1f0) : -bend*(z+1f0))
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
            factor = A._maturation_factor(projected-rank-1, 0., table[u+UNIT.thickening_zone],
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
    1 <= stage <= table[PROFILE.stages] && 1 <= seed <= MAX_SEED || return Float64[]
    # Keep the small arena for early stages. Older Rauh trees
    # also need slots for terminal axes until the pruning pass.
    capacity = stage <= 4 ? 4096 : MAX_AXES
    axes = Vector{Axis}(undef, capacity)
    ranks = zeros(Int, capacity)
    units = zeros(Int, capacity)
    total, draws = develop!(axes, ranks, units, table, Int(stage), Int(seed))
    total == 0 && return Float64[]
    start = zeros(Int, total)
    rows = segments = active = 0
    for k in 1:total
        a = axes[k]
        # Parents precede children. A pruned axis removes its subtree.
        a.parent > 0 && start[a.parent] == 0 && continue
        if units[k] > 0 && ended(table, a, units[k]) &&
                stage >= a.year+units[k]-1+table[unit(table,a.age)+UNIT.lag]
            continue
        end
        active += 1
        start[k] = META + rows*STRIDE
        rows += max(1,ranks[k])
        segments += ranks[k]
    end
    out = Vector{Float64}(undef, META+rows*STRIDE)
    out[1] = rows
    out[2] = active
    out[3] = segments
    out[4] = draws
    for k in 1:total
        start[k] == 0 && continue
        geometry!(out, start, table, axes, k, units[k], ranks[k], Int(stage), Int(seed))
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
