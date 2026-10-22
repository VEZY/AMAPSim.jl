# Temporary view construction: narrow candidate review

Read-only source review, 2026-10-22. No Julia process was run and no production
method or upstream package was edited by this review.

Source: AMAPSim `src/geometry/reconstruction.jl`; installed MTG 0.16.0,
`/Users/rvezy/.julia/packages/MultiScaleTreeGraph/kbBTp`, tree
`e0a59af35ec574c4c0221a29e70d33e051692e12` as pinned by AMAPSim's manifest.
The preceding Rauh profile records work in `_geometry_attribute_copy`,
`ColumnarAttrs` conversion, `Node`, and `bind_columnar_child!`.

## Candidate 1: stage the copy once

`_geometry_attribute_copy` currently creates a Dict, scans the source length to
size it, and inserts every retained value. `Node(parent, encoding, attrs)` then
calls `_to_columnar_attrs`; `ColumnarAttrs(dict)` allocates a second Dict and
copies every pair again. Binding writes staged values into the destination
store and empties this staging Dict.

Test returning a fresh `MultiScaleTreeGraph.ColumnarAttrs()` from the private
copy helper and populating it through ordinary AbstractDict `setindex!`.
The existing `get`, `pop!`, and `setindex!` operations used before insertion all
have unbound implementations. The Node constructor preserves the supplied
unbound container, so the second Dict copy disappears. Skip the former
`length(source_attributes)` scan because this interface has no size-hint method.
Retain identical filtering, including only skipping `nothing`, not `missing`,
and copying unknown/custom values by reference. Do not deep-copy prototype
payloads or filter down to a closed list of presumed geometry inputs.

Gate this change with exact reconstruction and custom prototype tests: Dict
capacity, pair iteration, and therefore initial column order can differ even
when the attributes and their values are identical. Attribute iteration order
is not a stated dictionary contract, but a custom callback can expose it.

Do not take ownership of the first Dict through `NodeAttrRef`/`staged` fields,
write raw bucket columns, or bypass binding/store validation. Those approaches
couple AMAPSim to MTG internals and can violate present-bit and node-ID rules.

## Candidate 2: reuse the known root for automatic IDs

Replace only the organ insertion call with the public explicit-ID constructor:

```julia
Node(MultiScaleTreeGraph.new_id(view), view_parent, encoding, attributes)
```

The implicit constructor currently calls `new_id(get_root(view_parent))`.
`get_root` walks the whole parent chain. This fresh private geometry view never
reparents or detaches nodes, so the local `view` is already exactly that root.
`new_id(view)` reads the store's maximum assigned ID in O(1). The explicit-ID
constructor still validates and binds it normally. This preserves automatic
ID allocation without a separate local counter or altered overflow policy.

## Measurement boundary

Measure both candidates individually before combining. Attribute staging alone
is a microbenchmark, not a claim about complete reconstruction. Reuse frozen
Rauh/Merisier inputs and the existing alternating-order, fresh-copy A/B gate for
production eligibility. Check full geometry objects, persisted attributes,
raw per-owner and merged meshes, owner order, source nonmutation, and complete
RNG bytes. Include missing/null aliases, lowercase aliases, custom values and
prototypes, repeated builds, and valid and invalid insertion/error cases.
No dependency migration, MTG backend, persistent cache, new public API, or RNG
policy change is needed for either candidate.
