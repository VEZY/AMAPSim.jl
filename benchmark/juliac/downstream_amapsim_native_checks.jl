module DownstreamAMAPSimNativeChecks
using Test
include("downstream_amapsim_checks.jl")
const C = DownstreamAMAPSimChecks
const F, PSE = C.F, C.PSE
include(joinpath(@__DIR__, "app", "src", "encoding.jl"))
include(joinpath(@__DIR__, "app", "src", "observations.jl"))

function check_native(executable; nplants=1, steps=16, increment=.5, seed=1,
    outputs=:all, profile=:branch46)
    profile in (:branch46, :merisier) || throw(ArgumentError("Unknown AMAP profile."))
    input = profile === :branch46 ? joinpath(F.ROOT, "test", "fixtures", "native_arena", "branch46.fpa") :
        joinpath(F.ROOT, "test", "fixtures", "native_originals", "merisier.fpa")
    config = F.config(; nplants, steps, increment, seed, outputs, input)
    fixture = F.construct(config)
    simulation = F.prepare_baseline(fixture, config)
    expected = IOBuffer()
    emit_ordinary(expected, simulation, fixture, config)
    for _ in 1:steps
        PSE.step!(simulation)
        emit_ordinary(expected, simulation, fixture, config)
    end
    # A fresh process starts from the untouched real step-zero image.
    actual = read(Cmd([abspath(executable)]))
    @test actual == take!(expected)
    F.verify_sources(config)
    return (; plants=nplants, steps, outputs, profile, bytes=length(actual),
        sha256=bytes2hex(F.sha256(actual)), work=F.work(simulation, fixture))
end
end
