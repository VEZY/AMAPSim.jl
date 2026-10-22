const started=time_ns()
using Pkg
Pkg.resolve()
Pkg.instantiate(;allow_autoprecomp=false)
println("SETUP_COMPLETE project=",Base.active_project()," seconds=",(time_ns()-started)/1e9)
