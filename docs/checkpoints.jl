# The teaching models grow in the x–z plane. Keep a single projection and
# scale for all four so the effect of shifting a bud break is measurable.
function checkpoint_views(cases)
    io = IOBuffer()
    println(io, "<div style='display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px'>")
    for (name, label) in cases
        path = joinpath(@__DIR__, "src", "assets", "tree-$name.fpa")
        tree = generate_plant(path; stage=3, seed=1, outputs=:none)
        build_geometry!(tree)
        axes = filter(r -> r.symbol == :Axis, snapshot_table(tree; attributes=(:Order,)))
        orders = Dict(r.node_id => r.attr_Order for r in axes)
        segments = geometry_table(tree)
        println(io, "<div style='background:#f3f6ed;color:#153f33;border-radius:12px;padding:10px'>",
            "<strong>$label</strong><svg viewBox='0 0 170 150' role='img' aria-label='$label at stage three'>",
            "<path d='M8 135H162' stroke='#ccd6c4'/>")
        for r in segments
            order = orders[r.axis_id]
            ink = ("#834d2d", "#12654a", "#b4500d")[order + 1]
            x1, x2 = round.((97 + 33r.base_x, 97 + 33r.tip_x); digits=2)
            y1, y2 = round.((135 - 33r.base_z, 135 - 33r.tip_z); digits=2)
            println(io, "<line x1='$x1' y1='$y1' x2='$x2' y2='$y2' stroke='$ink' stroke-width='4'/>",
                "<circle cx='$x2' cy='$y2' r='4' fill='$ink' stroke='white'/>")
        end
        println(io, "</svg>$(length(segments)) segments</div>")
    end
    println(io, "</div>")
    return Base.HTML(String(take!(io)))
end
