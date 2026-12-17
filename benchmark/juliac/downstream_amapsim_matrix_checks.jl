module DownstreamAMAPSimMatrixChecks
using Test, SHA, TOML
include("downstream_amapsim_native_checks.jl")
const C = DownstreamAMAPSimNativeChecks
const F, PSE = C.F, C.PSE
include(joinpath(@__DIR__, "app", "src", "case.jl"))

function _configuration(case)
    input = case.profile === :branch46 ?
        joinpath(F.ROOT,"test","fixtures","native_arena","branch46.fpa") :
        joinpath(F.ROOT,"test","fixtures","native_originals","merisier.fpa")
    config = F.config(; nplants=case.nplants,steps=case.steps,outputs=case.outputs,
        increment=case.increment,seed=case.seed,input)
    forcing = TOML.parsefile(joinpath(@__DIR__,"app","src","reference_cases",case.label*".case.toml"))
    @test (config.nplants,config.steps,String(config.outputs),config.increment,string(config.seed),
        basename(config.input),config.input_sha256) ==
        (forcing["nplants"],forcing["steps"],forcing["outputs"],forcing["increment"],forcing["seed"],
        forcing["profile"],forcing["input_sha256"])
    return config
end

function _ordinary_records(case)
    config = _configuration(case)
    fixture = F.construct(config)
    F.admission(fixture)
    simulation = F.prepare_baseline(fixture,config)
    reference = readlines(joinpath(@__DIR__,"app","src","reference_cases",case.label*".samples"))
    @test length(reference) == case.steps + 1
    expected = IOBuffer()
    sizes = Int[]
    observed = String[]
    for tick in 0:case.steps
        tick > 0 && PSE.step!(simulation)
        checkpoint = IOBuffer()
        C.emit_ordinary(checkpoint,simulation,fixture,config)
        bytes = take!(checkpoint)
        canonical = IOBuffer()
        F.Bench.value_bytes!(canonical,F.fingerprint(simulation,fixture; snapshot_v2=true))
        fields = take!(canonical)
        row = string(tick," ",length(bytes)," ",bytes2hex(sha256(bytes))," ",
            length(fields)," ",bytes2hex(sha256(fields)))
        @test row == reference[tick+1]
        push!(observed,row)
        push!(sizes,length(bytes))
        write(expected,bytes)
    end
    expected_bytes = take!(expected)
    F.verify_sources(config)
    return (; config, fixture, simulation, reference, observed, sizes, expected_bytes)
end

"""Compare both independent encodings to the frozen v2 rows without a compiler."""
function check_ordinary_matrix()
    return @testset "Ordinary AMAPSim against 77 frozen checkpoints" begin
        for case in values(MATRIX_CASES)
            _ordinary_records(case)
        end
    end
end

function check_matrix(executable; destination)
    ispath(destination) && throw(ArgumentError("Use a new matrix records directory."))
    mkpath(destination)
    executable = abspath(executable)
    binary_sha = bytes2hex(sha256(read(executable)))
    results = NamedTuple[]
    for case in values(MATRIX_CASES)
        (; config, fixture, simulation, reference, observed, sizes, expected_bytes) = _ordinary_records(case)
        @test bytes2hex(sha256(read(executable))) == binary_sha
        actual = read(Cmd([executable,case.label]))
        @test actual == expected_bytes
        @test bytes2hex(sha256(read(executable))) == binary_sha
        open(joinpath(destination,case.label*".ordinary.records"),"w") do io
            write(io,expected_bytes)
        end
        open(joinpath(destination,case.label*".native.records"),"w") do io
            write(io,actual)
        end
        write(joinpath(destination,case.label*".ordinary.samples"),join(observed,"\n")*"\n")
        # Native offsets come from independent ordinary checkpoint lengths.
        # Hash the native bytes at those offsets; do not copy expected hashes.
        offset = 1
        open(joinpath(destination,case.label*".native.samples"),"w") do io
            for (index,size) in enumerate(sizes)
                stop = offset + size - 1
                @test stop <= length(actual)
                digest = bytes2hex(sha256(view(actual,offset:stop)))
                fields = split(reference[index])
                @test (size,digest) == (parse(Int,fields[2]),String(fields[3]))
                println(io,index-1," ",size," ",digest)
                offset = stop + 1
            end
        end
        @test offset == length(actual)+1
        F.verify_sources(config)
        work = F.work(simulation,fixture)
        @test !isempty(work.newborn_ids)
        if case.profile === :merisier
            @test sum(row.rng_draws for row in work.native) > 0
        end
        push!(results,(case=case.label,checkpoints=case.steps+1,bytes=length(actual),
            sha256=bytes2hex(sha256(actual)),plants=case.nplants,outputs=case.outputs,
            input_sha256=config.input_sha256,newborns=length(work.newborn_ids)))
    end
    @test sum(row.checkpoints for row in results) == 77
    return (; executable_sha256=binary_sha,cases=results,checkpoints=77)
end
end
