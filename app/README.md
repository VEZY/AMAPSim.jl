# AMAPSim command-line application

The optional application exposes AMAPSim's public Julia API. From the repository
root, use the bundled example to check a profile and generate one plant.

```sh
julia --project=app app/amapsim.jl models Leaf
julia --project=app app/amapsim.jl describe AMAPSim.PinnateLeaf@1
julia --project=app app/amapsim.jl inspect app/test/fixtures/synthetic.toml
julia --project=app app/amapsim.jl validate app/test/fixtures/synthetic.toml
julia --project=app app/amapsim.jl app/test/fixtures/synthetic.toml 2 \
  --seed 1 --format mtg --output plant.mtg --manifest run.toml --json
```

The four query commands emit JSON by default. Generation accepts a version-2
`.fpa` file or a species profile in TOML. It prints paths as text unless
`--json` is set. In JSON mode, read `result` on stdout after success or
`error.message` and `error.hint` on stderr after failure. The app uses ArgParse.jl
and JSON.jl. AMAPSim handles model lookup, profile validation and simulation.

Exit code `0` means success, `2` means command-line parsing failed, and `1`
means a profile, model, parameter, generation, geometry or publication step
failed. Without `--output`, the deterministic output name is
`<parameter>_<stage>_<seed>.<format>` in the current directory.

See the [command-line guide](../docs/src/62-command-line.md) for installation,
JSON examples and output options.
