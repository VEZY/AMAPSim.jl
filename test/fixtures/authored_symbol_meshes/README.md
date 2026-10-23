# Authored SMB geometry oracle

These three tiny geometric inputs were written for this validation: an open
quad blade, a capped four-sided cylinder, and a closed octahedron. No historical
AMAPStudio symbol resource or species geometry is redistributed here. Names
such as leaflike and fruitlike describe authored shapes, not botanical identity
or a claim that either stage-two reference plant contains those organs.

The big-endian SMB writer is in `capture_authored_symbol_meshes.py` and its
complete mathematical inputs are in `authored_inputs.toml`. The original C++
`Symbole::read` and `Symbole::CalculerPoints` parsed those temporary SMB files
and produced the frozen vertices, native polygon boundaries, UVs and normals.
Each case ran twice with identical output. The native parser was not replaced
by a Python or Julia parser, and no Julia geometry was captured as an expected
value. Native sources and binaries remain external.

Source asset coordinates are normalized. Materialized vertices use metres;
the input dimensions and translation use historical centimetres. The source
transforms `(x,y,z)` to `(x,y*dilat,z*dilat)`, where
`dilat=x*(top-bottom)+bottom`, then applies the recorded row-major matrix.
The final native exporter maps the intermediate point `(a,b,c)` to
`(b,c,-a)/100`. Raw native polygon boundaries are preserved; any triangle fans
are explicitly derived by the comparator. Native forward-transformed normals
are distinct from inverse-transpose or geometric face normals.

`reference.toml` and `index.toml` authenticate the raw observations, authored
inputs, producer tools and native-source receipt. The empty owner inventory
makes no real-plant topology or Native Leaf claim. This fixture qualifies
parser/asset mapping/taper/mesh backends; it does not implement a production
SMB importer or automatic DTA-to-organ binding.

Regenerate with a pinned local compiler image and original source mounted
read-only; the tool disables networking and deletes temporary build files:

```sh
python3 reference/legacy/cpp/capture_authored_symbol_meshes.py \
  --source /path/to/historical/thevitisnew/src \
  --output /private/tmp/new-authored-symbol-meshes
```

Actual native Rauh/Merisier resource observations stay outside the repository
under the explicit local validation directory. This redistributable authored
fixture provides hermetic CI inputs without copying those protected assets.
