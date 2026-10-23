"""Bounded native C++/Julia geometry diagnostics; execute Julia through Kaimon.

Architecture uses the independently captured shared-draw stage-two replay.
Geometry is conditional on native effective random inputs, not on an assertion
that the C++ MT substreams and Julia's RNG produce the same raw sequence.
"""
module AMAPSimGeometryParity

using AMAPSim, Random, SHA, Serialization, TOML, LinearAlgebra
import MultiScaleTreeGraph as MTG
import PlantGeom

export compare_rows, load_reference, replay_snapshot, qualify_profile, render_pair

sha(path) = bytes2hex(sha256(read(path)))
key(row) = (Int(row["axis_id"]), Int(row["axis_internode_index_zero_based"]))
path(row) = "axis[$(key(row)[1])]/internode[$(key(row)[2])]"

function point(row, name)
    value = get(row, name, nothing)
    value === nothing && return nothing
    value isa AbstractVector && length(value) == 3 &&
        all(x -> x isa Real && isfinite(x), value) ||
        throw(ArgumentError("$(path(row)).$name must have three finite coordinates"))
    return Float64.(value)
end

function checked_rows(rows)
    result = Dict{Tuple{Int,Int},Any}()
    for row in rows
        k = key(row)
        k[1] >= 1 && k[2] >= 0 || throw(ArgumentError("invalid anatomical organ key"))
        haskey(result, k) && throw(ArgumentError("duplicate anatomical organ key $k"))
        for name in ("base", "tip", "frame_main", "frame_secondary", "frame_normal")
            point(row, name)
        end
        for name in ("length", "diameter_bottom", "diameter_top")
            haskey(row, name) || continue
            value = row[name]
            value isa Real && isfinite(value) && value >= 0 ||
                throw(ArgumentError("$(path(row)).$name must be finite and nonnegative"))
        end
        result[k] = row
    end
    return result
end

function bounds(rows)
    points = [point(row, name) for row in rows for name in ("base", "tip")
              if point(row, name) !== nothing]
    isempty(points) && return Dict{String,Any}("available" => false)
    return Dict{String,Any}("available" => true,
        "minimum" => [minimum(p[i] for p in points) for i in 1:3],
        "maximum" => [maximum(p[i] for p in points) for i in 1:3])
end

function numeric_difference(actual, expected, name; atol, rtol)
    left, right = actual[name], expected[name]
    a = left isa AbstractVector ? Float64.(left) : [Float64(left)]
    b = right isa AbstractVector ? Float64.(right) : [Float64(right)]
    residual = a .- b
    return Dict{String,Any}("path" => path(actual) * ".$name", "actual" => left,
        "expected" => right, "maximum_absolute_error" => maximum(abs, residual),
        "euclidean_error" => norm(residual), "exact" => isequal(a, b),
        "within_declared_threshold" => all(abs.(residual) .<= atol .+ rtol .* abs.(b)))
end

"""Compare declared observables separately; thresholds never hide missing organs.

Thresholds only classify the reported residuals. They do not round, align,
rescale, discard organs or establish a general scientific acceptance tolerance.
The defaults are explicit diagnostics for historical Float32 versus Float64
coordinates; every residual and its native-unit maximum remains available.
"""
function compare_rows(actual_rows, native_rows; coordinate_atol=1e-6,
    coordinate_rtol=1e-6, frame_atol=1e-6, frame_rtol=1e-6,
    dimension_atol=1e-6, dimension_rtol=1e-6)
    all(x -> x isa Real && isfinite(x) && x >= 0,
        (coordinate_atol, coordinate_rtol, frame_atol, frame_rtol,
         dimension_atol, dimension_rtol)) || throw(ArgumentError("invalid diagnostic threshold"))
    actual, native = checked_rows(actual_rows), checked_rows(native_rows)
    missing_organs = sort!(collect(setdiff(keys(native), keys(actual))))
    extra_organs = sort!(collect(setdiff(keys(actual), keys(native))))
    common = sort!(collect(intersect(keys(actual), keys(native))))
    absent_geometry = String[]
    coordinates, frames, dimensions = (Dict{String,Any}[] for _ in 1:3)
    unavailable = String[]
    for k in common
        a, b = actual[k], native[k]
        if any(name -> point(a, name) === nothing || point(b, name) === nothing, ("base", "tip"))
            push!(absent_geometry, path(a))
        else
            for name in ("base", "tip")
                push!(coordinates, numeric_difference(a, b, name;
                    atol=coordinate_atol, rtol=coordinate_rtol))
            end
        end
        for (names, output, atol, rtol) in (
            (("frame_main", "frame_secondary", "frame_normal"), frames, frame_atol, frame_rtol),
            (("length", "diameter_bottom", "diameter_top"), dimensions, dimension_atol, dimension_rtol))
            for name in names
                if haskey(a, name) && haskey(b, name)
                    push!(output, numeric_difference(a, b, name; atol, rtol))
                else
                    push!(unavailable, path(a) * ".$name")
                end
            end
        end
    end
    summarize(rows) = Dict{String,Any}(
        "compared_observations" => length(rows),
        "exact_observations" => count(row -> row["exact"], rows),
        "outside_threshold_count" => count(row -> !row["within_declared_threshold"], rows),
        "maximum_absolute_error" => isempty(rows) ? 0.0 : maximum(row["maximum_absolute_error"] for row in rows),
        "first_outside_threshold" => something(findfirst(row -> !row["within_declared_threshold"], rows), 0))
    coverage_complete = isempty(missing_organs) && isempty(extra_organs) && isempty(absent_geometry)
    a_bounds, b_bounds = bounds(actual_rows), bounds(native_rows)
    envelope = Dict{String,Any}("kind" => "centerline_endpoints_without_radii",
        "actual" => a_bounds, "native" => b_bounds)
    if a_bounds["available"] && b_bounds["available"]
        envelope["minimum_residual"] = a_bounds["minimum"] .- b_bounds["minimum"]
        envelope["maximum_residual"] = a_bounds["maximum"] .- b_bounds["maximum"]
    end
    mesh_available = !isempty(native_rows) && all(row -> haskey(row, "face_count") && haskey(row, "vertex_count"), native_rows)
    return Dict{String,Any}("schema_version" => 1, "global_parity_claim" => false,
        "coverage" => Dict("native_organs" => length(native), "actual_organs" => length(actual),
            "matched_organs" => length(common), "complete" => coverage_complete,
            "missing_organs" => ["axis[$(k[1])]/internode[$(k[2])]" for k in missing_organs],
            "extra_organs" => ["axis[$(k[1])]/internode[$(k[2])]" for k in extra_organs],
            "organs_with_unavailable_geometry" => absent_geometry),
        "thresholds" => Dict("coordinate_atol" => Float64(coordinate_atol),
            "coordinate_rtol" => Float64(coordinate_rtol), "frame_atol" => Float64(frame_atol),
            "frame_rtol" => Float64(frame_rtol), "dimension_atol" => Float64(dimension_atol),
            "dimension_rtol" => Float64(dimension_rtol),
            "interpretation" => "diagnostic labels only; no fitting/rescaling/rounding; missing coverage always explicit"),
        "coordinates" => summarize(coordinates), "frames" => summarize(frames),
        "dimensions" => summarize(dimensions), "coordinate_observations" => coordinates,
        "frame_observations" => frames, "dimension_observations" => dimensions,
        "unavailable_observations" => unavailable, "centerline_envelope" => envelope,
        "tessellation" => Dict("native_counts_available" => mesh_available,
            "status" => mesh_available ? "counts_available_not_mesh_identity" : "not_compared_native_mesh_not_exported",
            "criterion" => "endpoints and analytic cones do not establish tessellation equality"))
end

"""Read native observations and verify any supplied neighbouring artifact pins."""
function load_reference(file)
    document = TOML.parsefile(file)
    document["schema_version"] == 1 || throw(ArgumentError("unsupported native geometry schema"))
    startswith(document["expected_data_origin"], "native_cpp") ||
        throw(ArgumentError("geometry reference is not declared native C++ output"))
    document["profile"] in ("rauh", "merisier") || throw(ArgumentError("unsupported native profile"))
    checked_rows(document["organs"])
    all(row -> point(row, "base") !== nothing && point(row, "tip") !== nothing,
        document["organs"]) || throw(ArgumentError("native geometry export lacks endpoint observations"))
    artifacts = get(document, "artifacts", [])
    for artifact in (artifacts isa AbstractDict ? values(artifacts) : artifacts)
        relative = artifact["path"]
        !isabspath(relative) && all(part -> part != "..", splitpath(relative)) ||
            throw(ArgumentError("reference artifact leaves its fixture directory"))
        sha(joinpath(dirname(file), relative)) == artifact["sha256"] ||
            throw(ArgumentError("native geometry artifact hash differs: $relative"))
    end
    index_file = joinpath(dirname(file), "index.toml")
    if isfile(index_file)
        index = TOML.parsefile(index_file)
        index["profile"] == document["profile"] && index["stage"] == 2 &&
            index["source_architecture_prefix_byteidentical"] === true &&
            index["repeated_capture_byteidentical"] === true ||
            throw(ArgumentError("native geometry fixture qualification differs"))
        for (table, root) in (("artifacts", dirname(file)), ("tools", pkgdir(AMAPSim)))
            for record in index[table]
                relative = record["path"]
                !isabspath(relative) && all(part -> part != "..", splitpath(relative)) ||
                    throw(ArgumentError("native index path leaves its declared root"))
                sha(joinpath(root, relative)) == record["sha256"] ||
                    throw(ArgumentError("native indexed $table hash differs: $relative"))
            end
        end
    end
    return document
end

function _checked_lp23_rows()
    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", "rauh_lp23_zero_replay")
    sha(joinpath(root, "index.toml")) == "636f1d9de9d1d1a7e14ba0d126f439a8741d2ee30ede8f85ba0e659c14201a66" ||
        throw(ArgumentError("Rauh LP2/LP3 index differs"))
    index = TOML.parsefile(joinpath(root, "index.toml"))
    for (table, base) in (("artifacts", root), ("dependencies", pkgdir(AMAPSim)), ("tools", pkgdir(AMAPSim)))
        for record in values(index[table])
            sha(joinpath(base, record["path"])) == record["sha256"] ||
                throw(ArgumentError("Rauh LP2/LP3 dependency differs"))
        end
    end
    return TOML.parsefile(joinpath(root, "zero-draws.toml"))["zero_draws"]
end

function _replay_loaded(profile)
    helpers = getfield(@__MODULE__, :AMAPSimMerisierStage2StateReplay)
    state, replay, final = helpers.StateReplay, helpers.Replay, helpers.Final
    fixture = profile === :rauh ? "rauh_stage2_extended_profile_replay/rauh_stage2" :
        "categorical_profile_replay/merisier_stage2"
    root = joinpath(pkgdir(AMAPSim), "test", "fixtures", fixture)
    expected = TOML.parsefile(joinpath(root, "expected.toml"))
    native = profile === :rauh ? nothing : helpers.load_reference()
    zero_rows = profile === :rauh ? _checked_lp23_rows() : native.rows
    final_expected = profile === :rauh ? final.load_reference() : native.final_state
    final_check = final.finalizer(final_expected)
    captured = Ref{Any}(nothing)
    function collect_final(model, topology, rng, reference)
        checked = final_check(model, topology, rng, reference)
        captured[] = (model=model, topology=topology, rng=rng)
        return checked
    end
    observer = state.ZeroDrawObserver(zero_rows; compare_lp23=true, finalizer=collect_final)
    report = replay.replay_residence_profile(joinpath(root, "input.fpa"),
        joinpath(root, "uniforms.txt"), expected; stage=2, seed=1,
        allow_axillary=true, allow_rauh=profile === :rauh,
        allow_interpolated=profile === :merisier, allow_categorical=profile === :merisier,
        max_uniforms=profile === :rauh ? 512 : 256, max_events=512, state_observer=observer)
    report["requested_stage_completed"] === true && captured[] !== nothing ||
        error("architecture replay stopped before the bounded native state: $(get(report, "stop_kind", "unknown"))")
    value = captured[]
    scene = deepcopy(value.topology.scene)
    return (scene=scene, axis_ordinals=copy(value.rng.axis_ordinals),
        # Keep the callback-bearing replay RNG opaque to downstream geometry
        # inference; it closes over the completed architecture observer graph.
        architecture_rng=Ref{Any}(value.rng),
        parameters=AMAPSim.read_parameters(joinpath(root, "input.fpa")),
        replay_report=report, fpa=joinpath(root, "input.fpa"),
        input_sha256=sha(joinpath(root, "input.fpa")),
        architecture_uniforms_sha256=sha(joinpath(root, "uniforms.txt")))
end

"""Replay one existing native architecture tape and retain a detached snapshot."""
function replay_snapshot(profile::Symbol)
    profile in (:rauh, :merisier) || throw(ArgumentError("unsupported profile"))
    if !isdefined(@__MODULE__, :AMAPSimMerisierStage2StateReplay)
        include(joinpath(@__DIR__, "merisier_stage2_state_replay.jl"))
    end
    return Base.invokelatest(_replay_loaded, profile)
end

function _set_native_geometry_inputs!(snapshot, native)
    axes = Dict(snapshot.axis_ordinals[Int(MTG.node_id(node))] => node
        for node in MTG.traverse(snapshot.scene, identity) if MTG.symbol(node) === :Axis)
    seen = Set{Int}()
    for record in native["axis_random_draws"]
        id, draw = Int(record["axis_id"]), record["value"]
        id in seen && throw(ArgumentError("duplicate native effective axis draw"))
        push!(seen, id)
        haskey(axes, id) || throw(ArgumentError("native effective draw has no Julia axis $id"))
        draw isa Real && isfinite(draw) && 0 <= draw <= 1 || throw(ArgumentError("invalid native effective draw"))
        axes[id][:GeometryRandomDraw] = Float64(draw)
    end
    deviation_count = 0
    for node in MTG.traverse(snapshot.scene, identity)
        records = AMAPSim._bearer_deviation_records(node)
        isempty(records) && continue
        haskey(native, "bearer_deviation_random_draw") ||
            throw(ArgumentError("native virtual-axis effective draw is required"))
        draw = native["bearer_deviation_random_draw"]
        draw isa Real && isfinite(draw) && 0 <= draw <= 1 || throw(ArgumentError("invalid native virtual-axis draw"))
        for record in records
            record.random_draw = Float64(draw)
            deviation_count += 1
        end
        AMAPSim._sync_bearer_deviation_records!(node, records)
    end
    return Dict("axis_effective_values" => length(seen), "bearer_deviation_records" => deviation_count)
end

"""Observe the final default tube frame, removing positive dimensional scales.

C++ Matrix4 stores (secondary, normal, main) in columns (1, 2, 3), whereas
PlantGeom's local +X tube frame stores (main, secondary, normal). Therefore the
world images of local eX/eY/eZ correspond directly to the named observations.
Insertion-frame attributes are deliberately not used: they precede bending.
A zero-dimensional column has no observable direction and remains unavailable.
"""
function _world_frame_from_transform(transform)
    origin = Float64.(collect(transform([0.0, 0.0, 0.0])))
    length(origin) == 3 && all(isfinite, origin) || error("invalid final geometry origin")
    frame = Dict{String,Vector{Float64}}()
    for (index, name) in enumerate(("frame_main", "frame_secondary", "frame_normal"))
        basis = zeros(3)
        basis[index] = 1.0
        direction = Float64.(collect(transform(basis))) .- origin
        length(direction) == 3 && all(isfinite, direction) || error("invalid final geometry basis")
        scale = norm(direction)
        iszero(scale) && continue
        frame[name] = direction ./ scale
    end
    return frame
end

function _julia_rows(snapshot)
    by_id = Dict(MTG.node_id(node) => node for node in MTG.traverse(snapshot.scene, identity))
    rows = Dict{String,Any}[]
    for row in AMAPSim.geometry_table(snapshot.scene; include_inactive=true, require_geometry=false)
        row.organ_symbol === :Internode || continue
        row.axis_internode_index === nothing && error("internode lacks its actual axis rank")
        actual = Dict{String,Any}("axis_id" => snapshot.axis_ordinals[Int(row.axis_id)],
            "axis_internode_index_zero_based" => Int(row.axis_internode_index) - 1,
            "julia_node_id" => Int(row.organ_id), "geometry_available" => !ismissing(row.base_x))
        if !ismissing(row.base_x)
            actual["base"] = [row.base_x, row.base_y, row.base_z]
            actual["tip"] = [row.tip_x, row.tip_y, row.tip_z]
            node = by_id[Int(row.organ_id)]
            merge!(actual, _world_frame_from_transform(node[:geometry].transformation))
            mesh = PlantGeom.refmesh_to_mesh(node)
            vertices = PlantGeom.GeometryBasics.coordinates(mesh)
            actual["vertex_count"] = length(vertices)
            actual["face_count"] = length(PlantGeom.GeometryBasics.faces(mesh))
            actual["mesh_minimum"] = [minimum(p[i] for p in vertices) for i in 1:3]
            actual["mesh_maximum"] = [maximum(p[i] for p in vertices) for i in 1:3]
        end
        for (name, value) in (("length", row.model_length), ("diameter_top", row.top_width),
            ("diameter_bottom", row.base_width))
            value === nothing || (actual[name] = Float64(value))
        end
        push!(rows, actual)
    end
    sort!(rows; by=key)
    return rows
end

function _serialized_rng_state(@nospecialize(rng))
    io = IOBuffer()
    Base.invokelatest(Serialization.serialize, io, rng)
    return take!(io)
end

"""Compare native endpoints after sharing only explicitly observed geometry inputs."""
function qualify_profile(reference_file, output_dir; snapshot=nothing, kwargs...)
    native = load_reference(reference_file)
    profile = Symbol(native["profile"])
    snapshot === nothing && (snapshot = replay_snapshot(profile))
    native["input_sha256"] == snapshot.input_sha256 || error("native parameter file differs")
    native["architecture_uniform_tape_sha256"] == snapshot.architecture_uniforms_sha256 ||
        error("native architecture tape differs")
    provenance = native["provenance"]
    provenance["architecture_prefix_byteidentical"] === true &&
        provenance["geometry_equations_changed"] === false &&
        provenance["geometry_effective_inputs_imposed"] === false ||
        error("native geometry producer changed its independent scientific contract")
    inputs = _set_native_geometry_inputs!(snapshot, native)
    rng = Xoshiro(0)
    before = IOBuffer(); Serialization.serialize(before, rng); before_bytes = take!(before)
    architecture_before_bytes = Base.invokelatest(
        _serialized_rng_state, snapshot.architecture_rng[])
    AMAPSim.build_geometry!(snapshot.scene; parameters=snapshot.parameters, rng,
        internode_sides=8, cap_ends=false)
    architecture_after_bytes = Base.invokelatest(
        _serialized_rng_state, snapshot.architecture_rng[])
    architecture_before_bytes == architecture_after_bytes ||
        error("detached geometry reconstruction mutated complete architecture RNG state")
    after = IOBuffer(); Serialization.serialize(after, rng); after_bytes = take!(after)
    actual = _julia_rows(snapshot)
    comparison = compare_rows(actual, native["organs"]; kwargs...)
    comparison["profile"] = native["profile"]
    comparison["requested_stage"] = 2
    comparison["frame_observation_contract"] = "normalized final tube geometry eX/eY/eZ world directions = main/secondary/normal; excludes pre-bending insertion attributes"
    comparison["geometry_scope"] = "native GeomElemCone observations versus Julia Internode owners; other native geometry kinds are unobserved"
    comparison["global_organ_coverage_claim"] = false
    comparison["reference_file"] = abspath(reference_file)
    comparison["reference_sha256"] = sha(reference_file)
    comparison["input_sha256"] = snapshot.input_sha256
    comparison["architecture_uniforms_sha256"] = snapshot.architecture_uniforms_sha256
    comparison["architecture_rng_observation"] = Dict(
        "kind" => "complete_actual_replay_rng_serialization_without_copy_callback",
        "unchanged" => true,
        "before_hex" => bytes2hex(architecture_before_bytes),
        "after_hex" => bytes2hex(architecture_after_bytes),
        "before_sha256" => bytes2hex(sha256(architecture_before_bytes)),
        "after_sha256" => bytes2hex(sha256(architecture_after_bytes)),
        "serialized_bytes" => length(architecture_before_bytes))
    comparison["native_geometry_provenance"] = provenance
    comparison["geometry_random_contract"] = Dict(
        "kind" => "conditional_on_native_effective_inputs",
        "inputs" => inputs, "global_raw_rng_parity_claim" => false,
        "julia_fallback_rng_unchanged" => before_bytes == after_bytes,
        "julia_fallback_rng_before_hex" => bytes2hex(before_bytes),
        "julia_fallback_rng_after_hex" => bytes2hex(after_bytes),
        "interpretation" => "native MT substream receipts remain distinct; unprescribed Julia draws are visible through fallback RNG state")
    comparison["architecture_replay"] = snapshot.replay_report
    comparison["actual_organs"] = actual
    comparison["native_organs"] = native["organs"]
    mkpath(output_dir)
    output = joinpath(output_dir, string(profile) * "-comparison.toml")
    ispath(output) && error("comparison output already exists")
    open(output, "w") do io
        TOML.print(io, _compact_report(comparison); sorted=true)
    end
    return comparison
end

function _compact_report(comparison; sample_limit=12)
    excluded = Set(("coordinate_observations", "frame_observations",
        "dimension_observations", "architecture_replay"))
    output = Dict{String,Any}(name => value for (name, value) in comparison if name ∉ excluded)
    # The complete replay RNG includes callbacks and their model graph. Keep
    # its full bytes in the returned object for bounded process receipts, while
    # retaining hashes/counts in the portable report rather than a large dump.
    if haskey(output, "architecture_rng_observation")
        output["architecture_rng_observation"] = Dict(name => value
            for (name, value) in output["architecture_rng_observation"]
            if name ∉ ("before_hex", "after_hex"))
    end
    for (name, summary_name) in (("coordinate_observations", "coordinates"),
        ("frame_observations", "frames"), ("dimension_observations", "dimensions"))
        observations = comparison[name]
        ranked = sort(observations; by=row -> row["maximum_absolute_error"], rev=true)
        samples = ranked[1:min(sample_limit, length(ranked))]
        output[name * "_samples"] = samples
        output[name * "_omitted_count"] = length(observations) - length(samples)
        first_index = comparison[summary_name]["first_outside_threshold"]
        if first_index > 0
            output[name * "_first_outside_threshold"] = observations[first_index]
        end
    end
    replay = comparison["architecture_replay"]
    output["architecture_replay_summary"] = Dict{String,Any}(name => value
        for (name, value) in replay if value isa Union{AbstractString,Real})
    output["residual_storage"] = "all residuals computed; report keeps worst samples and first divergence; complete organ rows permit exact recomputation"
    return output
end

function _render_pair(comparison, output)
    native, actual = comparison["native_organs"], comparison["actual_organs"]
    combined = bounds(vcat(native, actual))
    combined["available"] || error("no coordinates to render")
    lo, hi = combined["minimum"], combined["maximum"]
    pad = max(maximum(hi .- lo) * 0.04, 1e-6)
    fig = GLMakie.Figure(; size=(1400, 760), backgroundcolor=:white)
    GLMakie.Label(fig[1, 1:2], uppercasefirst(comparison["profile"]) *
        " — native C++ / Julia centerlines, stage 2"; fontsize=23)
    for (column, title, rows, color) in ((1, "Native C++", native, :steelblue),
        (2, "Julia", actual, :forestgreen))
        axis = GLMakie.Axis3(fig[2, column]; title=title * " ($(length(rows)) organs)",
            xlabel="x (native units)", ylabel="y (native units)", zlabel="z (native units)",
            aspect=:data, azimuth=1.1, elevation=0.38)
        GLMakie.limits!(axis, lo[1]-pad, hi[1]+pad, lo[2]-pad, hi[2]+pad, lo[3]-pad, hi[3]+pad)
        segments = GLMakie.Point3f[]
        for row in rows
            a, b = point(row, "base"), point(row, "tip")
            (a === nothing || b === nothing) && continue
            push!(segments, GLMakie.Point3f(a...), GLMakie.Point3f(b...))
        end
        GLMakie.linesegments!(axis, segments; color, linewidth=1.3)
    end
    GLMakie.Label(fig[3, 1:2], "Identical limits and camera; no fit, rescaling or coordinate alignment. " *
        "Centerlines only: native tessellation and organ radii are not rendered."; fontsize=13)
    GLMakie.save(output, fig)
    return abspath(output)
end

"""Save paired canonical 3D centerlines; call on Kaimon's main thread for GLMakie."""
function render_pair(comparison, output)
    ispath(output) && error("figure output already exists")
    if !isdefined(@__MODULE__, :GLMakie)
        @eval import GLMakie
    end
    return Base.invokelatest(_render_pair, comparison, output)
end

end # module
