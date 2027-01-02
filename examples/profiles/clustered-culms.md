# Ranked blades on tillering grasses

Use `AMAPSim.ClusteredCulm@1` for several culms sharing one sequence of
dimensions. Use `AMAPSim.TilleringCulm@1` or its variants for a cereal with
independently measured sheath dimensions and thermal dates on each axis.
The demonstration below reuses the supplied maize architecture to check the
grain and leaf controls on a single stem. Its values are illustrative.

```julia
using AMAPSim, TOML
file = joinpath(pkgdir(AMAPSim), "examples", "profiles", "maize.toml")
doc = TOML.parsefile(file)
t = only(doc["templates"])
delete!(t, "provenance") # The experimental values need their own evidence.
delete!(t["organs"], "Ear")
merge!(t["organs"]["Internode"]["culm"], Dict(
    "model"=>"AMAPSim.ClusteredCulm@1", "tiller_lean_deg"=>15.,
    "tiller_spread_deg"=>135., "tiller_scale"=>0.9, "retained_blades"=>6))
merge!(t["organs"]["Panicle"]["panicle"], Dict(
    "model"=>"AMAPSim.GrainPanicle@1", "panicle_onset"=>0.,
    "panicle_duration"=>0.08, "grain_fill_duration"=>0.11,
    "panicle_bend_deg"=>110., "branch_spread_deg"=>26.,
    "grain_length_m"=>0.009, "grain_width_m"=>0.003))
profile = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
plant = generate_plant(profile; stage=10, seed=2026)
scene = profile_geometry(plant)
parts = profile_parts(plant; scene)
@assert count(x -> x.part == :Leaf, parts) == 6
@assert count(x -> x.part == :Grain, parts) == 1
```

## What goes in the FPA?

The FPA emits axes, internodes and leaf sites. Schedule a finite number of
internodes on each axis when using a terminal grain head. The culm model
indexes the three length and width tables from the plant base, through the
actual bearing internode. For instance, a tiller on main-stem rank 2 starts
at table row 3. With 17 rows, it reaches the terminal row after 15 local
ranks. A shorter tiller stays vegetative. A longer one exceeds the table
and raises an error. See the [two-culm test](../../test/test-profile-grass.jl).
This convention suits synchronous cohorts and assumes one leaf per rank.

## What goes in the TOML?

Keep the `RankedBlade` and `RankedCulm` parameters. The clustered culm
adds four controls. `tiller_scale` multiplies lateral internode lengths
and both blade dimensions. `tiller_lean_deg` gives the initial outward
inclination, which decreases towards the top. `tiller_spread_deg` is the
azimuth increment per bearing rank. One lateral per bearing rank avoids
superposition. `retained_blades` limits the visible window per axis, counting
from the newest leaf site. It includes dry blades. Drying remains controlled
by `dry_ranks` and `dry_age`. Lost blades disappear from the detailed scene.
The simulation event history keeps their emission.

For a grain head, keep the `TerminalPanicle` fields and supply the five
additional `GrainPanicle` fields above. The main rachis first expands on
the terminal internode, then bends while grains fill. `panicle_length_m`
measures its arc, excluding branches. The terminal raceme extends beyond
the rachis. The scene exposes `:GrainFill` on both `:Panicle` and `:Grain`.
Each grain mesh represents `:Instances` hulls including the terminal raceme.
These are stylized groups. No fertility, biomass or yield model is implied.
Omit the Panicle section for a vegetative crop. Use `profile_geometry`
with its default detailed view for these controls. Native OPF exports
describe the underlying architecture with local-rank blade prototypes.
