# Experimental plant profiles

Keep each TOML file with the adjacent FPA. These FPA files are constructed
scenarios for demonstrating architecture and geometry together. The
provenance entries document individual leaf parameters. Neither example
validates a complete developmental trajectory.

| File | Reproduction | What is constrained |
| --- | --- | --- |
| `maize.toml` | Stage 10, seed 2026 | 17 main stem leaves. Length and maximum width by rank were computed from the generic maize coefficients of [Demarco et al., equations 2–4 and table 3](https://doi.org/10.1093/aob/mcaf328). Final leaf count and blade curvature are scenario choices. |
| `pb121.toml` | Stage 10, seed 2026 | 98 emitted leaves and 19 retained fronds. Dimensions and crown size use the K2Cl2 treatment from [Mialet-Serra and Bonneau (2004)](https://doi.org/10.37833/cord.v20i02.387). The leaflet profile targets 6.90 m² per frond. Opening, load and posture are illustrative. Elastic properties and taper are transferred from oil palm in [XPalm](https://github.com/PalmStudio/XPalm.jl/tree/101d03b2869d03cd205324eb4a09c800fdee0212). See LICENSE-XPalm. |

```julia
using AMAPSim
dir = joinpath(pkgdir(AMAPSim), "examples", "profiles")
plant = generate_plant(joinpath(dir, "pb121.toml"); stage=10, seed=2026)
scene = profile_geometry(plant; bending=:planar)
trial = with_parameter(plant, "organs.Leaf.shape.rachis_length_m", 3.2)
shorter = profile_geometry(trial; bending=:planar)
```

The supported bending choices are `:prescribed`, `:planar`, `:vpalm` and
`:balanced`. The latter two, including the default for PB121, require
[PlantGeom PR 193](https://github.com/VEZY/PlantGeom.jl/pull/193). In a
released environment without that method, specify `bending=:planar` as
above. Export the botanical plant as MTG. The pinnate visualization is
a detached assembly with coordinates in metres and no ground contact.
