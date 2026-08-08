# AMAPSim command-line application

The optional application is a thin wrapper around AMAPSim's public Julia API.
It uses ArgParse.jl from this separate environment and adds no CLI dependency
to the core package:

```sh
julia --project=app app/amapsim.jl species.fpa 20 \
  --seed 1 --format mtg --output plant.mtg --manifest run.toml
```

ArgParse was selected over Comonicon for the first ordinary Julia application.
The current interface needs explicit argument validation, help, and exit-code
control, while command generation and standalone application packaging are not
yet requirements. The application calls only `generate_plant`,
`build_geometry!`, `write_plant`, and `write_run_manifest`; simulation logic
remains in AMAPSim.

Exit code `0` means success, `2` means command-line parsing failed, and `1`
means parameter reading, generation, geometry reconstruction, or publication
failed. Without `--output`, the deterministic output name is
`<parameter>_<stage>_<seed>.<format>` in the current directory.
