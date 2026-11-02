"""Fresh ordinary-PSE phase controls for previously qualified AMAP source pairs.

Include native_typing_parity.jl first. Prepare controls in one Kaimon cell,
then warm/measure in later cells so the dynamically loaded source modules are
visible in the calling world. Warmup records are not performance estimates.
"""
module NativeTypingMeasurements
using AMAPSim, PlantSimEngine, SHA
import ..NativeTypingParity
const PSE=PlantSimEngine
const Q=NativeTypingParity

function _configuration(row)
    profile=Symbol(row["profile"]); copies=Int(row["copies"])
    profile in (:branch46,:merisier) || error("unsupported qualified input")
    copies in (1,4) || error("unsupported qualified plant count")
    input=profile===:branch46 ? joinpath(Q.PORT,"test","fixtures","native_arena","branch46.fpa") :
        joinpath(Q.PORT,"test","fixtures","native_originals","merisier.fpa")
    work=(objects=Int(row["objects"]),internodes=Int(row["internodes"]),
        rng_draws=Int(row["rng_draws"]),output_streams=Int(row["output_streams"]),
        retained_samples=Int(row["retained_samples"]))
    return (profile,copies,steps=Int(row["steps"]),outputs=Symbol(row["outputs"]),
        increment=0.5,input,input_sha256=bytes2hex(sha256(read(input))),
        expected_fingerprint=last(row["per_step_fingerprint_sha256"]),expected_work=work)
end

"""Load original and ported native modules once; do not time this authoring step."""
function prepare_controls(baseline_root,qualified)
    qualified["fingerprint_epoch"]==Q.FINGERPRINT_EPOCH || error("qualification fingerprint epoch differs")
    baseline=realpath(baseline_root)
    baseline==Q.PORT && error("original and ported sources must be separate")
    source=Q.image(baseline)
    isequal(source,Q.image(Q.PORT)) || error("package scientific sources differ")
    original_native=Q.image(baseline,"dev/native")
    ported_native=Q.image(Q.PORT,"dev/native")
    original=Q.lane(baseline,:AMAPOrdinaryOriginalControl)
    ported=Q.lane(Q.PORT,:AMAPOrdinaryPortedControl)
    return (baseline,source,original_native,ported_native,original,ported,
        fingerprint_epoch=Q.FINGERPRINT_EPOCH,
        configurations=Tuple(_configuration(row) for row in qualified["cases"]))
end

function _guard_sources(control)
    control.fingerprint_epoch==Q.FINGERPRINT_EPOCH || error("control fingerprint epoch differs")
    isequal(Q.image(control.baseline),control.source) || error("original scientific source changed")
    isequal(Q.image(Q.PORT),control.source) || error("ported scientific source changed")
    isequal(Q.image(control.baseline,"dev/native"),control.original_native) || error("original native source changed")
    isequal(Q.image(Q.PORT,"dev/native"),control.ported_native) || error("ported native source changed")
    nothing
end

_metrics(t)=(seconds=t.time,bytes=t.bytes,allocations=Base.gc_alloc_count(t.gcstats),
    gc_seconds=t.gctime,compile_seconds=t.compile_time,recompile_seconds=t.recompile_time)

function _work(sim,lane)
    objects=collect(PSE.model_objects(sim.model))
    plants=filter(obj->obj.scale===:Plant,objects)
    draws=sum(lane.NativeAMAPPSE.native_state(sim.model,obj.id).native.plant.rng.draws for obj in plants)
    return (objects=length(objects),internodes=count(obj->obj.scale===:IN,objects),
        rng_draws=draws,output_streams=length(PSE.outputs(sim)),
        retained_samples=sum(length,values(PSE.outputs(sim));init=0))
end

function _trial(control,index,arm)
    lane=arm===:original ? control.original : arm===:ported ? control.ported : error("unknown source arm")
    cfg=control.configurations[index]
    bytes2hex(sha256(read(cfg.input)))==cfg.input_sha256 || error("qualified FPA input changed")
    GC.gc() # Outside all phase clocks, identically for both source arms.
    construction=@timed Q.scenario(lane,cfg.input,cfg.copies,cfg.increment)
    preparation=@timed PSE.run!(construction.value;steps=0,outputs=cfg.outputs)
    execution=@timed PSE.continue!(preparation.value;steps=cfg.steps)
    # Full scientific/RNG/topology/history validation is outside every clock.
    observed=Q.fingerprint(preparation.value,lane)
    digest=bytes2hex(sha256(repr(observed)))
    digest==cfg.expected_fingerprint || error("full fingerprint mismatch for $(cfg.profile), $(cfg.copies), $arm")
    work=_work(preparation.value,lane)
    isequal(work,cfg.expected_work) || error("qualified work counts changed")
    return (arm,construction=_metrics(construction),preparation=_metrics(preparation),
        execution=_metrics(execution),fingerprint_sha256=digest,work)
end

"""One excluded warmup per source, including complete outside-clock validation."""
function warm_case(control,index)
    _guard_sources(control)
    rows=[_trial(control,index,arm) for arm in (:original,:ported)]
    _guard_sources(control)
    return (timed=false,fingerprint_epoch=control.fingerprint_epoch,config=control.configurations[index],rows)
end

"""Fresh trials with alternating source order; request a quiet timing window first."""
function measure_case(control,index;samples=5)
    samples>=3 || throw(ArgumentError("at least three measured samples are required"))
    _guard_sources(control)
    rows=NamedTuple[]
    for sample in 1:samples
        order=isodd(sample) ? (:original,:ported) : (:ported,:original)
        for arm in order
            push!(rows,merge((sample=sample,),_trial(control,index,arm)))
        end
    end
    _guard_sources(control)
    return (timed=true,fingerprint_epoch=control.fingerprint_epoch,samples,config=control.configurations[index],rows,
        gc_before_each_trial=true,validation_outside_phase_clocks=true,
        construction_boundary="fresh NativePlant/scenario with original FPA authoring",
        preparation_boundary="ordinary run!(steps=0)",
        execution_boundary="ordinary continue!(steps=N)")
end
end
