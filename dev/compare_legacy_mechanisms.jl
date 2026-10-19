module AMAPSimMechanismObservations

using AMAPSim
import MultiScaleTreeGraph
using SHA
using TOML

const SCHEMA_VERSION = 1
const EVENT_FIELDS = (
    :time, :growth_unit_index, :cycle_index, :growth_unit_test_index,
    :completed_growth_unit_test_count, :axis_test_count,
    :zone_kind, :realized, :survived, :bud_died, :growth_unit_ended,
    :cycle_ended, :axis_ended, :mortality_position, :mortality_death_position,
    :cycle_tail_test_count, :cycle_tail_survival_test_count,
    :immediate_branch_count, :delayed_branch_count, :cycle_delayed_branch_count,
    :traumatic_branch_count, :dormancy_phase, :dormancy_growth_unit_delay,
    :dormancy_test_delay, :dormancy_test_delay_remaining, :dormancy_ages,
    :reference_age_before, :reference_age_after, :next_dormancy_time,
    :next_dormancy_process, :pruning_event, :pruning_action, :pruning_process,
    :pruning_time, :next_pruning_time, :pruning_reference_age,
    :pruning_coefficient, :total_pruning_probability,
    :pruning_cancelled_event_count, :immediate_branching_limit,
)
const CPP_ONLY_EVENT_FIELDS = (
    "priority", "growth_unit_index_zero_based", "cycle_index_zero_based",
    "growth_unit_test_index_zero_based", "next_time",
    "realized_before", "realized_after", "death_before", "death_after_growth",
    "end_unit_before", "end_unit_after_growth", "pruning_mode_before",
)
const BRANCH_KINDS = (:immediate, :delayed, :cycle_delayed, :traumatic)

function _record_value!(record, name, value)
    if ismissing(value)
        push!(record["unavailable_fields"], name)
    elseif value === nothing
        push!(record["not_applicable_fields"], name)
    else
        record[name] = value isa Symbol ? string(value) : value
    end
end

_new_record() = Dict{String,Any}(
    "unavailable_fields" => String[], "not_applicable_fields" => String[],
)

function _finish!(record)
    sort!(unique!(record["unavailable_fields"]))
    sort!(unique!(record["not_applicable_fields"]))
    return record
end

function _semantic_events(result)
    node_id = MultiScaleTreeGraph.node_id
    axis_by_bud = Dict(Int(node_id(result.topology.bud)) => 1)
    parent_by_axis = Dict(1 => 0)
    final_axes = Dict(
        node_id(node) => node for node in MultiScaleTreeGraph.traverse(result.topology.scene, identity)
        if MultiScaleTreeGraph.symbol(node) == :Axis
    )
    next_axis = 1
    events = Dict{String,Any}[]
    branches = Dict{String,Any}[]
    for (event_index, row) in enumerate(AMAPSim.event_table(result.model))
        event = _new_record()
        event["record_kind"] = "bud_event"
        event["event_index"] = event_index
        actor = get(axis_by_bud, Int(row.bud_id), missing)
        _record_value!(event, "axis_id", actor)
        _record_value!(event, "parent_axis_id", ismissing(actor) ? missing : get(parent_by_axis, actor, missing))
        for field in EVENT_FIELDS
            _record_value!(event, string(field), hasproperty(row, field) ? getproperty(row, field) : missing)
        end
        append!(event["unavailable_fields"], CPP_ONLY_EVENT_FIELDS)
        push!(events, _finish!(event))

        created = NamedTuple[]
        for kind in BRANCH_KINDS
            axes_field = Symbol(kind, "_branch_axis_ids")
            buds_field = Symbol(kind, "_branch_bud_ids")
            hasproperty(row, axes_field) && hasproperty(row, buds_field) || continue
            axes, buds = getproperty(row, axes_field), getproperty(row, buds_field)
            (ismissing(axes) || ismissing(buds)) && continue
            length(axes) == length(buds) || error("branch axis/bud observation lengths disagree")
            for (axis, bud) in zip(axes, buds)
                push!(created, (; raw_axis=Int(axis), raw_bud=Int(bud), kind))
            end
        end
        # Allocation order within one event supplies local creation ordinals;
        # raw MTG IDs are used only internally and never become comparison data.
        sort!(created; by=record -> record.raw_axis)
        for child in created
            next_axis += 1
            axis_by_bud[child.raw_bud] = next_axis
            ismissing(actor) || (parent_by_axis[next_axis] = actor)
            branch = _new_record()
            merge!(branch, Dict{String,Any}(
                "record_kind" => "branch_created", "event_index" => event_index,
                "time" => row.time, "axis_id" => next_axis,
                "mechanism_group" => string(child.kind),
            ))
            _record_value!(branch, "parent_axis_id", actor)
            axis = get(final_axes, child.raw_axis, nothing)
            attributes = axis === nothing ? Dict{Symbol,Any}() :
                         MultiScaleTreeGraph.node_attributes(axis)
            _record_value!(branch, "mechanism", get(
                attributes, :BranchingType, child.kind == :delayed ? missing : string(child.kind),
            ))
            for (field, attribute) in (
                ("birth_time", :BirthTime),
                ("lateral_production_index", :LateralProductionIndex),
                ("whorl_slot", :WhorlSlot),
                ("whorl_size", :WhorlSize),
            )
                _record_value!(branch, field, get(attributes, attribute, missing))
            end
            bearer = axis === nothing ? nothing : MultiScaleTreeGraph.parent(axis)
            bearer_attributes = bearer === nothing ? Dict{Symbol,Any}() :
                                MultiScaleTreeGraph.node_attributes(bearer)
            _record_value!(branch, "bearer_test_index", get(bearer_attributes, :LegacyAxisTestIndex, missing))
            append!(branch["unavailable_fields"], ["next_event_time", "mechanism_source_code"])
            push!(branches, _finish!(branch))
        end
    end
    return events, branches
end

function _portable_manifest(result; geometry)
    has_axes = any(MultiScaleTreeGraph.traverse(result.topology.scene, identity)) do node
        MultiScaleTreeGraph.symbol(node) == :Axis
    end
    # A completely pruned plant has no primary axis. Its measured geometry is
    # empty; the regular exporter intentionally requires one primary axis.
    manifest = AMAPSim.run_manifest(
        result; include_geometry=geometry && has_axes,
        include_lateral_geometry=geometry && has_axes,
    )
    for plant in manifest["plants"]
        delete!(plant, "plant_id")
        delete!(plant, "last_event_id")
        delete!(plant["summary"], "plant_id")
        delete!(plant["parameters"], "path")
        if geometry && !has_axes
            plant["geometry"] = Dict{String,Any}(
                "complete_internode_rows" => 0, "incomplete_internode_rows" => 0,
                "primary_axis_internodes" => Dict{String,Any}[],
                "axis_internodes" => Dict{String,Any}[],
            )
        end
    end
    return manifest
end

"""
    capture_observation(fpa; stage, seed=1, geometry=false)

Run one small authored FPA through Julia and return TOML-compatible observations.
This function produces the Julia side of a comparison; it never produces a C++
oracle. `stage` is the legacy developmental horizon. Events retain processing
order and times, while axes use primary=1 and sequential branch-creation
ordinals. Missing observations and known nonapplicable values have separate
field lists. Julia GU/cycle/test and lateral-production indices are one-based;
unmapped source counters remain unavailable rather than being guessed.

The ordinary run manifest supplies common exporter-compatible structure and
optional reconstructed geometry. Branch metadata is read from surviving axes;
metadata of removed axes is explicitly unavailable. No input is modified.
"""
function capture_observation(fpa::AbstractString; stage, seed=1, geometry::Bool=false)
    stage isa Real && !(stage isa Bool) && isfinite(stage) && isinteger(stage) ||
        throw(ArgumentError("observation stage must be a finite integer-valued horizon"))
    generation_stage = try
        Int(stage)
    catch error
        (error isa InexactError || error isa OverflowError) || rethrow()
        throw(ArgumentError("observation stage must fit exactly in Int"))
    end
    bytes = read(fpa)
    parameters = AMAPSim.read_parameters(IOBuffer(bytes); source=basename(fpa))
    result = AMAPSim.generate_plant(parameters; stage=generation_stage, seed, outputs=:none)
    geometry && AMAPSim.build_geometry!(result)
    events, branches = _semantic_events(result)
    return Dict{String,Any}(
        "schema_version" => SCHEMA_VERSION,
        "case" => Dict{String,Any}(
            "parameter_sha256" => bytes2hex(sha256(bytes)),
            "stage" => Float64(generation_stage), "seed" => seed,
        ),
        "events" => events,
        "branches" => branches,
        "manifest" => _portable_manifest(result; geometry),
        "provenance" => Dict{String,Any}(
            "producer" => "AMAPSim.jl",
            "observation_helper_sha256" => bytes2hex(sha256(read(@__FILE__))),
            "axis_identity" => "primary_1_then_branch_creation_order",
            "event_order" => "single_plant_event_table_processing_order",
            "julia_indexing" => "growth_unit_cycle_test_and_lateral_production_are_one_based",
            "cpp_counter_mapping" => "main_site_rank_before_tail; completed_counts_after_tail; intrinsic_cycle_completion",
            "geometry_status" => geometry ? "reconstructed" : "not_requested",
            "expected_data_origin" => "Julia_observation_not_a_legacy_oracle",
        ),
    )
end

"""
    compare_observation(actual, expected; geometry_atol=1e-7, geometry_rtol=1e-12)

Compare declared C++ observations with their Julia counterparts. Dictionaries
are projections onto the independently observed fields; event and branch arrays
must have identical lengths and order. Availability lists describe each
producer and are not equality claims. A declared value absent from Julia still
fails. Event times, counts and discrete states compare exactly; only numeric
geometry fields and total internode length use the declared native legacy-unit tolerance.
Provenance and fixture integrity are validated separately from this comparison.
"""
function compare_observation(actual, expected; geometry_atol=1.0e-7, geometry_rtol=1.0e-12)
    get(expected, "schema_version", nothing) == SCHEMA_VERSION ||
        throw(ArgumentError("unsupported expected observation schema"))
    get(actual, "schema_version", nothing) == SCHEMA_VERSION ||
        throw(ArgumentError("unsupported actual observation schema"))
    get(get(expected, "provenance", Dict()), "expected_data_origin", nothing) ==
        "independent_cpp_observation" || throw(ArgumentError(
        "expected values must be independently captured C++ observations",
    ))
    all(value -> value isa Real && isfinite(value) && value >= 0,
        (geometry_atol, geometry_rtol)) || throw(ArgumentError("invalid geometry tolerances"))
    differences = Dict{String,Any}[]
    function mismatch(path, wanted, observed)
        push!(differences, Dict{String,Any}(
            "path" => path, "expected" => wanted, "actual" => observed,
        ))
    end
    function visit(observed, wanted, path)
        if wanted isa AbstractDict
            observed isa AbstractDict || return mismatch(path, wanted, observed)
            for field in sort!(collect(keys(wanted)))
                field in ("unavailable_fields", "not_applicable_fields") && continue
                child_path = isempty(path) ? field : "$path.$field"
                haskey(observed, field) ? visit(observed[field], wanted[field], child_path) :
                    mismatch(child_path, wanted[field], "<unavailable>")
            end
        elseif wanted isa AbstractVector
            observed isa AbstractVector || return mismatch(path, wanted, observed)
            length(observed) == length(wanted) ||
                mismatch("$path.length", length(wanted), length(observed))
            for index in 1:min(length(observed), length(wanted))
                visit(observed[index], wanted[index], "$path[$index]")
            end
        elseif wanted isa Bool || observed isa Bool
            (wanted isa Bool && observed isa Bool && wanted == observed) ||
                mismatch(path, wanted, observed)
        elseif wanted isa Real && observed isa Real &&
               ((occursin(".geometry.", path) && last(split(path, '.')) in
                 ("XX", "YY", "ZZ", "Dia", "base_x", "base_y", "base_z",
                  "tip_x", "tip_y", "tip_z", "length", "diameter_bottom", "diameter_top",
                  "geometric_length")) || endswith(path, ".total_internode_length"))
            isapprox(observed, wanted; atol=geometry_atol, rtol=geometry_rtol) ||
                mismatch(path, wanted, observed)
        elseif wanted isa Integer
            (observed isa Integer && wanted == observed) || mismatch(path, wanted, observed)
        else
            isequal(observed, wanted) || mismatch(path, wanted, observed)
        end
        return nothing
    end
    for section in ("case", "events", "branches", "manifest")
        haskey(expected, section) && haskey(actual, section) ||
            throw(ArgumentError("observation is missing section $section"))
        visit(actual[section], expected[section], section)
    end
    return Dict{String,Any}(
        "schema_version" => SCHEMA_VERSION,
        "all_equal" => isempty(differences),
        "geometry_absolute_tolerance" => geometry_atol,
        "geometry_relative_tolerance" => geometry_rtol,
        "mismatches" => differences,
    )
end

"""Publish a sorted-key TOML observation, preserving existing paths by default."""
function write_observation(path::AbstractString, observation; force::Bool=false)
    destination = abspath(path)
    (ispath(destination) || islink(destination)) && !force && throw(ArgumentError(
        "observation output already exists",
    ))
    mkpath(dirname(destination))
    temporary, io = mktemp(dirname(destination))
    try
        TOML.print(io, observation; sorted=true)
        close(io)
        mv(temporary, destination; force)
    finally
        isopen(io) && close(io)
        isfile(temporary) && rm(temporary; force=true)
    end
    return destination
end

end
