using AMAPSim
using TestItemRunner

# Development evidence contains archived test sources; execute the maintained suite only.
@run_package_tests verbose=true filter=ti ->
    first(splitpath(relpath(ti.filename, @__DIR__))) != ".."
