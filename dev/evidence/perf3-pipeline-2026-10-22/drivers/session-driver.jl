# Evaluated in this task's existing Kaimon REPL on its main thread.
const PIPELINE_SESSION_STARTED = time_ns()
const PIPELINE_SESSION_FOLDER = "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-pipeline-2026-10-22/session-final"
const PIPELINE_ORIGINAL_LOAD_PATH = copy(LOAD_PATH)
const PIPELINE_SESSION_LOG = open(joinpath(PIPELINE_SESSION_FOLDER,"process.log"),"w")
try
    push!(LOAD_PATH,"/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth")
    @eval using AMAPSim, LinearAlgebra
    @assert occursin("ColumnarAttrs",repr(first(code_lowered(AMAPSim._geometry_attribute_copy,Tuple{Any}))))
    Base.include(Main,"/Users/rvezy/Documents/dev/AMAPSim/AMAPSim.jl/examples/interactive_growth/validate_pipeline.jl")
    global PIPELINE_REPORT = Base.invokelatest(AMAPSimPipelineValidation.run_validation;
        frozen_inputs="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin",
        geometry_receipt="/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-view-2026-10-22/comparison/comparison.toml",
        output=joinpath(PIPELINE_SESSION_FOLDER,"pipeline.toml"),hard_seconds=240)
    @assert PIPELINE_REPORT["status"]=="passed_complete_pipeline"
    PIPELINE_REPORT["execution_mode"]="existing Kaimon session; scientific package already loaded; graphics loading/first trajectories retained separately"
    PIPELINE_REPORT["session_pid"]=getpid()
    PIPELINE_REPORT["elapsed_seconds_including_session_driver"]=(time_ns()-PIPELINE_SESSION_STARTED)/1e9
    AMAPSimPipelineValidation.M.checkpoint(PIPELINE_REPORT,joinpath(PIPELINE_SESSION_FOLDER,"pipeline.toml"))
    global PIPELINE_COMPLETION_STATUS="passed"
catch exception
    showerror(PIPELINE_SESSION_LOG,exception,catch_backtrace())
    flush(PIPELINE_SESSION_LOG)
    global PIPELINE_COMPLETION_STATUS="failed"
finally
    empty!(LOAD_PATH)
    append!(LOAD_PATH,PIPELINE_ORIGINAL_LOAD_PATH)
    close(PIPELINE_SESSION_LOG)
    @eval import TOML
    completion=Dict("status"=>PIPELINE_COMPLETION_STATUS,"elapsed_seconds"=>(time_ns()-PIPELINE_SESSION_STARTED)/1e9,
        "thread_id"=>Threads.threadid(),"pid"=>getpid(),"load_path_restored"=>LOAD_PATH==PIPELINE_ORIGINAL_LOAD_PATH)
    temporary=joinpath(PIPELINE_SESSION_FOLDER,"completion.toml.partial")
    open(temporary,"w") do io
        TOML.print(io,completion;sorted=true)
    end
    mv(temporary,joinpath(PIPELINE_SESSION_FOLDER,"completion.toml"))
end
