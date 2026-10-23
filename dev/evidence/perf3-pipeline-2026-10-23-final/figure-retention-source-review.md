# Independent Figure/Screen source and contract review

Date: 2026-10-23. Static source review only; this reviewer launched no Julia process. The parent agent owns all executable validation receipts and the cumulative 600 s budget.

The graphics manifest pins Makie 0.24.16, GLMakie 0.13.16, and Observables 0.5.5. Source inspection identifies this strong-reference path:

`Makie.CURRENT_FIGURE -> Figure.scene -> deregister_callbacks -> ObserverFunction.f -> OnAny.f -> closure capturing Screen`

- `Makie/dVJIx/src/figures.jl:33-52` defines the strong global `Ref` and its locked setter.
- `Makie/dVJIx/src/scenes.jl:711-715` sets every newly constructed Figure as current.
- `GLMakie/r7t5p/src/screen.jl:583-597` registers `onany((args...) -> screen.requires_update = true, scene, ...)`.
- `Makie/dVJIx/src/scenes.jl:175-178` stores the returned ObserverFunctions on the scene.
- `Observables/YdEbO/src/Observables.jl:42-45,414-416,469-479` stores the callback closure through ObserverFunction/OnAny.
- `GLMakie/r7t5p/src/screen.jl:707-767` destroys backend resources and removes registry ownership without emptying the Figure's scene callback vector.

Source inference: the last closed Figure may therefore keep the destroyed Screen object alive even after its render resources, task and registry ownership have been released. This explains a bounded possible owner; source inspection alone does not prove runtime collectability or absence of other roots. The separate Figure replacement probe and full validation receipts supply executable evidence.

The reviewed patch preserves immediate gates for cleared histories/listeners, closed controller, destroyed owned Screen, exact registry-set preservation and empty Screen scene/render resources/task. Immediate WeakRef gates still require the scientific controller and source scene to collect. Screen retention before replacement is accepted only when the current Figure is the owned Figure. A non-inlined helper holds the reentrant Makie current-Figure lock, compares the current Figure's scene by identity to the owned weak scene reference and creates one unshown Figure only on a match. It never clears or replaces an unrelated current Figure and creates no GL Screen. After that helper returns and full GC runs, the validator strictly requires all four old weak targets (controller, scientific scene, Figure scene, Screen) to collect. Using mutable `Figure.scene` avoids relying on the lifetime identity of immutable Figure boxes.

The callback-control suite's immediate post-scope Screen WeakRefs remain observations. The full manual Rauh and Merisier profile paths provide the strict post-replacement lifecycle gates. These checks qualify the bounded execution only; they do not measure VRAM or establish long-duration memory stability.

Source SHA-256 values read during this review:

| Source file | SHA-256 |
| --- | --- |
| Makie/dVJIx/src/figures.jl | `3778605189d48fd51f81932c655e17ee2166b990e0cf6ae194b3b489bc55e901` |
| Makie/dVJIx/src/scenes.jl | `225850bac433135e317b11d9414882969ff7f493dbf71137a6da420dfa231324` |
| GLMakie/r7t5p/src/screen.jl | `4e28ea7ea0d9f4b89664d4d47d7c8c85e6a71cd6dcd5a277e442880a9b7a72dc` |
| Observables/YdEbO/src/Observables.jl | `db74cb4b92d95e32873939bbf42d70533423840705c6994a7164e58cb6cb1222` |
