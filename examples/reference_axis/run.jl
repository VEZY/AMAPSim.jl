using AMAPSim, Bonito, WGLMakie
include("historical_replay.jl")
using .HistoricalWorkshopReplay: historical_axis_frames

"""Serve a reference-axis workshop on the loopback interface and return its server."""
function serve_reference_axis(path=joinpath(pkgdir(AMAPSim), "test", "fixtures",
        "native_originals", "merisier.fpa"); port=18473)
    WGLMakie.activate!()
    app = isnothing(path) ? reference_axis_editor(; historical_replay=historical_axis_frames) :
        reference_axis_editor(path; historical_replay=historical_axis_frames)
    server = Bonito.Server(app, "127.0.0.1", port)
    @info "AMAPSim reference axis" url="http://127.0.0.1:$(server.port)/"
    return server
end

if abspath(PROGRAM_FILE) == @__FILE__
    server = isempty(ARGS) ? serve_reference_axis() : serve_reference_axis(only(ARGS))
    wait(server)
end
