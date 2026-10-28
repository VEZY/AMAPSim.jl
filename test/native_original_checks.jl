module NativeOriginalFixtures
using Test, AMAPSim, SHA, TOML
const ROOT=normpath(joinpath(@__DIR__,".."))
include(joinpath(ROOT,"dev","native","native.jl"))
const Arena=NativeAMAP
const FIXTURES=joinpath(@__DIR__,"fixtures","native_originals")

function paths(rows)
    result=Dict{Int,Tuple}(0=>())
    pending=Dict(Int(row["axis_id"])=>row for row in rows)
    function path(id)
        haskey(result,id) && return result[id]
        row=pending[id]
        value=(path(Int(row["parent_axis_id"]))...,
            (Int(row["lp_index_zero_based"]),Int(row["bearer_test_index_zero_based"]),Int(row["whorl_slot_zero_based"])))
        result[id]=value
    end
    for id in keys(pending);path(id);end
    result
end

function axis_digest(rows,pathmap)
    io=IOBuffer()
    for row in sort(rows;by=row->pathmap[Int(row["axis_id"])])
        path=pathmap[Int(row["axis_id"])];write(io,htol(Int64(length(path))))
        for triple in path, value in triple;write(io,htol(Int64(value)));end
        for key in ("nature","lp_index_zero_based","whorl_slot_zero_based","whorl_size","growth_unit_count","realized_count","test_count")
            write(io,htol(Int64(row[key])))
        end
        for key in ("phy_age_initial","birth_time")
            write(io,htol(reinterpret(UInt64,Float64(row[key]))))
        end
    end
    bytes2hex(sha256(take!(io)))
end

function rng_state(rng)
    (copy(rng.words),copy(rng.saved_counters),copy(rng.needs_reinitialization),
        rng.stream,rng.counter,rng.draws)
end

function run_checks()
    reference=TOML.parsefile(joinpath(FIXTURES,"reference.toml"))
    @testset "Original FPA native engine against independent C++" begin
        for case in reference["cases"]
            @testset "$(case["name"])" begin
                input=joinpath(FIXTURES,case["input"])
                @test bytes2hex(sha256(read(input)))==case["input_sha256"]
                model=Arena.simulate(input,case["stage"];seed=1)
                observed=Arena.observations(model)
                @test observed["counts"]["axes"]==case["axes"]
                @test observed["counts"]["realized"]==case["organs"]
                @test observed["counts"]["geometry_organs"]==case["organs"]
                @test observed["development_time"]==case["stage"]
                @test observed["last_event_time"]==case["last_event_time"]
                pathmap=paths(observed["axes"])
                @test length(Set(values(pathmap)))==length(pathmap)
                @test axis_digest(observed["axes"],pathmap)==case["axis_sha256"]
                organs=Dict((pathmap[Int(o["axis_id"])],Int(o["axis_internode_index_zero_based"]))=>o
                    for o in observed["organs"])
                @test length(organs)==case["organs"]
                for expected in case["geometry"]
                    path=Tuple(Tuple(Int.(part)) for part in expected["axis_path"])
                    organ=organs[(path,Int(expected["index"]))]
                    for key in ("base","tip","length","diameter_bottom","diameter_top",
                        "frame_main","frame_secondary","frame_normal")
                        actual,wanted=organ[key],expected[key]
                        if actual isa AbstractVector
                            @test length(actual)==length(wanted)
                            for (a,b) in zip(actual,wanted)
                                @test abs(a-b)<=reference["absolute_tolerance"]+reference["relative_tolerance"]*abs(b)
                            end
                        else
                            @test abs(actual-wanted)<=reference["absolute_tolerance"]+reference["relative_tolerance"]*abs(wanted)
                        end
                    end
                end
                # Geometry must not consume the architectural stream. Repeated
                # updates and intermediate visualization preserve continuation.
                before=rng_state(model.plant.rng)
                Arena.geometry!(model)
                @test rng_state(model.plant.rng)==before
                @test Arena.observations(model)==observed
                staged=Arena.NativeModel(input;seed=1)
                Arena.advance_to!(staged,1.0)
                Arena.advance_to!(staged,case["stage"])
                @test Arena.observations(staged)==observed
                @test rng_state(staged.plant.rng)==rng_state(model.plant.rng)
            end
        end
    end
end
end
