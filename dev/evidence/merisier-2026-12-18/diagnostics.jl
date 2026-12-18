# In the same session as the benchmark, after including merisier_equivalent.jl.
module MerisierDiagnostics
using ..MerisierEquivalent
using Profile, Statistics
const M = MerisierEquivalent

function run_step!(sim)
    t = @timed M.PSE.step!(sim)
    return (; ms=t.time*1000, bytes=t.bytes)
end

function by_step(params, config; rounds=12)
    cases = (:plant_every, :qualification)
    rows = NamedTuple[]
    for round in 0:rounds
        for variant in (iseven(round) ? cases : reverse(cases))
            _, sim = M.prepare(params, config, variant)
            GC.gc()
            for step in 1:M.STEPS
                result = run_step!(sim)
                round == 0 || push!(rows, (; round, variant=String(variant), step, result...))
            end
        end
    end
    return rows
end

function profile_steps(params, config; trials=6)
    jobs = [M.prepare(params, config, :qualification) for _ in 1:trials]
    GC.gc()
    Profile.clear()
    Profile.@profile for (native, sim) in jobs
        M.advance!(native, sim, :qualification)
    end
    raw = Profile.fetch(include_meta=false)
    dict = Profile.getdict(raw)
    stack = Set{Symbol}()
    counts = Dict{String,Int}()
    for ptr in raw
        if ptr == 0
            if :step! in stack && :advance! in stack
                for name in stack
                    key = string(name)
                    counts[key] = get(counts, key, 0) + 1
                end
            end
            empty!(stack)
        else
            for line in dict[ptr]
                !line.from_c && push!(stack, line.func)
            end
        end
    end
    return counts
end

function diagnose(path)
    ispath(path) && error("Choose a new results path")
    parameters = M.AMAPSim.read_parameters(M.FILE)
    config = M.F.config(; input=M.FILE, steps=M.STEPS, seed=1, increment=0.5, outputs=:none)
    rows = by_step(parameters, config)
    counts = profile_steps(parameters, config)
    names = ("step!", "_refresh_simulation_runtime!", "_refresh_runtime_bindings!",
        "_synchronize!", "advance_to!", "_refresh_simulation_execution_plan!", "register_object!")
    result = Dict("stack_counts"=>Dict(k=>counts[k] for k in names),
        "rows"=>[Dict(string(k)=>v for (k,v) in pairs(r)) for r in rows])
    open(io->M.TOML.print(io,result; sorted=true), path, "w")
    return result["stack_counts"]
end
end
