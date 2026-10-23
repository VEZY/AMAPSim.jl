using Test, TOML, LinearAlgebra, PlantGeom, MultiScaleTreeGraph, GeometryBasics, StaticArrays
import PlantGeom: RGB, nvertices, nelements
import AMAPSim, Serialization, Random
LinearAlgebra.BLAS.set_num_threads(1)
realpath(pkgdir(PlantGeom)) == realpath("/Users/rvezy/Documents/dev/AMAPSim/PlantGeom-incremental") || error("wrong PlantGeom")
output=joinpath(ENV["AMAPSIM_PERF3_OUTPUT_DIR"],"tests.toml")
report=Dict{String,Any}("status"=>"running","plantgeom_source"=>pathof(PlantGeom),"opt_level"=>Int(Base.JLOptions().opt_level))
try
    cd(joinpath(pkgdir(PlantGeom),"test"))
    for file in ("test-extrusion-mesh.jl","test-procedural-geometry.jl","test-scene-ownership.jl")
        run = @timed @testset "$file" begin;include(joinpath(pkgdir(PlantGeom),"test",file));end
        report[file]=Dict("seconds"=>run.time,"compile_seconds"=>run.compile_time,"allocated_bytes"=>run.bytes,"test_counts"=>repr(Test.get_test_counts(run.value)))
    end
    entries = open(Serialization.deserialize, "/Users/rvezy/Documents/dev/AMAPSim/archive/validation/perf3-geometry-2026-10-22/inputs/frozen-inputs.bin")
    footprints=Dict{String,Any}[]
    footprint_run = @timed @testset "Retained cache footprint" begin
    for profile in (:rauh,:merisier)
        entry=only(filter(x->x.profile===profile && x.horizon==3.0,entries))
        scene=deepcopy(entry.scene)
        AMAPSim.build_geometry!(scene;parameters=entry.parameters,rng=Random.Xoshiro(0),internode_sides=8,cap_ends=false)
        cache=GeometryMaterializationCache()
        empty_size=Base.summarysize(cache)
        first_mesh,_=PlantGeom.build_merged_mesh_with_map(scene;materialization_cache=cache)
        populated_size=Base.summarysize(cache)
        first_stats=materialization_cache_stats(cache)
        second_mesh,_=PlantGeom.build_merged_mesh_with_map(scene;materialization_cache=cache)
        repeated_stats=materialization_cache_stats(cache)
        @test first_stats.entries==repeated_stats.entries>0
        @test repeated_stats.last.hits==first_stats.entries
        @test repeated_stats.last.misses==0
        @test isequal(GeometryBasics.coordinates(first_mesh),GeometryBasics.coordinates(second_mesh))
        empty!(cache)
        @test materialization_cache_stats(cache).entries==0
        cleared_size=Base.summarysize(cache)
        # Dict capacity can remain allocated after empty!; mesh entries are gone.
        push!(footprints,Dict("profile"=>string(profile),"horizon"=>3.0,"entries"=>first_stats.entries,"cache_size_bytes_empty"=>empty_size,"cache_size_bytes_populated"=>populated_size,"cache_size_bytes_after_clear"=>cleared_size,"repeated_hits"=>repeated_stats.last.hits))
    end
    end
    report["footprint_tests"]=Dict("seconds"=>footprint_run.time,"test_counts"=>repr(Test.get_test_counts(footprint_run.value)))
    report["footprints"]=footprints
    report["status"]="passed"
finally
    open(output,"w") do io;TOML.print(io,report;sorted=true);end
end
