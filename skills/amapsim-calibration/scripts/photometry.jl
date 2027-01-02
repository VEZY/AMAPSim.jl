module Photometry

using CairoMakie, SHA, TOML

require(ok, msg) = ok || throw(ArgumentError(msg))
positive(v) = v isa Real && !(v isa Bool) && isfinite(v) && v > 0
distance(a, b) = hypot(a[1] - b[1], a[2] - b[2])
bounds(v, e) = [v, max(0.0, v - e), v + e]
ratio(a, b) = [a[1] / b[1], a[2] / b[3], a[3] / b[2]]

function point(p, w, h)
    require(p isa Vector && length(p) == 2 && all(positive, p) &&
            1 <= p[1] <= w && 1 <= p[2] <= h, "Expected [column, row] inside image")
    return (Float64(p[1]), Float64(p[2]))
end

"""Measure projected traces. Triples store estimate, lower and upper pointing bounds."""
function measure(doc, w, h)
    require(doc["kind"] in ("photo", "simulation"), "Specify photo or simulation")
    for k in ("image", "plant", "stage", "source")
        require(doc[k] isa AbstractString && !isempty(strip(doc[k])), "Missing $k")
    end
    r = doc["radius_px"]
    require(positive(r), "radius_px must be a positive pointing tolerance")
    coord(p) = point(p, w, h)
    cm_per_px = if haskey(doc, "scale")
        scale = doc["scale"]
        require(scale["coplanar"] === true && positive(scale["length_cm"]),
                "Physical units require a known, coplanar reference")
        L = distance(coord(scale["a"]), coord(scale["b"]))
        require(L > 2r, "Scale too short for the pointing tolerance")
        scale["length_cm"] ./ [L, L + 2r, L - 2r]
    end
    require(!isempty(doc["trace"]), "Need at least one trace")
    out = Dict{String,Any}[]
    for t in doc["trace"]
        id = t["id"]
        require(id isa AbstractString && !isempty(strip(id)) && all(m -> m["id"] != id, out),
                "Provide a unique organ id within the image")
        p = coord.(t["path"])
        require(length(p) >= 2, "Trace needs an insertion point and a tangent point")
        lengths = [distance(p[i], p[i+1]) for i in 1:(length(p)-1)]
        tip = coord(t["axis_tip"])
        axis = distance(tip, p[1])
        require(min(axis, minimum(lengths)) > 2r, "Increase landmark spacing relative to radius_px")
        u, v = tip .- p[1], p[2] .- p[1]
        angle = atand(abs(u[1]*v[2] - u[2]*v[1]), u[1]*v[1] + u[2]*v[2])
        err = asind(2r / axis) + asind(2r / lengths[1])
        px = bounds(sum(lengths), 2r * length(lengths))
        row = Dict{String,Any}(
            "id" => id,
            "insertion_deg" => min.(180.0, bounds(angle, err)),
            "path_px" => px,
            "path_over_axis" => ratio(px, bounds(axis, 2r)),
        )
        isnothing(cm_per_px) || (row["path_cm"] = px .* cm_per_px)
        push!(out, row)
    end
    return out
end

const organ = "#ae4323"
const bearer = "#12547d"
const ink = "#163d33"

function mark!(ax, points, color)
    xy = Point2f.(points)
    lines!(ax, xy; color=:white, linewidth=4)
    lines!(ax, xy; color, linewidth=2)
    scatter!(ax, xy; color, markersize=6, strokecolor=:white, strokewidth=1)
end

function overlay(img, doc, rows)
    h, w = size(img)
    f = Figure(size=(1080, max(690, 235 + 90 * length(rows))), backgroundcolor="#fbfaf5",
               fontsize=16, textcolor=ink, figure_padding=24)
    kind = doc["kind"] == "simulation" ? "SIMULATION   /   For illustration only" : "PHOTO   /   2D projections"
    Label(f[1, 1:2], kind; color=organ, font=:bold, halign=:left)
    Label(f[2, 1:2], join([doc["plant"], doc["stage"]], "   •   ");
          fontsize=24, font=:bold, halign=:left)
    ax = Axis(f[3, 1]; aspect=DataAspect())
    hidedecorations!(ax)
    hidespines!(ax)
    image!(ax, 0.5..(w+0.5), 0.5..(h+0.5), permutedims(img); interpolate=false)
    # Row one is at the top. limits! controls yreversed as well.
    limits!(ax, 0.5, w+0.5, h+0.5, 0.5)
    panel = f[3, 2] = GridLayout(valign=:top, tellheight=false)
    label(i, s, color=ink; font=:regular) = Label(panel[i, 1], s; color, font, halign=:left)
    label(1, "Bearer towards its tip", bearer; font=:bold)
    label(2, "Organ path from insertion", organ; font=:bold)
    if haskey(doc, "scale")
        scale = doc["scale"]
        mark!(ax, [scale["a"], scale["b"]], ink)
        label(3, "Scale   $(scale["length_cm"]) cm")
    else
        label(3, "No physical scale")
    end
    interval(a, unit) = let (m, lo, hi) = round.(a; digits=1)
        "$m $unit    [$lo, $hi]"
    end
    for (i, (t, row)) in enumerate(zip(doc["trace"], rows))
        path = t["path"]
        mark!(ax, [path[1], t["axis_tip"]], bearer)
        mark!(ax, path, organ)
        xy = Point2f(last(path))
        scatter!(ax, [xy]; markersize=24, color=organ)
        text!(ax, xy; text=string(i), align=(:center,:center), fontsize=14, font=:bold, color=:white)
        label(3i+1, "$i    $(row["id"])", ink; font=:bold)
        label(3i+2, "Insertion    " * interval(row["insertion_deg"], "°"))
        len = haskey(row, "path_cm") ? interval(row["path_cm"], "cm") : interval(row["path_px"], "px")
        label(3i+3, "Path           " * len)
    end
    rowgap!(panel, 5)
    for i in eachindex(rows)
        rowgap!(panel, 3i, 18)
    end
    Label(f[4, 1:2], "Brackets bound pointing error only ($(doc["radius_px"]) px radius). Projection can alter both angle and length.";
          fontsize=15, halign=:left)
    return f
end

function runfile(file)
    doc = TOML.parsefile(file)
    source = joinpath(dirname(file), doc["image"])
    prefix = splitext(file)[1]
    figure, table = prefix * "-overlay.png", prefix * "-measures.toml"
    require(abspath(source) != abspath(figure), "Overlay would overwrite the source image")
    sha = bytes2hex(open(sha256, source))
    require(get(doc, "image_sha256", sha) == sha, "Image differs from the annotated version")
    img = CairoMakie.load(source)
    rows = measure(doc, size(img, 2), size(img, 1))
    save(figure, overlay(img, doc, rows); px_per_unit=1.5)
    output = Dict{String,Any}(k => doc[k] for k in ("kind","plant","stage","source","image","radius_px"))
    merge!(output, Dict("image_sha256" => sha, "annotation_sha256" => bytes2hex(open(sha256, file)),
                        "order" => ["estimate", "pointing_lower", "pointing_upper"],
                        "projection" => "2D", "trace" => rows))
    open(table, "w") do io
        TOML.print(io, output; sorted=true)
    end
    return (; figure, table, rows)
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    isempty(ARGS) && error("Pass one or more annotation TOML paths")
    for file in ARGS
        result = Photometry.runfile(file)
        println(result.figure, "\n", result.table)
    end
end
