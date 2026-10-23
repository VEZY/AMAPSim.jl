# Native primary insertion and radial attachment

Four compact observations use the original C++ Vector3/Matrix4 and projection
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
