"""Fresh DEFAULT MTG/PSE source-before/after controls; no arena or alternate executor."""
module DefaultCoreMeasurements
using AMAPSim, SHA
import PlantSimEngine as PSE
import ..DefaultCoreQualification as Q
function source_image(root)
    files=sort!(filter(path->endswith(path,".jl"),[joinpath(dir,file) for
        (dir,_,files) in walkdir(joinpath(root,"src")) for file in files]))
    bytes2hex(sha256(join([relpath(file,root)*":"*bytes2hex(sha256(read(file))) for file in files],"\n")))
end
const SOURCE_IMAGE=source_image(pkgdir(AMAPSim))
const PSE_IMAGE=source_image(pkgdir(PSE))
function verify_sources()
    source_image(pkgdir(AMAPSim))==SOURCE_IMAGE || error("loaded AMAPSim source image changed")
    source_image(pkgdir(PSE))==PSE_IMAGE || error("loaded PSE source image changed")
end
function config(report,input)
    T=report["clock"]=="Core.Float64" ? Float64 : report["clock"]=="Core.Float32" ? Float32 : error("unsupported qualified clock")
    return (input=abspath(input),input_sha256=report["input_sha256"],copies=Int(report["copies"]),
        time_type=T,increment=report["increment"],steps=Int(report["steps"]),seed=Int(report["seed"]),
        outputs=Symbol(report["outputs"]),expected_hash=last(report["rows"])["all"])
end
metrics(t)=(seconds=t.time,bytes=t.bytes,allocations=Base.gc_alloc_count(t.gcstats),
    gc_seconds=t.gctime,compile_seconds=t.compile_time,recompile_seconds=t.recompile_time)
function trial(cfg)
    verify_sources()
    bytes2hex(sha256(read(cfg.input)))==cfg.input_sha256 || error("qualified FPA input changed")
    GC.gc()
    construction=@timed Q.author(cfg.input;copies=cfg.copies,time_type=cfg.time_type,
        increment=cfg.increment,seed=cfg.seed)
    preparation=@timed PSE.run!(construction.value.model;steps=0,outputs=cfg.outputs)
    execution=@timed PSE.continue!(preparation.value;steps=cfg.steps)
    state=merge(construction.value,(simulation=preparation.value,))
    fp=Q.fingerprint(state) # Complete state/status/geometry/history/RNG outside clocks.
    fp.all==cfg.expected_hash || error("qualified default scientific fingerprint changed")
    verify_sources()
    return (construction=metrics(construction),preparation=metrics(preparation),
        execution=metrics(execution),fingerprint=fp.all,work=Q.work(state))
end
function measure_case(cfg;samples=5,timed=true)
    samples>=3 || throw(ArgumentError("use at least three samples"))
    rows=[merge((sample=sample,),trial(cfg)) for sample in 1:samples]
    return (timed,samples,configuration=(input=cfg.input,input_sha256=cfg.input_sha256,
        copies=cfg.copies,clock=Q.label(cfg.time_type),increment=cfg.increment,
        steps=cfg.steps,seed=cfg.seed,outputs=cfg.outputs),rows,
        source_root=realpath(pkgdir(AMAPSim)),source_sha256=SOURCE_IMAGE,
        pse_root=realpath(pkgdir(PSE)),pse_sha256=PSE_IMAGE,
        gc_before_each_trial=true,validation_outside_clocks=true,
        boundaries=(construction="original FPA parsing + default MTG topology/build_model",
            preparation="ordinary PSE.run!(steps=0)",execution="ordinary PSE.continue!(steps=N)"))
end
end
