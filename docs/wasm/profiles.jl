# Reviewed input, bounded horizon and symbol ages. The two profiles share
# one growth kernel. Adding a file requires qualifying its laws and timing.
const FIXTURES = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals")
const PROFILES = (
    (name="merisier", file="merisier.fpa", stages=6, leaf=600, flower=nothing,
     sha="052ed21866f4ee31e3126cf26c2db99d8d0d87fd75e9a190d14c9f05bf3591ce"),
    (name="rauh", file="mod_Rauh.fpa", stages=4, leaf=79, flower=77,
     sha="c372abd7775c0cf6471e4c83b4b3a174faee3d6ccd896d471109107f1c67f754"),
)
