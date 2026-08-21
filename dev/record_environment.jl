module AMAPSimEnvironmentEvidence

using InteractiveUtils
using Pkg

const FORMAT_VERSION = 1

"""
    write_environment_report(path)

Write a plain-text description of the active Julia environment to `path`.
The report records a small versioned header, Julia system information, and the
complete manifest-mode package status used by a validation job.
"""
function write_environment_report(path::AbstractString)
    destination = abspath(path)
    mkpath(dirname(destination))
    temporary, io = mktemp(dirname(destination))
    try
        active_project = something(Base.active_project(), "")
        println(io, "AMAPSim environment evidence")
        println(io, "format_version = $FORMAT_VERSION")
        println(io, "active_project = ", repr(active_project))
        println(io, "julia_version = ", repr(string(VERSION)))
        println(io, "kernel = ", repr(string(Sys.KERNEL)))
        println(io, "architecture = ", repr(string(Sys.ARCH)))
        println(io, "threads = ", Threads.nthreads())
        println(io)
        versioninfo(io)
        println(io)
        Pkg.status(; io, mode=Pkg.PKGMODE_MANIFEST)
        close(io)
        mv(temporary, destination; force=true)
    finally
        isopen(io) && close(io)
        isfile(temporary) && rm(temporary; force=true)
    end
    return destination
end

function main(args=ARGS)
    length(args) == 1 || error(
        "usage: julia --project=<environment> dev/record_environment.jl OUTPUT",
    )
    destination = write_environment_report(only(args))
    println("Wrote AMAPSim environment evidence to $destination")
    return nothing
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    AMAPSimEnvironmentEvidence.main()
end
