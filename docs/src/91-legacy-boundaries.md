# [Legacy command-line and plugin boundaries](@id legacy-boundaries)

AMAPSim.jl preserves selected architectural rules and scientific extension
points from the historical simulator. It does not emulate the `gaspp`
command-line interface or load its compiled plugins. This page names those
boundaries explicitly so that a working Julia replacement is not mistaken for
binary, command-line, or file-format compatibility.

The status terms below are deliberate:

- **supported replacement** means the workflow is available through a
  documented Julia or application interface, but the syntax or serialized
  representation may differ;
- **composition point** means current Julia APIs provide a place to implement
  a model, without bundling or validating the historical plugin's science;
- **deferred** means a concrete workflow and validation target are required
  before implementation;
- **unsupported** means there is no public compatibility interface in the
  current package;
- **reference only** means the historical artifact may be inspected by the
  opt-in capture harness but is never loaded by AMAPSim.jl.

!!! warning "No binary plugin compatibility"
    A legacy `.so` or `.dll` exporting `StartPlugin` cannot be passed to
    AMAPSim.jl. The old observer ABI, C++ object layout, callback messages, and
    custom-output loader are not reproduced. A plugin must be redesigned as a
    Julia model or ordinary output function and validated independently.

## Historical `gaspp` options

The archived source advertises the options below. The current application uses
`amapsim PARAMETER_FILE STAGE [options]`; it deliberately does not accept
legacy spellings as silent aliases.

| Historical input or option | Current status | Julia path or limitation |
| --- | --- | --- |
| plant name with implicit `.cfg` lookup | **Unsupported** | Pass an explicit version-2 `.fpa` path to [`read_parameters`](@ref) or the application. |
| `age` and optional positional seed | **Supported replacement** | Use `STAGE` and `--seed`; stage is the same numeric legacy developmental horizon, not physical or physiological time. |
| `-sGeomSimplification` | **Deferred** | There is no legacy geometry-simplification mode. OPF mesh controls such as `--internode-sides` change tessellation and are not compatibility aliases. |
| `-STopoSimplification` and `-deltaDelta` | **Deferred** | AMAPSim retains the explicit native hierarchy. No legacy topology classes or birth-date threshold are applied. |
| `-g[step]` LineTree output | **Reference only** | Raw `.lig`, `.dta`, and `.smb` captures may be hashed externally. AMAPSim neither writes nor promises to decode the binary triplet. |
| `-gl[step]` OPF output | **Supported replacement** | `--format opf` writes one final, standalone embedded OPF 2.0 through PlantGeom. It is not the linked legacy package and does not copy a `.headeropf` resource. |
| `-a[step]` MTG output | **Supported replacement** | `--format mtg` writes one final native `Scene/Plant/Axis/...` MTG. It is not the historical `P/B/U/Z/E` dialect. |
| `-n[step]` NatFX output | **Unsupported** | No NatFX writer is provided. |
| `-oOutputFileName` | **Supported replacement** | Use `--output PATH`; publication uses a same-directory temporary file and refuses replacement unless `--overwrite` is explicit. It does not coordinate concurrent writers. |
| `-cModule` and `-eModuleData` | **Unsupported** | Compiled external modules and their private configuration-file ABI are not loaded. Use typed PlantSimEngine composition where an equivalent process is scientifically defined. |
| `-foCustomOutputFormat` and `-fsstep` | **Unsupported** | There is no dynamic output-plugin loader. Use [`write_plant`](@ref), the Tables-compatible views, or an ordinary downstream Julia serializer. |
| `-swap` | **Unsupported** | Byte-order switching belonged to legacy binary output; the supported MTG and OPF writers expose no equivalent flag. |
| `-posx`, `-posy`, and `-posz` | **Supported replacement** | Use `--position X Y Z` or `position=(x, y, z)` in centimetres. |
| `-begin` | **Unsupported** | The application has no legacy hot-start or serialized-scheduler mode. Library workflows must construct and advance explicit Julia state. |
| `-h` | **Supported replacement** | Use `--help` or `-h`; the current help documents only accepted application arguments. |
| one positional scene file | **Deferred in the application** | The CLI currently generates one plant. The Julia API supports native multi-plant scenes and [`ArchitectureCoordinator`](@ref) for cross-plant chronological ordering. |
| `MIRScript` scene commands | **Unsupported** | The application does not launch an external MIR workflow or interpret AMAPStudio scene scripts. |
| `gaspcp aerial root ...` | **Out of scope** | The current package implements the aerial AMAPSim architecture. It does not pair an aerial file with the archived root-model workflow. |

The optional numeric output step attached to `-g`, `-gl`, `-a`, or `-n` is not
accepted by the application. Library callers decide explicitly when to collect
tables or call a supported writer; that is not legacy output-clock parity.

## Extension hooks, not callback emulation

The historical observer interface exposed parameter-access, event, lifecycle,
topology, geometry, and output callbacks. The Julia design retains the useful
modeling boundaries without recreating those callback signatures:

| Historical capability | Current boundary |
| --- | --- |
| Change parameters globally, over time, or for one component | Parsed [`AMAPSimParameters`](@ref) are immutable. The architecture model has no generic live parameter-mutation hook; a future context-aware override needs an explicit schema and tests. |
| Schedule a module event | Other processes can be composed as PlantSimEngine applications. Inserting new event kinds directly into the private AMAPSim queue is not a public extension point; unknown kinds are rejected. |
| Observe creation or deletion | **Composition point:** use PlantSimEngine model scheduling and lifecycle-aware objects rather than C++ observer messages. |
| Attach biomass, ring, crown, or other module-owned values | **Composition point:** keep these in the owning model's typed status or documented MTG attributes. AMAPSim does not assign their biological meaning. |
| Prune, damage, or otherwise alter topology | **Composition point:** traverse the MultiScaleTreeGraph and use PlantSimEngine lifecycle operations. The built-in source-defined natural pruning is not a generic plugin bridge. |
| Override organ dimensions, frames, or shapes | **Composition point:** implement a separate geometry process and use PlantGeom. A legacy geometry callback cannot be loaded directly. |
| Export a selected botanical level or custom representation | Use the stable Tables-compatible views or an ordinary Julia writer. There is no runtime output-module discovery. |

A composition point is an ownership rule, not a claim that a historical model
has been ported. A light, wind, competition, biomass, or root model needs its
own inputs, units, state, lifecycle behavior, numerical tests, and scientific
validation.

## Archived plugin inventory

The reference source snapshot contains the following plugin directories. Their
names are recorded to make omissions visible; their presence in an archive is
not evidence that they were distributed, configured, or scientifically valid
for a particular parameter set.

| Archived group | Directory names | Current status |
| --- | --- | --- |
| AMAPSim-specific process and presentation modules | `AxeBendingTorsionPlugin`, `F`, `FwholePlant`, `GLAmapSim`, `PTE`, `WindPlugin`, `browse`, `clink`, `crownShrink`, `light`, `palmPlugin`, `physiomeca`, `pinalep`, `profs`, `rootPlugin`, `timidity`, `vlight` | **Not bundled and not loadable.** Each requires an independently scoped Julia port; presentation belongs in an optional Makie extension, geometry in PlantGeom-aware code, and functional or environmental behavior in explicit PlantSimEngine models. |
| Generic Vitis process and analysis modules | `Diffusion`, `ExtractBiomass`, `GL1`, `Glds2`, `LightThroughVoxels`, `PipeModel`, `PlantVolume`, `RecordLog`, `Thinning`, `pruner` | **Out of scope as plugin ports.** AMAPSim exposes topology, geometry, trace, summary, and composition surfaces that a maintained Julia package may consume. |
| Dynamic output modules | `OutputForestry`, `OutputGlds`, `OutputLineTree`, `OutputLineTreeAmapsim`, `OutputLineTreeNatfx`, `OutputMtg`, `OutputMtgAmapsim`, `OutputMtgPipe`, `OutputObj`, `OutputProfile`, `OutputRawGlds`, `OutputVoxelSpace` | **Unsupported as plugins.** Only native MTG and standalone embedded OPF 2.0 are public architecture writers; tabular serialization remains a downstream choice. |

The external `gaspp` capture testbed may invoke the archived output modules to
preserve reference evidence. It mounts the installation read-only and never
makes those binaries a package, documentation, or CI dependency.

## Developmental tests and nature-2 productions

`TestSite` and `Nature == 2` are legacy developmental concepts, not canonical
botanical names. In native MTG schema v0.1, one `TestSite` represented a
realized, failed, or cycle-tail developmental attempt. Renaming every such node
would make failed numerical attempts look like botanical units.

During a live schema-v0.3 simulation, these attempts are recorded in a typed
plant-private ledger, and a `Phytomer` is created only when a declared
botanical product is realized. The active program's `organ_symbol` selects that
product-node symbol; failed and cycle-tail tests create no public node and do
not move the apical bud.
`Legacy*TestIndex` attributes on realized phytomeres and
`DevelopmentSiteCount` on their scopes preserve the numerical ranks, while
`Phytomer*Index` and `PhytomerCount` remain contiguous botanical measures.
A v0.1 native MTG is accepted only through
`read_plant(...; normalize_legacy=true)`; `Metamer` is an
input alias normalized to the stable `Phytomer` spelling. That import preserves
the ranks of realized sites and aggregate test horizons, but it cannot rebuild
the per-attempt runtime ledger rows that were never serialized.

Schema v0.2 is also accepted only through that explicit boundary. Its
scope-level `LegacyTestCount` fields become `DevelopmentSiteCount`; Axis and Bud
`PhysiologicalAge` aliases are checked and removed. The same attribute remains
untouched on GrowthUnit and product nodes, where it is production provenance.

For a durable file migration, use
`migrate_plant("plant-v0.1.mtg", "plant-current.mtg")`. It preserves the source,
normalizes through the same explicit reader boundary, and publishes a separate
canonical file transactionally. The v0.1 reader remains an external-format
adapter; it is not used by live schema-v0.3 simulation code.

Immediate, delayed, cycle-delayed, and traumatic child axes are direct
children of their bearer phytomere. They retain `BearerPhytomerID`,
`BearerAxisID`, the one-based `BearerAxisPhytomerIndex` and
`BearerAxisInternodeIndex`, and `BearerInternodeID`. Their birth time, whorl
slot, phyllotaxy, insertion angle, and `InsertionPositionFromTip` preserve event
order and geometry reconstruction. The hermetic synthetic fixtures exercise
all three developmental outcomes and branching mechanisms; they characterize
the Julia algorithm and are not biological calibrations or legacy-executable
captures.

The archived C++ source audit gives the following narrower facts. These paths
refer to the read-only `thevitisnew` reference tree used during the audit; the
package and its tests do not require that tree to exist.

| Observation | Archived evidence | Scope |
| --- | --- | --- |
| numeric nature 2 is `SimpleImmediateOrgan` | `src/VitisModels/AmapSimMod/Include/BrancAMAP.h` and `src/VitisModels/AmapSimMod/BrancAMAP.cpp` | Historical enum and serialization identity only; it does not say “one leaf”. |
| a nature-2 axis does not ramify | `src/VitisModels/AmapSimMod/RamifEngineAMAP.cpp` returns before ramification for `SimpleImmediateOrgan` | Safe structural invariant for the legacy axis. |
| zero realized internodes is a valid transient state | `src/AmapSimPlugins/F/F.cpp` handles newly born buds whose branch test count is zero | Evidence for a pending production, not for an absent botanical organ. |
| several internodes are possible | `src/VitisModels/AmapSimMod/GeomBrancAMAP.cpp` explicitly applies bending to a nature-2 branch when `branchTotalEntnNumber > 1`; `src/VitisModels/AmapSimMod/GrowthEngineAMAP.cpp` obtains the growth-unit test count from the ordinary `rtnben` parameter | Refutes a universal one-production/one-leaf conversion. It does not identify what a particular multi-internode production represents. |
| some outputs treat the production as foliage | `src/VitisPlugins/OutputForestry/OutputForestry.cpp` counts `SimpleImmediateOrgan` geometry as leaf number and surface | Output convention, not a canonical topology definition. |
| legacy MTG is lossy for this identity | `src/VitisPlugins/OutputMtgAmapsim/MtgAmapsimFormat.cpp` skips `SimpleImmediateOrgan` axes | An MTG/OPF pair can support geometry and physiological-age audits, but cannot by itself prove a one-to-one leaf mapping for skipped axes. |

The coffee example is an explicitly narrower profile. Its third FPA lateral
production selects nature 2 for bearers PA1–PA3, routes the child to PA4, and
sets PA4 to at most one test per growth unit. When the raw file is exercised
without a species mapping, every program retains the compatible `:Internode`
product: at stage 1 with seed 2026, 6 of 20 nature-2 axes are pending, 14 own one
source internode, and none has a child axis. Raising both PA4 test-count limits
to three, deliberately outside that profile, instead gives 2 axes with zero, 4
with two, and 14 with three source internodes. These compatibility results show
why nature alone cannot define botanical identity.

Before the documented coffee simulation, the example maps only this validated
third program to `organ_symbol=:Leaf` while preserving the raw source and its
hash. The symbol travels with the child developmental state. When its test is
realized, the ordinary apical event creates a `Phytomer` and one native `Leaf`
below it through the same PlantSimEngine transaction used by compatible
Internode products. The nature-2 PA4 axis remains scheduling and import
provenance; it contains no substitute Internode and defines no auxiliary
geometry-owner contract. A pending test creates neither phytomere nor Leaf.
This is an explicit species/example mapping, not a global interpretation of
`Nature == 2`.

Therefore:

- a failed or cycle-tail developmental test must not become a `Phytomer`;
- an unknown nature-2 production must retain the compatible product and remain
  botanically unclassified until an importer or species profile supplies
  evidence;
- no converter may create one leaf per historical internode merely from the
  numeric nature; and
- any topology migration must retain event-to-object identity, bearer
  identity, ordering, and the geometry inputs listed above.

## Known differences that remain intentional

- Version-2 `.fpa` is the only supported parameter dialect and is read-only.
  AMAPSim.jl provides no public FPA writer and makes no formatting or
  historical-executable round-trip promise.
- The default stochastic policy uses Julia's documented random stream. A
  numeric seed is reproducible within the recorded Julia environment but does
  not claim same-seed identity with the historical generator.
- PlantGeom geometry uses proper orthonormal frames. The current development
  reconstruction temporarily reproduces native Float32 operations and the
  near-vertical `0.0001` guard to qualify the historical mechanisms, then
  conditions the result to a proper frame. This numerical emulation is planned
  for removal before release; bitwise C++ geometry identity is not a public
  compatibility contract.
- Parameter-aware primary insertion currently covers modes 1, 6 and 9; mode 3 is
  straight. Nontrivial primary modes 2/4/5/7/8 are not yet integrated, although
  the live lateral path supports modes 1–9. Mode 9 shares the orientation of mode 1 and adds a radial offset for a lateral with nonzero nominal insertion angle. The accepted Rauh/Merisier stage-two
  cone qualification does not cover those primary configurations.
- Mode-8 insertion accepts an explicit light direction. AMAPSim neither derives
  it directly from PlantMeteo forcing nor silently selects the legacy default;
  a separate light-interception model must own any illumination- and
  geometry-based calculation.
- Native MTG is the full architectural interchange and standalone OPF 2.0 is
  materialized geometry. Linked OPF/OPS, LineTree, NatFX, OBJ, forestry,
  profile, raw-GLDS, voxel, and pipe-specific outputs are not public formats.
- The package does not supply calendar or thermal-time conversion, AMAPStudio
  GUI/project management, a relocatable application bundle, or the historical
  root, palm, light, wind, biomechanical, competition, and whole-plant
  physiology modules.

See [Supported and deferred features](@ref supported-and-deferred) for the
positive current surface, [Validation and reference evidence](@ref validation)
for the compatibility evidence, and the [Release-readiness checklist](@ref
release-checklist) before turning any deferred item into a release claim.
