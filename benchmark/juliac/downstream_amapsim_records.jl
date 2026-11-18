module DownstreamAMAPSimRecords
using SHA
include(joinpath(@__DIR__, "app", "src", "fixture.jl"))
const F = DownstreamAMAPSimFixture
const PSE = F.PSE
include(joinpath(@__DIR__, "app", "src", "encoding.jl"))
include(joinpath(@__DIR__, "app", "src", "observations.jl"))

"""Write complete ordinary records from a fresh real scenario.

Run the same entry in isolated Kaimon environments to compare PSE revisions.
The destination is published only after all requested checkpoints return.
"""
function write_ordinary_records(destination; kwargs...)
    ispath(destination) && throw(ArgumentError("Use a new records destination."))
    config = F.config(; kwargs...)
    fixture = F.construct(config)
    F.admission(fixture)
    simulation = F.prepare_baseline(fixture, config)
    buffer = IOBuffer()
    emit_ordinary(buffer, simulation, fixture, config)
    for _ in 1:config.steps
        PSE.step!(simulation)
        emit_ordinary(buffer, simulation, fixture, config)
    end
    PSE.current_step(simulation) == config.steps || error("Incomplete ordinary trajectory.")
    F.verify_sources(config)
    bytes = take!(buffer)
    mktemp(dirname(abspath(destination))) do path, stream
        write(stream, bytes)
        close(stream)
        mv(path, destination)
    end
    return (; steps=config.steps, checkpoints=config.steps+1,
        bytes=length(bytes), sha256=bytes2hex(sha256(bytes)))
end
end
