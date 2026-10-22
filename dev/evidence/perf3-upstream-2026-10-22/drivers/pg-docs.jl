const started=time_ns()
using PlantGeom
@assert realpath(pkgdir(PlantGeom))==realpath("/private/tmp/perf3-plantgeom-upstream")
const makefile=joinpath(pkgdir(PlantGeom),"docs/make.jl")
const source=read(makefile,String)
const boundary=findfirst("\nDocumenterVitepress.deploydocs(",source)
@assert boundary!==nothing
const build_source=source[firstindex(source):prevind(source,first(boundary))]
cd(dirname(makefile))
revision = readchomp(`git -C /private/tmp/perf3-plantgeom-upstream rev-parse HEAD`)
configured = replace(build_source, "makedocs(;" => "makedocs(; root=" * repr(dirname(makefile)) * ",")
configured = replace(configured, "repo=Documenter.Remotes.GitHub(\"VEZY\", \"PlantGeom.jl\")," => "remotes=Dict(" * repr(pkgdir(PlantGeom)) * " => (Documenter.Remotes.GitHub(\"VEZY\", \"PlantGeom.jl\"), " * repr(revision) * ")),"; count=1)
include_string(Main,configured,makefile)
println("PG_DOCS_COMPLETE seconds=",(time_ns()-started)/1e9," deployment_omitted=true")
