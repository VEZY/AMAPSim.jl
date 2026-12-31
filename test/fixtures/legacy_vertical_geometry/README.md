# Tiny native near-vertical frame oracle

Eight observations use the historical C++ `Vector3`, `Matrix4` and
`projection_plan` implementations; six exercise aliased mode-8 bending and two
exercise separate-reference mode-1 insertion. There are no random draws or
whole-plant simulations. The source-level operation sequence is reproduced by
[`near_vertical_bending.cpp`](../../../reference/legacy/cpp/near_vertical_bending.cpp).

`raw.jsonl` is native output, including its non-unit/nonorthogonal legacy
frames. `expectations.json` additionally records a separately derived proper
PlantGeom boundary: normalize main, project secondary perpendicular to main,
normalize it, then take the cross product. That boundary is not a native frame.
`provenance.json` pins the native source files, pinned compiler image, harness,
raw output and boundary derivation. The Julia regression pins the historical
captures by hash and checks unperturbed rotations and proper frames analytically.
The light target before bending is `(0,0,100)`; final gravity is `(0,0,1)`.

To regenerate, use the external historical source tree pinned by the receipt.
Compile outside the repository; do not add native sources or binaries here.
For example, with that tree mounted read-only as `/native`, and a temporary
folder containing the harness as `oracle.cpp` mounted as `/work`, the capture
was built with the image SHA in the receipt using:

```sh
g++ -std=gnu++11 -O0 -fpermissive -DSTATIC_LIB \
  -I/native/VitisCore/Include -I/native/VitisCore/Utilities \
  -I/native/VitisModels/digR \
  /work/oracle.cpp /native/VitisCore/Vector.cpp /native/VitisCore/Matrix.cpp \
  /native/VitisCore/Archive.cpp /native/VitisCore/VitisObject.cpp \
  -o /work/oracle
/work/oracle > /work/raw.jsonl
```

Keep the container network disabled and native mount read-only. The preserved
`derive_proper_boundary.py` is the exact original derivation (its SHA is in the
receipt). Run a copy in the same temporary folder with the harness named
`oracle.cpp` and the generated `raw.jsonl`; it regenerates expectations and the
receipt. Its `source` path explicitly names the original local historical tree;
point a local copy at an equivalent source tree when using another machine and
verify every native source SHA before accepting newly generated observations.
The files here require no `/tmp` path or native executable to run Julia tests.
