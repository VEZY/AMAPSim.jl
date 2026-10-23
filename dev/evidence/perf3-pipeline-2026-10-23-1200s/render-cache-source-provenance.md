# Equal-coordinate render cache: local source provenance

Static ownership analysis of the pinned dependency sources. The separate synthetic probe and completed O2 run are recorded in this evidence report; source inspection alone does not establish a runtime pass.

The pinned ComputePipeline compares distinct mutable arrays by `isequal`.
When an output compares equal, it keeps its previously stored value. Makie
decomposes a mesh into a `positions` array, propagates identity transforms
without copying, and GLMakie consumes `positions_transformed_f32c` as its vertex
input. Thus an evicted frame can have its coordinate vector still owned by the
active plot, while its owner vector and frame object are collectible.

The validation preserves zero retained evicted owner vectors and
permits at most one evicted coordinate vector only when it is identical to
both the current plot positions and current shader positions and its values
match the currently published frame coordinates. Previous-cycle vectors must
all collect after a reset trajectory; all vectors from all cycles and the
last plot/shader buffers must collect after closing and replacing our owned
current Figure. Scientific state, geometry, parameters and RNG comparisons
are unchanged.

The synthetic probe independently verifies this behavior before the qualification
is applied. The observer correction is committed as `710762a`. Both the probe
and final O2 run pass; their original reports and receipts are preserved.

## ComputePipeline 0.1.8

Local source: `/Users/rvezy/.julia/packages/ComputePipeline/E2l50/src/ComputePipeline.jl`

SHA256: `c9fe0a4b1ac18c2647fe3de60a9f6998a8a7f85caf7f9ea6c6b08170b4768983`

Lines 476-484:

```julia
476: function Base.setindex!(input::Input, value)
477:     if is_same(input.value, value)
478:         # Skip if the value is the same as before
479:         return value
480:     end
481:     input.value = value
482:     mark_dirty!(input)
483:     update_observables!(input)
484:     return value
```

Lines 582-589:

```julia
582:     if isnothing(value) || is_same(edge.outputs[i][], value)
583:         edge.output_nodes[i].dirty = false
584:     else
585:         edge.output_nodes[i].dirty = true
586:         edge.outputs[i][] = deref(value)
587:     end
588:     if !isempty(result)
589:         next_val = first(result)
```

Lines 602-621:

```julia
602: is_same(@nospecialize(a), @nospecialize(b)) = false
603: is_same(a::Symbol, b::Symbol) = a == b
604: function is_same(a::T, b::T) where {T}
605:     if isbitstype(T)
606:         # We can compare immutable isbits type per value with `===`
607:         return a === b
608:     else
609:         # For mutable types, we can only compare them if they're not pointing to the same  object
610:         # If they are the same, we have to give up since we can't test if they got mutated in-between
611:         # Otherwise we can compare by equivalence
612:         same_object = a === b
613:         return same_object ? false : isequal(a, b)
614:     end
615: end
616: function is_same(old::Array, new::Array)
617:     # same pointer means memory aliased (which does not require old === new)
618:     # and same memory means we can't compare before and after => assume not same
619:     is_distinct = pointer(old) !== pointer(new)
620:     return is_distinct && isequal(old, new)
621: end
```

## Makie 0.24.16 decomposition

Local source: `/Users/rvezy/.julia/packages/Makie/dVJIx/src/compute-plots.jl`

SHA256: `cb6ebdb0b80450a9340c2d34841c697ea15ef4fafd1fbfaa9c4e3a8fa04a22d4`

Lines 934-943:

```julia
934: function register_mesh_decomposition!(attr)
935:     # :arg1 is user input, :mesh is after convert_arguments and dim converts (?)
936:     map!(attr, :mesh, [:positions, :faces, :normals, :texturecoordinates]) do merged
937:         pos = coordinates(merged)
938:         faces = decompose(GLTriangleFace, merged)
939:         normies = normals(merged)
940:         texturecoords = texturecoordinates(merged)
941:         return (pos, faces, normies, texturecoords)
942:     end
943:
```

Lines 300-307:

```julia
300: function register_positions_transformed!(
301:         attr::ComputeGraph;
302:         input_name::Symbol = :positions, output_name::Symbol = :positions_transformed
303:     )
304:     haskey(attr.outputs, input_name) || error("$input_name not found while trying to register positions transforms")
305:     map!(apply_transform, attr, [:transform_func, input_name], output_name)
306:     return
307: end
```

Lines 339-347:

```julia
339:         if !is_data_space(space) || isnothing(f32c) || (is_identity_transform(f32c) && is_float_safe(scale, trans))
340:             pos = changed[1] ? el32convert(positions) : nothing
341:             return (pos,)
342:         elseif false # is_identity_transform(f32c) && !is_float_safe(scale, trans)
343:             # edge case: positions not float safe, model not float safe but result in float safe range
344:             # (this means positions -> world not float safe, but appears float safe)
345:         elseif false # is_float_safe(scale, trans) && is_rot_free
346:             # fast path: can swap order of f32c and model, i.e. apply model on GPU
347:         elseif false # is_rot_free
```

## Makie 0.24.16 transforms

Local source: `/Users/rvezy/.julia/packages/Makie/dVJIx/src/layouting/transformation.jl`

SHA256: `e2530ac95eab1e2b9184bd8a5125fcec86d00b59158bb1412d7fd77bc20447fc`

Lines 323-327:

```julia
323: """
324: apply_transform(f::typeof(identity), x) = x
325: # these are all ambiguity fixes
326: apply_transform(f::typeof(identity), x::AbstractArray) = x
327: apply_transform(f::typeof(identity), x::VecTypes) = x
```

## GLMakie 0.13.16

Local source: `/Users/rvezy/.julia/packages/GLMakie/r7t5p/src/plot-primitives.jl`

SHA256: `f581babd6c6c5490b7f020ae6f14696912d3a4ab2d72562e5f0e5274da688cf2`

Lines 1072-1099:

```julia
1072: function draw_atomic(screen::Screen, scene::Scene, plot::Mesh)
1073:     attr = plot.attributes
1074:
1075:     generic_robj_setup(screen, scene, plot)
1076:     Makie.add_computation!(attr, Val(:uniform_clip_planes))
1077:     Makie.register_world_normalmatrix!(attr)
1078:     Makie.register_view_normalmatrix!(attr)
1079:
1080:     inputs = [
1081:         # Special
1082:         :space,
1083:         # Needs explicit handling
1084:         :alpha_colormap, :scaled_color, :scaled_colorrange,
1085:     ]
1086:     uniforms = [
1087:         :positions_transformed_f32c, :faces, :normals, :texturecoordinates,
1088:         :lowclip_color, :highclip_color, :nan_color, :model_f32c, :matcap,
1089:         :diffuse, :specular, :shininess, :backlight, :world_normalmatrix,
1090:         :view_normalmatrix, :pattern_uv_transform, :fetch_pixel,
1091:         :interpolate_in_fragment_shader,
1092:     ]
1093:
1094:     input2glname = Dict{Symbol, Symbol}(
1095:         :positions_transformed_f32c => :vertices,
1096:         :alpha_colormap => :color_map, :scaled_colorrange => :color_norm,
1097:         :lowclip_color => :lowclip, :highclip_color => :highclip,
1098:         :scaled_color => :image, :model_f32c => :model,
1099:         :pattern_uv_transform => :uv_transform,
```

## GeometryBasics 0.5.13

Local source: `/Users/rvezy/.julia/packages/GeometryBasics/J6kyK/src/basic_types.jl`

SHA256: `780acd7c622667d45ea492d6d75c98b234c42d4c83698ae28d45568f41206a57`

Lines 584-587:

```julia
584: coordinates(mesh::Mesh) = mesh.position
585: faces(mesh::Mesh) = mesh.faces
586: normals(mesh::Mesh) = hasproperty(mesh, :normal) ? mesh.normal : nothing
587: texturecoordinates(mesh::Mesh) = hasproperty(mesh, :uv) ? mesh.uv : nothing
```
