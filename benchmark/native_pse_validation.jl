module NativePSEFinalChecks
using AMAPSim, PlantSimEngine, SHA
const PSE = PlantSimEngine

"""Execute every literal Julia fence in dev/native/PSE.md in a fresh ordinary module."""
function documentation_recipe(root=pkgdir(AMAPSim))
    @assert realpath(root) == realpath(pkgdir(AMAPSim))
    path = joinpath(root, "dev", "native", "PSE.md")
    blocks = [m.captures[1] for m in eachmatch(r"```julia\s*\n(.*?)```"s, read(path, String))]
    @assert length(blocks) == 2
    scope = Core.eval(@__MODULE__, Expr(:module, true, gensym(:LiteralNativePSEDoc), Expr(:block)))
    Base.include_string(scope, join(blocks, "\n"), path)
    return Base.invokelatest(doc_result, scope, path, length(blocks))
end
function doc_result(scope, path, block_count)
    model = getfield(scope, :model)
    objects = PSE.model_objects(model; scale=:IN)
    @assert !isempty(objects)
    @assert all(isequal(object.status.Length, object.status.length_seen) for object in objects)
    @assert all(isempty(PSE.model_objects(model; scale=s)) for s in (:Leaf, :GU, :Axis))
    native = getfield(scope, :NativeAMAPPSE).native_state(model, :tree).native
    @assert native.plant.time == 1.0
    (passed=true, blocks=block_count, checked=length(objects),
        sha256=bytes2hex(sha256(read(path))))
end

"""Check every final LengthProbe output and every boundary's complete native fingerprint."""
function consumer_case(Bench, input, horizon; steps=4)
    N, B = Bench.N, Bench.B
    parameters = AMAPSim.read_parameters(input)
    increment = Float64(horizon) / steps
    direct = N.NativeModel(parameters; seed=1)
    app = PSE.ModelSpec(Bench.LengthProbe(); name=:length_probe, on=PSE.Many(scale=:IN))
    model = B.scenario((B.NativePlant(:plant, parameters; seed=1,
        development_increment=increment),); applications=(app,),
        scales=(Internode=:IN,), geometry=true)
    simulation = PSE.run!(model; steps=0, outputs=:none)
    native = B.native_state(model, :plant).native
    for _ in 1:steps
        PSE.step!(simulation)
        N.advance_to!(direct, direct.plant.time + increment; geometry=true)
        @assert Bench.fingerprint(native) == Bench.fingerprint(direct)
    end
    objects = PSE.model_objects(model; scale=:IN)
    expected = count(o -> o.active && native.plant.axes[o.axis].active, native.plant.organs)
    @assert length(objects) == expected > 0
    for object in objects
        plant, symbol, slot = object.id.value
        @assert plant === :plant && symbol === :Internode
        status = PSE.model_status(model, object.id)
        length_native = native.plant.organs[slot].length
        @assert isequal(status.length, length_native)
        @assert isequal(status.observed_length, length_native)
    end
    (passed=true, checked=length(objects), horizon=Float64(horizon), steps=steps,
        fingerprint=Bench.fingerprint(native))
end

replace_time(record, value) = typeof(record)(ntuple(i ->
    fieldname(typeof(record), i) === :time ? value : getfield(record, i),
    fieldcount(typeof(record)))...)

"""Reversible, outside-clock negative controls; no simulation continues while perturbed."""
function fingerprint_controls(Bench, input)
    native = Bench.N.NativeModel(input; seed=1)
    Bench.N.advance_to!(native, 1.5; geometry=true)
    baseline = Bench.fingerprint(native)
    @assert Bench.fingerprint(native) == baseline
    oldword = native.plant.rng.words[1, 1]
    rng_changed = false
    try
        native.plant.rng.words[1, 1] = oldword ⊻ UInt64(1)
        rng_changed = Bench.fingerprint(native) != baseline
    finally
        native.plant.rng.words[1, 1] = oldword
    end
    @assert rng_changed && Bench.fingerprint(native) == baseline
    changed = Dict{Symbol,Bool}()
    for name in (:events, :trace)
        records = getfield(native.plant, name)
        @assert !isempty(records)
        original = records[1]
        try
            records[1] = replace_time(original, original.time + 0.125)
            changed[name] = Bench.fingerprint(native) != baseline
        finally
            records[1] = original
        end
        @assert changed[name] && Bench.fingerprint(native) == baseline
    end
    (passed=true, stable_repeat=true, rng_word_detected=rng_changed,
        event_field_detected=changed[:events], trace_field_detected=changed[:trace],
        all_restored=true, fingerprint=baseline)
end
end
