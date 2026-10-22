# Bounded, headless downstream validation. Start this process through Kaimon.
# The caller supplies an isolated environment and a hard 300 s process deadline.
const VPALM_DRIVER_STARTED_NS = time_ns()
using Test, Dates, Random, SHA, TOML, Serialization, Statistics
using XPalm
using XPalm.Models
const VPalm = XPalm.load_vpalm!()
import XPalm: Palm
using GeometryBasics, MultiScaleTreeGraph, PlantGeom, PlantMeteo, PlantSimEngine
using CSV, DataFrames, Unitful
import StableRNGs: StableRNG
import PlantSimEngine: model_objects, run!

const VPALM_OUT = abspath(ENV["AMAPSIM_UPSTREAM_OUTPUT_DIR"])
const VPALM_XPALM_ROOT = dirname(dirname(pathof(XPalm)))
const dirtest = joinpath(VPALM_XPALM_ROOT, "test")
const VPALM_SOFT_SECONDS = parse(Float64, get(ENV, "AMAPSIM_UPSTREAM_SOFT_SECONDS", "270"))
mkpath(VPALM_OUT)
const vpalm_parameters = VPalm.read_parameters(joinpath(dirtest, "references", "vpalm-parameter_file.yml"))
const meteo = CSV.read(joinpath(VPALM_XPALM_ROOT, "0-data", "meteo.csv"), DataFrame)
if :duration ∉ propertynames(meteo)
    meteo.duration = fill(Day(1), nrow(meteo))
end

vpalm_elapsed() = (time_ns() - VPALM_DRIVER_STARTED_NS) / 1e9
function vpalm_budget!(phase)
    vpalm_elapsed() <= VPALM_SOFT_SECONDS || error("VPalm soft budget exhausted before $phase")
end
function vpalm_write_toml(path, value)
    open(path, "w") do io
        TOML.print(io, value; sorted=true)
    end
end
function vpalm_serialize_hex(value)
    io = IOBuffer()
    Serialization.serialize(io, value)
    bytes2hex(take!(io))
end

# Canonical, lossless scalar encoding: floating point bit patterns and quantity
# units survive instead of rounding geometry or reducing RNG to its next draw.
function vpalm_canonical!(io, value)
    if value === nothing
        print(io, "nothing;")
    elseif value === missing
        print(io, "missing;")
    elseif value isa Unitful.AbstractQuantity
        print(io, "quantity:")
        vpalm_canonical!(io, string(Unitful.unit(value)))
        vpalm_canonical!(io, Unitful.ustrip(value))
    elseif value isa AbstractFloat
        print(io, string(typeof(value)), ':', bitstring(value), ';')
    elseif value isa Integer || value isa Rational
        print(io, string(typeof(value)), ':', value, ';')
    elseif value isa Symbol || value isa AbstractString || value isa Char
        text = string(value)
        print(io, string(typeof(value)), ':', ncodeunits(text), ':', text, ';')
    elseif value isa AbstractDict
        print(io, "dict:", length(value), '{')
        ordered = sort!(collect(keys(value)); by=x -> (string(typeof(x)), string(x)))
        for key in ordered
            vpalm_canonical!(io, key)
            vpalm_canonical!(io, value[key])
        end
        print(io, "};")
    elseif value isa NamedTuple
        print(io, "namedtuple:")
        for key in propertynames(value)
            vpalm_canonical!(io, key)
            vpalm_canonical!(io, getproperty(value, key))
        end
        print(io, ';')
    elseif value isa AbstractArray || value isa Tuple
        print(io, string(typeof(value)), ':')
        value isa AbstractArray && print(io, size(value))
        print(io, '[')
        for element in value
            vpalm_canonical!(io, element)
        end
        print(io, "];")
    elseif value isa Pair
        print(io, "pair:")
        vpalm_canonical!(io, first(value))
        vpalm_canonical!(io, last(value))
    elseif value isa Random.AbstractRNG
        print(io, "rng:", vpalm_serialize_hex(copy(value)), ';')
    elseif value isa Dates.TimeType || value isa Dates.Period
        print(io, string(typeof(value)), ':', value, ';')
    else
        error("Unsupported attribute type $(typeof(value)); extend the canonical encoder rather than silently omit it")
    end
    return nothing
end
function vpalm_canonical(value)
    io = IOBuffer()
    vpalm_canonical!(io, value)
    String(take!(io))
end
vpalm_digest(value) = bytes2hex(SHA.sha256(vpalm_canonical(value)))

function vpalm_topology_attributes(root)
    nodes = sort!(MultiScaleTreeGraph.traverse(root, identity); by=node_id)
    return map(nodes) do node
        attrs = MultiScaleTreeGraph.node_attributes(node)
        names = sort!(filter(!=(:geometry), collect(keys(attrs))); by=string)
        Dict{String,Any}(
            "id" => Int(node_id(node)),
            "parent_id" => isnothing(parent(node)) ? 0 : Int(node_id(parent(node))),
            "symbol" => string(symbol(node)),
            "link" => string(MultiScaleTreeGraph.link(node)),
            "index" => Int(MultiScaleTreeGraph.index(node)),
            "scale" => Int(MultiScaleTreeGraph.scale(node)),
            "attributes" => Dict(string(name) => vpalm_canonical(attrs[name]) for name in names),
        )
    end
end

function vpalm_capture(root, rng)
    before_rng = vpalm_serialize_hex(copy(rng))
    topology = vpalm_topology_attributes(root)
    # Scene preparation assigns source-instance metadata; keep it on a detached
    # copy so neither later signatures nor the biological tree inherit it.
    scene = PlantGeom.prepare_scene(deepcopy(root); compute_area=false, compute_barycenter=false)
    mesh = scene.merged_mesh
    points = collect(GeometryBasics.coordinates(mesh))
    faces = collect(GeometryBasics.faces(mesh))
    owners = Int.(scene.face2node)
    @test !isempty(points)
    @test !isempty(faces)
    @test length(owners) == length(faces)
    @test all(point -> all(isfinite, point), points)
    @test before_rng == vpalm_serialize_hex(copy(rng))
    # Raw ordered buffers: no rounding, sorted-triangle equivalence or tolerance.
    actual = Dict{String,Any}(
        "topology_and_attributes" => topology,
        "points_type" => string(eltype(points)),
        "point_bits" => [[bitstring(Float64(x)) for x in point] for point in points],
        "faces" => [[Int(face[i]) for i in 1:length(face)] for face in faces],
        "face_owners" => owners,
        "geometry_owners" => sort!(Int.(collect(keys(scene.nodes)))),
        "rng_serialized_hex" => before_rng,
        "mesh_coordinates_unit" => "m",
    )
    return Dict{String,Any}(
        "actual" => actual,
        "sha256" => vpalm_digest(actual),
        "node_count" => length(topology),
        "vertex_count" => length(points),
        "face_count" => length(faces),
    )
end

function vpalm_dynamic_signature()
    parameters = VPalm.default_parameters(type="dynamic")
    parameters["petiole_nb_segments"] = 3
    parameters["rachis_nb_segments"] = 5
    parameters["biomechanical_model"]["nb_sections"] = 5
    parameters["leaflets_nb_min"] = 4
    parameters["leaflets_nb_max"] = 4
    rng = Random.MersenneTwister(20261022)
    plant = Node(1, NodeMTG(:/, :Plant, 1, 1))
    stem = Node(2, plant, NodeMTG(:+, :Stem, 1, 2))
    stem.stem_diameter = 0.20u"m"
    stem.stem_bending = 0.0u"°"
    phytomer = Node(3, stem, NodeMTG(:/, :Phytomer, 1, 3))
    internode = Node(4, phytomer, NodeMTG(:/, :Internode, 1, 4))
    internode.rank = 1
    internode.XEuler = 15.0u"°"
    internode.Orthotropy = 2.0u"°"
    internode.width = 0.20u"m"
    internode.length = 0.25u"m"
    leaf = Node(5, internode, NodeMTG(:+, :Leaf, 1, 4), Dict{Symbol,Any}())
    leaf.is_alive = true
    VPalm.leaf(Ref(6), 1, VPalm.first_visible_leaf_rank(parameters), 2.0u"kg", 3.0u"m", leaf, parameters; rng=rng)
    reference_cylinder = PlantGeom.RefMesh("upstream-validation-cylinder", GeometryBasics.mesh(VPalm.cylinder()))
    result = Dict{String,Any}()
    ids = sort!(Int.(node_id.(MultiScaleTreeGraph.traverse(plant, identity))))
    for (rank, rachis_length) in ((2, 3.0u"m"), (3, 3.3u"m"), (4, 3.6u"m"))
        vpalm_budget!("dynamic rank $rank")
        leaf.rank = rank
        leaf.rachis_length = rachis_length
        VPalm.update_leaf!(leaf, 2.0u"kg", parameters; rng=rng)
        @test sort!(Int.(node_id.(MultiScaleTreeGraph.traverse(plant, identity)))) == ids
        before_rng = vpalm_serialize_hex(copy(rng))
        VPalm.add_geometry!(plant, reference_cylinder)
        @test before_rng == vpalm_serialize_hex(copy(rng))
        @test leaf.leaflets_fully_unfolded
        result["rank_$rank"] = vpalm_capture(plant, rng)
    end
    return result
end

const VPALM_TEST_FILES = [
    "test-vpalm-check_units.jl",
    "test-vpalm-mesh-merge.jl",
    "test-vpalm-bend.jl",
    "test-vpalm-geometry-events.jl",
]
function vpalm_source_files()
    paths = String[abspath(@__FILE__), Base.active_project()]
    for package in (XPalm, PlantGeom, MultiScaleTreeGraph, PlantSimEngine, PlantMeteo)
        root = dirname(dirname(pathof(package)))
        isfile(joinpath(root, "Project.toml")) && push!(paths, joinpath(root, "Project.toml"))
        for (dir, _, files) in walkdir(joinpath(root, "src"))
            for file in files
                endswith(file, ".jl") && push!(paths, joinpath(dir, file))
            end
        end
    end
    append!(paths, joinpath.(Ref(dirtest), VPALM_TEST_FILES))
    append!(paths, [
        joinpath(dirtest, "references", "vpalm-parameter_file.yml"),
        joinpath(dirtest, "references", "vpalm-parameter_file_dynamic.yml"),
        joinpath(dirtest, "references", "6_EW01.22_17_kanan_unbent.csv"),
        joinpath(dirtest, "references", "6_EW01.22_17_kanan_unbent_bend.csv"),
        joinpath(dirtest, "references", "6_EW01.22_17_kanan.txt"),
        joinpath(VPALM_XPALM_ROOT, "0-data", "meteo.csv"),
    ])
    env_manifest = joinpath(dirname(Base.active_project()), "Manifest.toml")
    isfile(env_manifest) && push!(paths, env_manifest)
    sort!(unique(paths))
end
vpalm_source_hashes(paths) = Dict(path => bytes2hex(SHA.sha256(read(path))) for path in paths)
const VPALM_SOURCE_PATHS = vpalm_source_files()
const VPALM_SOURCE_BEFORE = vpalm_source_hashes(VPALM_SOURCE_PATHS)
const VPALM_METADATA = Dict{String,Any}(
    "status" => "running",
    "julia_version" => string(VERSION),
    "active_project" => Base.active_project(),
    "julia_threads" => Threads.nthreads(),
    "soft_budget_seconds" => VPALM_SOFT_SECONDS,
    "external_hard_budget_seconds" => 300,
    "loaded_packages" => Dict(string(nameof(package)) => Dict(
        "path" => pathof(package), "version" => string(Base.pkgversion(package)),
    ) for package in (XPalm, PlantGeom, MultiScaleTreeGraph, PlantSimEngine, PlantMeteo)),
    "source_sha256_before" => VPALM_SOURCE_BEFORE,
    "phases" => Any[],
    "scope" => "Headless focused contracts and exact small static/dynamic buffers; no renderer or complete VPalm qualification",
)
vpalm_write_toml(joinpath(VPALM_OUT, "vpalm-metadata.toml"), VPALM_METADATA)
const VPALM_SIGNATURES = Dict{String,Any}()

try
    results = @testset "PERF-3 upstream VPalm bounded validation" begin
        for file in VPALM_TEST_FILES
            vpalm_budget!(file)
            @info "VPalm validation phase" file elapsed=vpalm_elapsed()
            phase_started = time_ns()
            cd(dirtest) do
                include(joinpath(dirtest, file))
            end
            push!(VPALM_METADATA["phases"], Dict("name" => file, "seconds" => (time_ns() - phase_started) / 1e9))
            VPALM_METADATA["elapsed_seconds"] = vpalm_elapsed()
            vpalm_write_toml(joinpath(VPALM_OUT, "vpalm-metadata.toml"), VPALM_METADATA)
        end
        vpalm_budget!("small static signature")
        static_parameters = _mesh_guard_small_mockup_parameters(vpalm_parameters)
        static_rng = Random.MersenneTwister(20261022)
        static_mockup = VPalm.build_mockup(static_parameters; merge_scale=:none, rng=static_rng)
        VPALM_SIGNATURES["static_seeded"] = vpalm_capture(static_mockup, static_rng)
        VPALM_SIGNATURES["dynamic"] = vpalm_dynamic_signature()
        @test VPALM_SIGNATURES["dynamic"]["rank_2"]["sha256"] != VPALM_SIGNATURES["dynamic"]["rank_3"]["sha256"]
        @test VPALM_SIGNATURES["dynamic"]["rank_3"]["sha256"] != VPALM_SIGNATURES["dynamic"]["rank_4"]["sha256"]
        @test VPALM_SOURCE_BEFORE == vpalm_source_hashes(VPALM_SOURCE_PATHS)
    end
    VPALM_METADATA["test_counts"] = repr(Test.get_test_counts(results))
    vpalm_write_toml(joinpath(VPALM_OUT, "vpalm-signatures.toml"), VPALM_SIGNATURES)
    open(joinpath(VPALM_OUT, "vpalm-signatures.jls"), "w") do io
        Serialization.serialize(io, VPALM_SIGNATURES)
    end
    VPALM_METADATA["signatures_sha256"] = vpalm_digest(VPALM_SIGNATURES)
    VPALM_METADATA["status"] = "passed"
catch error
    VPALM_METADATA["status"] = "failed"
    VPALM_METADATA["error"] = sprint(showerror, error, catch_backtrace())
    rethrow()
finally
    VPALM_METADATA["elapsed_seconds"] = vpalm_elapsed()
    VPALM_METADATA["source_sha256_after"] = vpalm_source_hashes(VPALM_SOURCE_PATHS)
    VPALM_METADATA["source_unchanged"] = VPALM_METADATA["source_sha256_after"] == VPALM_SOURCE_BEFORE
    vpalm_write_toml(joinpath(VPALM_OUT, "vpalm-metadata.toml"), VPALM_METADATA)
end
