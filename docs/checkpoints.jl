# The teaching models grow in the x–z plane. Keep a single projection and
# scale for all four so the effect of shifting a bud break is measurable.
function checkpoint_views(cases)
    io = IOBuffer()
    x(v) = round(97 + 33v; digits=2)
    y(v) = round(135 - 33v; digits=2)
    ink(order) = ("#834d2d", "#12654a", "#b4500d")[order + 1]
    println(io, "<div style='display:grid;grid-template-columns:repeat(auto-fit,minmax(145px,1fr));gap:10px'>")
    for (name, label) in cases
        path = joinpath(@__DIR__, "src", "assets", "tree-$name.fpa")
        tree = generate_plant(path; stage=3, seed=1, outputs=:none)
        build_geometry!(tree)
        nodes = snapshot_table(tree; attributes=(:Order, :BearerAxisID, :BearerAxisInternodeIndex))
        axes = filter(r -> r.symbol == :Axis, nodes)
        orders = Dict(r.node_id => r.attr_Order for r in axes)
        segments = geometry_table(tree)
        extended = Set(r.axis_id for r in segments)
        buds = filter(a -> a.node_id ∉ extended, axes)
        sites = Dict((r.axis_id, r.axis_internode_index) => r for r in segments)
        counts = "$(length(extended)) extended + $(length(buds)) " * (length(buds) == 1 ? "bud" : "buds")
        println(io, "<div style='background:#f3f6ed;color:#153f33;border-radius:12px;padding:10px'>",
            "<strong>$label</strong><svg viewBox='0 0 170 150' role='img' aria-label='$label at stage three'>",
            "<path d='M8 135H162' stroke='#ccd6c4'/>")
        for r in segments
            println(io, "<line x1='$(x(r.base_x))' y1='$(y(r.base_z))' x2='$(x(r.tip_x))' y2='$(y(r.tip_z))' ",
                "stroke='$(ink(orders[r.axis_id]))' stroke-width='4'/>")
        end
        for r in segments
            println(io, "<circle cx='$(x(r.tip_x))' cy='$(y(r.tip_z))' r='4' fill='$(ink(orders[r.axis_id]))' stroke='white'/>")
        end
        # A waiting axis has no geometry. Ring its actual insertion site
        # without covering the dot at the tip of the bearing internode.
        for bud in buds
            r = sites[(bud.attr_BearerAxisID, bud.attr_BearerAxisInternodeIndex)]
            println(io, "<circle cx='$(x(r.tip_x))' cy='$(y(r.tip_z))' r='7.5' fill='none' stroke='#254537' stroke-width='2.5'/>")
        end
        println(io, "</svg>$(length(segments)) segments<br><small>$counts</small></div>")
    end
    println(io, "</div>")
    return Base.HTML(String(take!(io)))
end
