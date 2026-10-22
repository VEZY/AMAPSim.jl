# Bounded HTML build of exactly the new migration section; not the full docs site.
const started = time_ns()
using PlantGeom, Documenter, SHA
const source_path = joinpath(pkgdir(PlantGeom), "docs", "src", "build_and_simulate_3d_plants", "reconstruct_from_mtg", "amap_conventions_reference.md")
const source_bytes = read(source_path)
const source_text = String(copy(source_bytes))
const start = findfirst("For **numeric measurements**", source_text)
const stop = findfirst("\n### 3.1 Geometry Convention", source_text)
@assert start !== nothing && stop !== nothing
const excerpt = "# Numeric alias migration\n\n" * source_text[first(start):prevind(source_text,first(stop))]
const out = ENV["AMAPSIM_UPSTREAM_OUTPUT_DIR"]
mkpath(joinpath(out,"docs","src"))
write(joinpath(out,"docs","src","index.md"), excerpt)
makedocs(; root=joinpath(out,"docs"), modules=Module[], authors="PlantGeom contributors",
    sitename="PlantGeom numeric aliases", pages=["Migration" => "index.md"],
    format=Documenter.HTML(prettyurls=false), remotes=nothing)
@assert read(source_path) == source_bytes
println("PG_DOCS_MIGRATION_COMPLETE seconds=", (time_ns()-started)/1e9,
    " source_sha256=",bytes2hex(sha256(source_bytes))," full_site=false deployment=false")
