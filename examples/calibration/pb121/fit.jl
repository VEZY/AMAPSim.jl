module PB121
using AMAPSim, Statistics
using LinearAlgebra: cross, norm
import AMAPSim: PlantGeom as PG, MultiScaleTreeGraph as MTG

function traits(dir)
    lines = readlines(joinpath(dir, "data", "traits.csv"))
    cols = Symbol.(split(first(lines), ','))
    data = map(lines[2:end]) do line
        x = split(line, ',')
        NamedTuple{Tuple(cols)}((String(x[1]), parse.(Float64, x[2:end])...))
    end
    allunique(r.treatment for r in data) || error("Duplicate treatment")
    return data
end

function areas(p, exponent; segments=7)
    v = with_parameter(p, "organs.Leaf.shape.leaflet_exponent", exponent)
    tree = profile_geometry(v; leaflet_segments=segments)
    nodes = filter(n -> MTG.symbol(n) === :Leaflets, collect(MTG.traverse(tree,identity)))
    selected = filter(n -> 10 <= MTG.parent(n)[:Rank] <= 17, nodes)
    @assert sort([MTG.parent(n)[:Rank] for n in selected]) == collect(10:17)
    GB = PG.GeometryBasics
    map(selected) do n
        m = PG.refmesh_to_mesh(n)
        points = GB.coordinates(m)
        # One triangulated surface per leaflet, four triangles per segment.
        @assert length(GB.faces(m)) == 8segments * MTG.parent(n)[:LeafletPairs]
        parts = map(Iterators.partition(GB.faces(m), 4segments)) do group
            sum(group) do f
                a,b,c = points[f[1]],points[f[2]],points[f[3]]
                norm(cross(b-a,c-a))/2
            end
        end
        (rank=MTG.parent(n)[:Rank], area=sum(parts), largest=maximum(parts))
    end
end

function fit(dir)
    data = traits(dir)
    ref = only(r for r in data if r.treatment == "K2Cl2")
    path = joinpath(dir, "pb121.toml")
    profile = read_profile(path)
    s = profile.models.shape
    for (key,col) in ((:petiole_length_m,:petiole_m), (:rachis_length_m,:rachis_m),
            (:stem_height_m,:stem_height_m), (:stem_diameter_m,:diameter_1m_m),
            (:leaflet_width_m,:largest_width_m), (:leaflet_length_m,:largest_length_m))
        getproperty(s,key) == getproperty(ref,col) || error("Review $key against $col")
    end
    @assert round(Int,ref.green_1995) == s.crown_size
    @assert ref.leaflets_per_frond == 2s.leaflets_per_side
    p = generate_plant(profile; stage=10, seed=2026)
    events = deepcopy(event_table(p))
    target = ref.frond_area_m2
    trace = NamedTuple[]
    function error_at(x)
        est = mean(t -> t.area, areas(p,x))
        push!(trace, (exponent=x, mean_m2=est, error_m2=est-target))
        est-target
    end
    a,b = 1.,3.
    error_at(a) < 0 < error_at(b) || error("Target outside the bracket")
    for _ in 1:24
        x = (a+b)/2
        if error_at(x) < 0
            a = x
        else
            b = x
        end
    end
    x = (a+b)/2
    fitted = areas(p,x)
    refined = areas(p,x;segments=14)
    base = areas(p,s.leaflet_exponent)
    @assert isequal(events,event_table(p))
    @assert abs(mean(t -> t.area, fitted)-target) < 1e-5
    # Conditional check of a distinct, aggregate area rule on the other treatments.
    ratio = target/(ref.leaflets_per_frond*ref.largest_area_m2)
    controls = map(filter(t->t.treatment!="K2Cl2", data)) do r
        predicted = ratio*r.leaflets_per_frond*r.largest_area_m2
        (treatment=r.treatment, observed=r.frond_area_m2, predicted,
            relative_percent=100*(predicted/r.frond_area_m2-1))
    end
    println("Parameter = ",x,". Area at 7 / 14 segments = ",
        (mean(t->t.area,fitted),mean(t->t.area,refined)),". Previous area = ",mean(t->t.area,base))
    (;profile,x,ref,trace,fitted,base,refined,controls)
end
end
