function validate_ui(Viewer, output)
    Engine=Viewer.Engine
    checks=String[]
    v=Base.invokelatest(Viewer.create_viewer;profile=:merisier,visible=false,
        start_renderloop=false,worker=true,max_horizon=0.5,step=0.25)
    function require(condition,label)
        condition || error("UI check failed: "*label)
        push!(checks,label)
    end
    waitfor(predicate)=timedwait(predicate,15.0;pollint=0.01)==:ok ||
        error("UI operation timed out")
    memory=Int[]
    try
        plot_count=length(v.axis.scene.plots)
        v.controls.step.clicks[] += 1
        waitfor(() -> v.published_frame[] !== nothing && v.published_frame[].horizon==0.25)
        require(v.controller.live_horizon==0.25,"Step button advances one complete target")
        require(v.controls.history.selection[]==length(v.controller.frames),"history selects published frame")
        rng_before=copy(Viewer.Engine.AMAPSim.PlantSimEngine.model_status(
            v.controller.model,v.controller.topology.plant).rng)
        v.controls.history.selection[]=1
        waitfor(() -> v.published_frame[].horizon==0.0)
        require(v.controller.live_horizon==0.25,"history does not rewind live model")
        rng_after=copy(Viewer.Engine.AMAPSim.PlantSimEngine.model_status(
            v.controller.model,v.controller.topology.plant).rng)
        require(isequal(rng_before,rng_after),"history preserves architecture RNG")
        v.controls.play.clicks[] += 1
        waitfor(() -> v.controller.live_horizon==0.5 && !v.controller.playing && !v.controller.busy)
        require(length(v.axis.scene.plots)==plot_count,"playback reuses one plot")
        old_frame=v.published_frame[]
        generation=v.controller.generation
        for i in 1:10
            Base.invokelatest(Viewer.request_reset!,v,isodd(i) ? :merisier : :rauh)
        end
        waitfor(() -> v.controller.generation>generation && v.published_frame[].profile==:rauh &&
            v.published_frame[].horizon==0.0 && v.pending_reset[]===nothing)
        require(v.controller.generation==generation+1,"ten queued requests coalesce to latest")
        rejected=false
        try
            Base.invokelatest(Viewer.publish!,v,old_frame)
        catch error
            rejected=error isa ArgumentError
        end
        require(rejected,"stale generation cannot publish")
        for i in 1:5
            generation=v.controller.generation
            profile=isodd(i) ? :merisier : :rauh
            Base.invokelatest(Viewer.request_reset!,v,profile)
            waitfor(() -> v.controller.generation>generation && v.published_frame[].profile==profile &&
                v.published_frame[].horizon==0.0 && v.pending_reset[]===nothing)
            GC.gc()
            push!(memory,Base.summarysize(v.controller))
            require(length(v.axis.scene.plots)==plot_count,"reset "*string(i)*" keeps plot count")
            require(length(v.controller.frames)<=v.controller.frame_capacity,"reset "*string(i)*" frame bound")
            require(length(v.controller.metrics)<=v.controller.metric_capacity,"reset "*string(i)*" metric bound")
        end
        v.controls.play.clicks[]+=1
        yield()
        Engine.cancel!(v.controller)
        waitfor(() -> !v.controller.busy)
        accepted=v.controller.live_horizon
        sleep(0.2)
        require(v.controller.live_horizon==accepted,"pause stops at completed boundary")
        require(!v.controller.playing,"pause acknowledges playback flag")
    finally
        Base.invokelatest(Viewer.close!,v)
        timedwait(()->istaskdone(v.task),5.0;pollint=0.01)
    end
    require(istaskdone(v.task) && !istaskfailed(v.task),"worker terminates cleanly")
    require(isempty(v.listeners),"listeners disconnected")
    require(!isopen(v.screen),"screen closed without reuse")
    report=Dict("status"=>"passed","checks"=>checks,"check_count"=>length(checks),
        "reset_controller_summarysize_bytes"=>memory,
        "limits"=>["Short lifecycle smoke, not a long-term leak or VRAM test.",
            "Cancellation is cooperative between complete steps.",
            "Buttons and menus exercise their registered Observable callbacks; this is not a manual usability trial."])
    open(output,"w") do io
        AMAPSimGrowthMeasurements.TOML.print(io,report;sorted=true)
    end
    println("UI_VALIDATION_COMPLETE checks=",length(checks)," worker_done=",istaskdone(v.task));flush(stdout)
    return report
end
