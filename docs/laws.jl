# Render the parser's own closed list of Symbol and numeric constants.
function law_table(schema)
    io = IOBuffer()
    println(io, "<div class='law-list'>")
    for (scope, title) in (
        :initialization => "Founding plant",
        :axis => "Axis",
        :lateral_global => "Whole lateral production",
        :lateral_zone => "Each production zone",
    )
        fields = sort(filter(row -> row.scope == scope, schema); by=row -> row.index)
        println(io, "<section><h3>$title · $(length(fields))</h3><table>",
            "<thead><tr><th>#</th><th>Parameter</th><th>Form</th><th>Unit and domain</th></tr></thead><tbody>")
        for r in fields
            factor = r.conversion == 1 ? "" : " × $(r.conversion)"
            println(io, "<tr><td>$(r.index)</td><td>$(r.name)<small>$(r.legacy_name)</small></td>",
                "<td>$(r.kind)<small>$(r.group)</small></td>",
                "<td>$(r.unit)$factor<small>$(r.domain)</small></td></tr>")
        end
        println(io, "</tbody></table></section>")
    end
    println(io, "</div>")
    return Base.HTML(String(take!(io)))
end
