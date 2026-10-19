# BASE-1 / PAR-1 — 19 October 2026

This record separates local environment validation from historical-input
readability. It does not claim simulation or C++ parity for the corpus.

## Integrated baseline

Local merge `415922a` combines the cleanup/roadmap commit `ba7e3b4` with the
complete registered-dependency migration ending at `c4de32d`. The cleanup,
roadmap, architectural source and immutable fixtures were preserved. No remote
merge, push or publication is part of this work.

Fresh resolution under **Julia 1.13.1, macOS arm64** loads registered
PlantSimEngine **0.15.1**, PlantGeom **0.20.0**, MultiScaleTreeGraph **0.16.0**
and PlantMeteo **0.9.1**. No sibling dependency is path-tracked; AMAPSim itself
is the only local source. These patch versions describe the newly resolved core/docs/benchmark
environments, rather than the older migration CI environment. Standalone
ecosystem demo environments were not separately resolved or run here.

Validation uses the installed Kaimon 2.9.0 MCP controller and its managed test
processes. Core/docs manifests, environment reports and raw logs are retained
outside the package in `archive/validation/base1-par1-2026-10-19/` under the
parent workspace. Previous sibling-path manifests were backed up externally
before fresh resolution. CLI and extension checks used Kaimon temporary
environments; their final result receipts are retained, but not their manifests.
[validation.json](validation.json) records the exact versions, artifact hashes
and gate results.

| Local gate | Result |
| --- | --- |
| Registered sources and loaded package paths | Passed |
| Full package suite | 7,313/7,313 passed, zero failures/errors; 2,159.7 seconds |
| Focused audit regression tests | 55/55 passed across two test items |
| CLI | 42/42 passed |
| Makie and Bonito extensions | 40/40 passed |
| Offline Python reference tools | 79/79 passed |
| Deterministic benchmark smoke and schema validation | Six cases passed; no timing threshold or speedup claim |
| Documentation/doctests/static export | Passed: 42 HTML pages, 44 Bonito state files and 30 governed assets; deployment disabled |
| Corpus replay in a fresh Kaimon session | Passed; retained report exactly equal |
| Fixture integrity and source input hashes | Passed after the suite: 12 fixtures / 38 hashed files, 734 audit inputs and 1,022 independent inventory paths unchanged |

The package total above is Kaimon's final top-level aggregate; interim nested
testset counters must not be summed. Kaimon/Pkg normalized the test environment's
local AMAPSim source path during setup. The tracked `test/Project.toml` was
restored byte-for-byte after the run, and final loaded-source/dependency and
fixture checks passed on that restored checkout.

## Historical corpus results

[corpus-audit.toml](corpus-audit.toml) is the reusable Julia tool's detailed
parse report. [corpus-inventory.json](corpus-inventory.json) is a separate
read-only inventory of the historical cases, companions, output references and
legacy resource declarations. Both contain hashes and relative paths, without
copying the external input files into the package.

| Observation | Result |
| --- | ---: |
| FPA files discovered / successfully parsed | 298 / 298 |
| Distinct cases in `ParamFilesList` / using parsed inputs | 303 / 303 |
| Families | 13 |
| Missing listed FPA / unlisted FPA / malformed case lines | 0 / 0 / 0 |
| Duplicate exact cases | 0 |
| CFG companions / archived OPF references | 298 / 303 |
| Non-UTF-8 FPA handled by the existing byte fallback | 5 |
| Companion resources hashed by the Julia audit | 435 |

The five extra cases are intentional: `SPG_0120`, `SPG_0130`, `SPG_0140`,
`SPG_0240` and `SPG_0340` are each listed at developmental horizons 3 and 4.
Their seed is 0 in both declarations. No parameter file is missing.

Five SPG plant-name records contain Latin-1-compatible bytes rather than valid
UTF-8. The existing parser's byte-to-codepoint fallback reads them correctly
without modifying or transcoding source files. No parser correction was needed.

The independent inventory covers 303 archived OPF files and 307 BMP images;
the four extra images belong to MTP. These are inventoried historical outputs,
not newly accepted geometry or simulation fixtures.

## Resource warnings and scientific boundary

- `MTP/amapsim.dta:2` refers to `entn105.smb`, which is absent locally.
  `MTP/MTP.dta` instead uses the present `nentn105.smb`. This is an ancillary
  legacy lookup warning, not an FPA parse failure; no resource was renamed or
  substituted. Historical FCA/PRG files also retain Windows paths.
- Hidden `DTP/.dta` and `DTP/.fca` are real corpus companions and were retained
  in the inventory. They are not operating-system junk.
- The Julia audit hashes resource files but does not interpret CFG, DTA, FCA,
  SMB or header-OPF content. The separate inventory's resource observations are
  static inspection, not runtime resource-resolution validation.
- Parameter envelopes and branching flags describe configured inputs, not
  mechanisms exercised by simulations. Successful parsing establishes neither
  stochastic equivalence, botanical calibration nor whole-plant geometry parity.

The next parity milestone is **PAR-2**: use independent historical captures to
compare small mechanism-specific cases, with Rauh/Merisier topology and
geometry acceptance remaining separate **PAR-3/PAR-4** work.

## Reproduction

Start a Kaimon session for the AMAPSim package, verify the loaded package path
and registered dependency graph, then use:

```julia
using AMAPSim
include(joinpath(pkgdir(AMAPSim), "dev", "audit_legacy_fpa.jl"))
report = AMAPSimLegacyCorpusAudit.main([
    "/path/to/AmapSimTestFiles",
    "--output", "/path/outside/the/corpus/corpus-audit.toml",
])
report["summary"]
```

The report is deterministic for the same bytes, parser/audit sources and Julia
version. Reusing a file at another horizon/seed is legitimate. Output replacement
requires `--force`; output paths aliasing the source corpus and symlinked case
lists are rejected.
Tests cover these boundaries using a small synthetic corpus, so normal package
tests do not depend on the external historical checkout.
