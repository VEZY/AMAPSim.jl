module NativeArenaFixtures
using Test, AMAPSim, SHA, TOML
const ROOT=normpath(joinpath(@__DIR__,".."))
include(joinpath(ROOT,"dev","native","core.jl"))
const Arena=NativeAMAPCore
const FIXTURES=joinpath(@__DIR__,"fixtures","native_arena")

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

function run_checks()
    reference=TOML.parsefile(joinpath(FIXTURES,"reference.toml"))
    @testset "Independent C++ native arena checkpoints" begin
        for case in reference["cases"]
            @testset "$(case["name"])" begin
                input=joinpath(FIXTURES,case["input"])
                @test bytes2hex(sha256(read(input)))==case["input_sha256"]
                tree=Arena.run(input,case["stage"])
                observation=Arena.observations(tree)
                @test observation["counts"]["axes"]==case["axes"]
                @test observation["counts"]["realized"]==case["organs"]
                @test observation["counts"]["geometry_organs"]==case["organs"]
                @test observation["development_time"]==case["stage"]
                @test observation["last_event_time"]==case["stage"]
                pathmap=paths(observation["axes"])
                @test axis_digest(observation["axes"],pathmap)==case["axis_sha256"]
                ids=Dict(path=>id for (id,path) in pathmap if id!=0)
                organs=Dict((Int(organ.axis),Int(organ.rank))=>organ for organ in tree.organs)
                for expected in case["geometry"]
                    path=Tuple(Tuple(Int.(part)) for part in expected["axis_path"])
                    organ=organs[(ids[path],Int(expected["index"]))]
                    fields=(base=organ.base,tip=organ.tip,length=organ.length,
                        diameter_bottom=organ.diameter_bottom,diameter_top=organ.diameter_top,
                        frame_main=organ.frame[1],frame_secondary=organ.frame[2],frame_normal=organ.frame[3])
                    for (key,value) in pairs(fields)
                        wanted=expected[string(key)]
                        actual=value isa Tuple ? collect(Float64.(value)) : Float64(value)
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
            end
        end
        # The first kernel is deliberately guarded: the real-profile extension
        # has its own engine and must not silently run this deterministic subset.
        rauh=joinpath(@__DIR__,"fixtures","short_profile_replay","rauh_initialization","input.fpa")
        @test_throws ArgumentError Arena.compile_parameters(AMAPSim.read_parameters(rauh))
        @test_throws ArgumentError Arena.run(joinpath(FIXTURES,"branch46.fpa"),2.0)
    end
end
end
