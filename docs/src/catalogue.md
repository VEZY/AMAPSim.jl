# Search all FPA laws

Look for a botanical term such as *diameter*, a code such as *rtmaxbrazero*
or a combination such as *immediate probability*. Each row comes from
the version-2 parser schema. The left column contains the legacy index
or local offset. The smaller names are historical identifiers.

```@raw html
<div class="law-filter"><label for="law-search">Filter parameters</label><input id="law-search" type="search" placeholder="Search name, code, unit or domain"><output id="law-count" aria-live="polite"></output></div>
```

A **curve** uses physiological age. A **surface** adds position.
The workshop uses one-based ages and positions. Julia queries the normalized
laws from zero. The length tag means cm. The radian tag indicates conversion
from degrees by the factor shown. Unresolved units remain open.
See [units](43-parameter-units.md) and [sampling](45-stochastic-events.md)
before interpreting a bound.

For lateral production `p` starting at 1, set `base = 127 + 120*(p-1)`.
Add the global offset directly. For a zone, add 10 and the zone offset,
plus 55 for the second zone. Four additional switches select Markov (0)
or semi-Markov (1) models. They accompany each production outside the
numbered laws. See [branching mechanisms](48-branching-kernels.md).

```@example lawlist
using AMAPSim # hide
using AMAPSim.Modeling: legacy_parameter_schema # hide
schema = legacy_parameter_schema() # hide
@assert length(schema) == 178 # hide
include(joinpath(pkgdir(AMAPSim), "docs", "laws.jl")) # hide
law_table(schema) # hide
```

## Inspect one value

```@example catalogue
using AMAPSim
using AMAPSim.Modeling: parameter_by_legacy_index
p = read_parameters(joinpath(pkgdir(AMAPSim), "docs", "src", "assets", "tree-delayed.fpa"))
law = parameter_by_legacy_index(p, 115)
(; source=law.source_values, normalized=law.values, at_age_one=law(0))
```

Next, compare the [measurement workflow](42-parameterization-workflow.md)
and [geometry equations](49-geometry-kernels.md).
