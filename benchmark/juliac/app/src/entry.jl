# Same maintained model, observations, and runtime step!; only host preparation differs.
import PlantSimEngine as PSE
include("fixture.jl")
const F = DownstreamAMAPSimFixture
include("case.jl")
const CONFIG = F.config(; CASE...)
include("encoding.jl")
include("observations.jl")
include("prepare.jl")
const PREPARED = prepare_finite_case(CONFIG)
const FIXTURE = PREPARED.fixture
const SIMULATION = PREPARED.simulation

function (@main)(args)
    isempty(args) || return Cint(2)
    PSE.current_step(SIMULATION) == 0 || return Cint(1)
    emit_ordinary(Core.stdout, SIMULATION, FIXTURE, CONFIG)
    for _ in 1:CONFIG.steps
        PSE.step!(SIMULATION)
        emit_ordinary(Core.stdout, SIMULATION, FIXTURE, CONFIG)
    end
    return Cint(0)
end
