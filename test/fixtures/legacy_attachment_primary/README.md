# Native primary insertion and radial attachment

The original four compact observations use the C++ Vector3/Matrix4 and projection
operations with source-level mode-1/mode-6 initialization and radial translation.
The cases cover randomized primary modes 1 and 6, an oblique bearer with a
child direction after native mode-8 bending, and the same geometry with nominal
insertion zero. There are no RNG calls: the effective Alea scalar is an explicit
input, rather than a reseeded cross-language generator.

`raw.jsonl` retains native Float32 outputs. `proper_boundaries.json` separately
normalizes the two primary frames using Gram–Schmidt in Python; it is an explicit
PlantGeom boundary, not a native frame. The receipt pins source files, producers,
compiler image and output. Two native runs produced identical raw bytes. The
first complete Merisier profile uses primary mode 1 at age 1 and mode 6 for its
Nature-2 axes at age 601; this tiny oracle supports both operations independently.

Native attachment is enabled only when the original insertion type differs
from 1 and the nominal caller insertion angle is nonzero. Randomization and angle
wrapping receive the angle by value and do not change that gate. The selected
bearer cone supplies its own top diameter. After initial child bending, the
source projects child main using the raw bearer main, normalizes the projection
only when its norm exceeds 1e-10, and multiplies by Float32(0.4) times that diameter.
`projection_mat` normalizes an unused copy of the bearer; its returned expression
uses the original raw vector. Native matrix multiplication forms attachment
translation in its original Float32 addition order.

Regenerate outside any retained build archive, from the repository root:

```sh
python3 reference/legacy/cpp/capture_attachment_primary.py \
  --source /path/to/historical/thevitisnew/src \
  --output /private/tmp/new-attachment-primary-capture
```

The tool uses the pinned local compiler image with networking disabled and
mounts the historical source read-only. It deletes temporary binaries/builds,
checks source hashes before and after capture, and retains only the compact raw
observations, derived primary boundaries and provenance. Compare native source
hashes with the versioned receipt before accepting a regenerated reference.

## Lateral mode-6 epsilon extension

The original four-case harness, capture tool, raw observations and receipt stay
byte-identical. `lateral_six_raw.jsonl` adds eight independently captured native
cases, with a separate `lateral_six_provenance.json`. Its new observer includes
the pinned original harness without calling that harness's main function.
`lateral_six_cases.toml` is a portable projection of the explicit authored proper
Float64 inputs and the separately derived proper output boundaries. It supports
Julia's standard-library TOML reader without a JSON dependency.

The native guard casts the authored current frame to Float32, copies the
reference frame, compares both absolute horizontal reference-main components
against the double literal `0.0001`, and replaces only reference-main X with
Float32(0.0001). It leaves the current main unchanged. In particular,
Float32(0.0001) is slightly below the double threshold and still satisfies the
strict comparison. The controls include the previous/equal/next Float32 X
values, equal/next Float32 Y values, negative components inside the guard,
an oblique unguarded frame, and zero insertion with nonzero phyllotaxy.

The capture supplies realized insertion and phyllotaxy directly and performs no
randomization or draw. Mode 6 computes the left-associated matrix product
`(R(reference_main, phyllotaxy) * R(reference_normal, -insertion)) * current`,
then runs native determine_plagio toward unit world up. Native rotation axes
are not normalized. The raw output additionally records the nested product
for an explicit arithmetic comparison: the maximum entry difference is
1.4901161193847656e-7 before boundary conditioning and 6.543210084863915e-8
after it on these eight cases. Julia regression tests declare an absolute
2eps(Float32) arithmetic allowance separately from the much larger guard effect
and the strict proper-frame requirement; these references make no exact raw
matrix-entry parity claim.

Regenerate the extension into a new temporary directory:

```sh
python3 reference/legacy/cpp/capture_lateral_six.py \
  --source /path/to/historical/thevitisnew/src \
  --output /private/tmp/new-lateral-six-capture
```

As with the original capture, builds are temporary, native sources are mounted
read-only, networking is disabled, and two executions must produce identical
raw bytes. No native binary or source-tree copy is retained in the repository.
