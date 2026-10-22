const started=time_ns()
using PlantGeom
@assert realpath(pkgdir(PlantGeom))==realpath("/private/tmp/perf3-plantgeom-upstream")
const makefile=joinpath(pkgdir(PlantGeom),"docs/make.jl")
const source=read(makefile,String)
const boundary=findfirst("\nDocumenterVitepress.deploydocs(",source)
@assert boundary!==nothing
const build_source=source[firstindex(source):prevind(source,first(boundary))]
cd(dirname(makefile))
include_string(Main,build_source,makefile)
println("PG_DOCS_COMPLETE seconds=",(time_ns()-started)/1e9," deployment_omitted=true")
