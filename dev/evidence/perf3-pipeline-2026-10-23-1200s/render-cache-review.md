# Independent review of the qualified render cache

Reviewed applied `pipeline-controls.jl` and `validate_pipeline.jl` while the
second full O2 run was in progress. No Julia process was launched by this
reviewer and no measured source was changed. No actionable rooting or false
exemption issue was found. This static review does not assert run completion.

WeakRefs are constructed and inspected behind non-inlined function boundaries;
recorded diagnostics contain only counts, strings and booleans. Retention of an
evicted GrowthFrame would retain its owner vector as well as its coordinates,
so zero retained retired owner vectors still rejects that failure. Every
previous-cycle buffer, including its final two history frames, must collect
after the next reset trajectory. After closing and replacing the owned Figure,
all 39 frame buffer pairs per profile and both last plot/shader arrays must
collect. The cache qualification is conservative for future nonidentity plot
transforms because it requires identity with both raw and shader positions.

## Suggested evidence paragraph

The equal-coordinate cache was qualified with a separate synthetic test using
the real publisher and synchronized readback. Thirteen detached triangle
frames formed three groups of identical coordinates. With a history capacity
of two, the first coordinate vector of the final group (frame 9) remained
identical to both the current plot positions and the shader input positions;
its owner vector had collected, and its coordinates exactly equalled the
latest published frame. Only the two history frames (11 and 12) retained their
owner vectors. A reset to different coordinates released every vertex and
owner vector from all thirteen probe frames. This matches the pinned
ComputePipeline 0.1.8 equality suppression and the Makie 0.24.16 / GLMakie
0.13.16 mesh pipeline documented in `render-cache-source-provenance.md`.
The full validation therefore permits at most one retired coordinate vector
only when those same identity and equality checks hold, retains the zero
retired-owner requirement, and additionally requires every prior-cycle buffer
to collect after reset and every frame/plot buffer to collect after Figure
replacement. Scientific state, exact geometry and architecture RNG gates are
unchanged. This qualifies the bounded pinned pipeline; it does not establish
long-duration memory behavior or measure VRAM.

## Reviewed source hashes

- `examples/interactive_growth/pipeline-controls.jl`: `5cb3b706db421056d75476d8df501521dff6ef5494743ad5803f8b41a8ea036a`
- `examples/interactive_growth/validate_pipeline.jl`: `2f95309e545afa78562181c6f8b506523e13d4e0f0adf4b1dc5646c6622990c0`
