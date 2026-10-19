# Run only in an isolated Kaimon-controlled Julia child. This driver temporarily
# replaces one private constructor in memory; it never edits package sources.
module AMAPSimLedgerWholeEventEquivalence

using AMAPSim
using MultiScaleTreeGraph
using PlantSimEngine
using Random
using SHA
using TOML

const ROOT = pkgdir(AMAPSim)
include(joinpath(ROOT, "dev", "compare_legacy_mechanisms.jl"))
const OBSERVER = AMAPSimMechanismObservations
const COMPONENTS = (
    "events", "branches", "manifest", "topology", "rng_uint64_hex",
    "branching_ledger", "pending_events", "floating_cleanup",
)

sha(path) = bytes2hex(sha256(read(path)))
function canonical_toml(value)
    io = IOBuffer()
    TOML.print(io, Dict("value" => value); sorted=true)
    return String(take!(io))
end
digest(value) = bytes2hex(sha256(codeunits(canonical_toml(value))))

function select_staging!(mode)
    if mode === :old
        Core.eval(AMAPSim, quote
            _BranchingSiteLedgerPatch(base::Dict{UInt64,Vector{LegacyBranchingSiteState}}) = deepcopy(base)
            _commit_branching_site_states!(candidate::Dict{UInt64,Vector{LegacyBranchingSiteState}}) = candidate
        end)
    elseif mode === :new
        Core.eval(AMAPSim, quote
            _BranchingSiteLedgerPatch(base::Dict{UInt64,Vector{LegacyBranchingSiteState}}) =
                _BranchingSiteLedgerPatch(base, empty(base), Set{UInt64}())
        end)
    else
        error("unknown staging mode")
    end
    return nothing
end

function load_authored_fixture_factory!()
    # Evaluate only the existing authored parameter factory, never testitems or
    # expected values. Pin the containing source SHA in the final receipt.
    path = joinpath(ROOT, "test", "test-architecture-model.jl")
    marker = "@testmodule BotanicalArchitectureFixtures begin\n"
    parts = split(read(path, String), marker; limit=2)
    length(parts) == 2 || error("authored fixture factory marker not found")
    body = split(last(parts), "\nend\n"; limit=2)
    length(body) == 2 || error("authored fixture factory boundary not found")
    Core.eval(@__MODULE__, Meta.parse(
        "module LedgerEquivalenceFixtureFactory\n" * first(body) * "\nend",
    ))
    return nothing
end

function profiles()
    cases = NamedTuple[]
    for (mechanism, folder) in (
        ("immediate", "synthetic_immediate_stage1"),
        ("delayed", "synthetic_delayed_stage1"),
        ("cycle_delayed", "synthetic_cycle_delayed_stage1"),
        ("traumatic", "synthetic_traumatic_stage1"),
    )
        push!(cases, (;
            name=mechanism, stage=1, required=mechanism,
            fpa=joinpath(ROOT, "test", "fixtures", "reference", folder, "input", "synthetic.fpa"),
            overrides=NamedTuple(), floating=false, death=mechanism == "traumatic",
        ))
    end
    push!(cases, (;
        name="floating_cleanup", stage=1, required="immediate", fpa="",
        overrides=(;
            preformed_count=2.0, maximum_growth_units=1.0,
            topology_counting_unit=0.0, lateral_nature=0.0,
            axillary_count=1.0, axillary_probability=1.0,
            production_end=0.0, branching_direction=1.0,
            maximum_branching_order=1.0,
        ), floating=true, death=false,
    ))
    push!(cases, (;
        name="traumatic_early_death", stage=1, required="traumatic", fpa="",
        overrides=(;
            maximum_test_count=4.0, preformed_count=4.0,
            maximum_growth_units=1.0, survival_probability=0.0,
            lateral_nature=0.0, axillary_probability=1.0,
            immediate_initial_probability=0.0,
            bearing_axis_death_influence=1.0,
            traumatic_initial_probability=1.0, traumatic_minimum_jump=-4.0,
            traumatic_initial_rhythm=0.5, maximum_branching_order=1.0,
        ), floating=false, death=true,
    ))
    return cases
end

function actor_ordinals(result)
    axes = Dict(Int(node_id(result.topology.axis)) => 1)
    buds = Dict(Int(node_id(result.topology.bud)) => 1)
    next_axis = 1
    for row in AMAPSim.event_table(result.model)
        created = Tuple{Int,Int}[]
        for kind in OBSERVER.BRANCH_KINDS
            axis_field, bud_field = Symbol(kind, "_branch_axis_ids"), Symbol(kind, "_branch_bud_ids")
            hasproperty(row, axis_field) && hasproperty(row, bud_field) || continue
            axis_ids, bud_ids = getproperty(row, axis_field), getproperty(row, bud_field)
            (ismissing(axis_ids) || ismissing(bud_ids)) && continue
            length(axis_ids) == length(bud_ids) || error("branch identity cardinality mismatch")
            append!(created, ((Int(axis), Int(bud)) for (axis, bud) in zip(axis_ids, bud_ids)))
        end
        sort!(created; by=first)
        for (axis, bud) in created
            next_axis += 1
            haskey(axes, axis) && error("duplicate branch axis identity")
            axes[axis] = next_axis
            buds[bud] = next_axis
        end
    end
    return axes, buds
end

function portable_topology(result)
    signature = AMAPSim.topology_signature(result)
    ordinals = Dict(row.id => ordinal for (ordinal, row) in enumerate(signature))
    return [Dict{String,Any}(
        "node_ordinal" => ordinal,
        "parent_ordinal" => row.parent_id === nothing ? 0 : ordinals[row.parent_id],
        "link" => string(row.link), "symbol" => string(row.symbol),
        "index" => row.index, "scale" => row.scale,
    ) for (ordinal, row) in enumerate(signature)]
end

function owning_axis(node)
    while node !== nothing
        symbol(node) == :Axis && return node
        node = parent(node)
    end
    error("phytomer has no owning axis")
end

function portable_ledger(result, plant)
    all_nodes = traverse(result.topology.scene, identity)
    axes = filter(node -> symbol(node) == :Axis, all_nodes)
    sites = Dict{UInt64,Dict{String,Any}}()
    for (axis_ordinal, axis) in enumerate(axes)
        phytomers = filter(traverse(axis, identity)) do node
            symbol(node) == :Phytomer && owning_axis(node) === axis
        end
        for (phytomer_ordinal, node) in enumerate(phytomers)
            attributes = node_attributes(node)
            sites[UInt64(node_id(node))] = Dict{String,Any}(
                "axis_ordinal" => axis_ordinal,
                "phytomer_ordinal" => phytomer_ordinal,
                "axis_test_index" => get(attributes, :LegacyAxisTestIndex, "<absent>"),
                "axis_phytomer_index" => get(attributes, :AxisPhytomerIndex, "<absent>"),
                "growth_unit_test_index" => get(attributes, :LegacyGrowthUnitTestIndex, "<absent>"),
            )
        end
    end
    rows = Dict{String,Any}[]
    for (id, states) in plant.status.branching_site_states
        haskey(sites, id) || error("branching ledger contains an orphan phytomer")
        push!(rows, merge(sites[id], Dict("states" => Int.(states))))
    end
    sort!(rows; by=row -> (row["axis_ordinal"], row["phytomer_ordinal"]))
    return rows
end

function portable_queue(result, plant, bud_ordinals)
    live_buds = Set(UInt64(node_id(node)) for node in traverse(result.topology.scene, identity)
                    if symbol(node) == :Bud)
    ordered = sort!(collect(values(plant.status.event_queue.events)); by=AMAPSim._event_queue_priority)
    return [begin
        event.bud_id in live_buds || error("queued event refers to a removed bud")
        haskey(bud_ordinals, Int(event.bud_id)) || error("queued actor has no creation ordinal")
        Dict{String,Any}(
            "queue_ordinal" => ordinal, "time" => event.time,
            "process" => string(event.process), "legacy_priority" => event.legacy_priority,
            "actor_ordinal" => bud_ordinals[Int(event.bud_id)],
        )
    end for (ordinal, event) in enumerate(ordered)]
end

function capture(profile, seed)
    0 <= profile.stage <= 3 || error("comparison horizon exceeds bounded protocol")
    parameters = isempty(profile.fpa) ?
        LedgerEquivalenceFixtureFactory.parameters(; profile.overrides...) :
        AMAPSim.read_parameters(profile.fpa)
    result = AMAPSim.generate_plant(parameters; stage=profile.stage, seed, outputs=:none)
    plant = only(PlantSimEngine.model_objects(result.model; scale=:Plant))
    events, branches = OBSERVER._semantic_events(result)
    axis_ordinals, bud_ordinals = actor_ordinals(result)
    floating = Dict{String,Any}[]
    for (ordinal, row) in enumerate(AMAPSim.event_table(result.model))
        hasproperty(row, :floating_branch_axis_ids) || continue
        raw_axes, raw_buds = row.floating_branch_axis_ids, row.floating_branch_bud_ids
        if ismissing(raw_axes) || ismissing(raw_buds)
            ismissing(raw_axes) && ismissing(raw_buds) || error("partial floating-cleanup identity fields")
            continue
        end
        push!(floating, Dict{String,Any}(
            "event_index" => ordinal, "time" => row.time,
            "removed_axis_ordinals" => [axis_ordinals[Int(id)] for id in raw_axes],
            "removed_actor_ordinals" => [bud_ordinals[Int(id)] for id in raw_buds],
            "cancelled_event_count" => row.floating_cancelled_event_count,
        ))
    end
    rng_samples = rand(copy(plant.status.rng), UInt64, 64)
    # Fixed-width hexadecimal encodes every UInt64 without TOML's signed-Int64 limit.
    return Dict{String,Any}(
        "events" => events, "branches" => branches,
        "manifest" => OBSERVER._portable_manifest(result; geometry=false),
        "topology" => portable_topology(result),
        "rng_uint64_hex" => [string(value; base=16, pad=16) for value in rng_samples],
        "branching_ledger" => portable_ledger(result, plant),
        "pending_events" => portable_queue(result, plant, bud_ordinals),
        "floating_cleanup" => floating,
    )
end

function qualification(data, profile)
    branch_count = count(row -> row["mechanism_group"] == profile.required, data["branches"])
    floating_count = sum(row["cancelled_event_count"] for row in data["floating_cleanup"]; init=0)
    death_count = count(row -> get(row, "bud_died", false), data["events"])
    return Dict{String,Any}(
        "required_mechanism" => profile.required, "branch_count" => branch_count,
        "floating_cancelled_event_count" => floating_count, "death_event_count" => death_count,
        "covered" => branch_count > 0 && (!profile.floating || floating_count > 0) &&
                     (!profile.death || death_count > 0),
    )
end

function main(args=String[])
    length(args) <= 1 || error("usage: script.jl [new-summary.toml]")
    output = abspath(isempty(args) ? "/private/tmp/amapsim-par3-ledger-equivalence-summary.toml" : only(args))
    ispath(output) && error("refusing to overwrite summary")
    artifact_directory = splitext(output)[1] * "-observations"
    ispath(artifact_directory) && error("refusing to reuse observation directory")
    load_authored_fixture_factory!()
    cases = profiles()
    source_paths = [
        @__FILE__, joinpath(ROOT, "src", "models", "architecture_development.jl"),
        joinpath(ROOT, "src", "development", "event_queue.jl"),
        joinpath(ROOT, "src", "generation.jl"),
        joinpath(ROOT, "src", "outputs", "manifest.jl"),
        joinpath(ROOT, "src", "outputs", "tables.jl"),
        joinpath(ROOT, "dev", "compare_legacy_mechanisms.jl"),
        joinpath(ROOT, "test", "test-architecture-model.jl"),
        joinpath(ROOT, "Project.toml"),
    ]
    isfile(joinpath(ROOT, "Manifest.toml")) && push!(source_paths, joinpath(ROOT, "Manifest.toml"))
    append!(source_paths, [case.fpa for case in cases if !isempty(case.fpa)])
    before_hashes = Dict(path => sha(path) for path in source_paths)
    mkpath(artifact_directory)
    snapshots = Dict{Tuple{String,Int,Symbol},Dict{String,Any}}()
    failures = Dict{String,Any}[]
    observed_constructor_types = Dict{String,String}()
    restored = false
    try
        for mode in (:old, :new)
            select_staging!(mode)
            mode_probe = Base.invokelatest(AMAPSim._BranchingSiteLedgerPatch,
                Dict{UInt64,Vector{AMAPSim.LegacyBranchingSiteState}}())
            observed_constructor_types[string(mode)] = string(typeof(mode_probe))
            if mode === :old
                mode_probe isa Dict || error("deepcopy constructor replacement did not take effect")
            else
                mode_probe isa AMAPSim._BranchingSiteLedgerPatch || error("overlay constructor restoration did not take effect")
            end
            for profile in cases, seed in (1, 2)
                label = "$(profile.name)-seed$(seed)-$(mode)"
                try
                    data = Base.invokelatest(capture, profile, seed)
                    snapshots[(profile.name, seed, mode)] = data
                    OBSERVER.write_observation(joinpath(artifact_directory, label * ".toml"), data)
                    @info "ledger whole-event capture" case=profile.name seed mode events=length(data["events"])
                catch exception
                    push!(failures, Dict("case_name" => profile.name, "seed" => seed,
                                         "mode" => string(mode), "error" => sprint(showerror, exception)))
                    @error "ledger whole-event capture failed" case=profile.name seed mode exception
                end
            end
        end
    finally
        select_staging!(:new)
        probe = Base.invokelatest(AMAPSim._BranchingSiteLedgerPatch,
            Dict{UInt64,Vector{AMAPSim.LegacyBranchingSiteState}}())
        restored = probe isa AMAPSim._BranchingSiteLedgerPatch
    end
    results = Dict{String,Any}[]
    for profile in cases, seed in (1, 2)
        row = Dict{String,Any}("case_name" => profile.name, "seed" => seed, "stage" => profile.stage)
        for mode in (:old, :new)
            artifact = joinpath(artifact_directory, "$(profile.name)-seed$(seed)-$(mode).toml")
            isfile(artifact) && (row["$(mode)_observation"] = Dict(
                "path" => relpath(artifact, dirname(output)), "sha256" => sha(artifact),
            ))
        end
        if all(haskey(snapshots, (profile.name, seed, mode)) for mode in (:old, :new))
            old, new = snapshots[(profile.name, seed, :old)], snapshots[(profile.name, seed, :new)]
            checks = Dict(name => isequal(old[name], new[name]) for name in COMPONENTS)
            row["component_equal"] = checks
            row["old_component_sha256"] = Dict(name => digest(old[name]) for name in COMPONENTS)
            row["new_component_sha256"] = Dict(name => digest(new[name]) for name in COMPONENTS)
            row["old_qualification"] = qualification(old, profile)
            row["new_qualification"] = qualification(new, profile)
            row["all_equal"] = all(values(checks))
            row["covered"] = row["old_qualification"]["covered"] && row["new_qualification"]["covered"]
        else
            row["all_equal"], row["covered"] = false, false
        end
        push!(results, row)
    end
    source_unchanged = all(isfile(path) && sha(path) == expected for (path, expected) in before_hashes)
    receipt = Dict{String,Any}(
        "schema_version" => 1, "kind" => "Julia_ledger_staging_equivalence",
        "scope" => "same Julia events with deepcopy staging versus private overlay; no C++ oracle or performance claim",
        "julia_version" => string(VERSION), "constructor_restored" => restored,
        "package_root" => ROOT, "loaded_module_path" => pathof(AMAPSim),
        "observed_constructor_types" => observed_constructor_types,
        "sources_unchanged" => source_unchanged, "expected_case_count" => length(cases) * 2,
        "completed_capture_count" => length(snapshots), "results" => results, "failures" => failures,
        "all_equal" => isempty(failures) && restored && source_unchanged &&
                       all(row["all_equal"] && row["covered"] for row in results),
        "identity" => Dict(
            "events" => "observer semantic creation ordinals",
            "topology" => "complete traversal adjacency with node IDs replaced by traversal ordinals",
            "ledger" => "axis traversal ordinal and own-phytomer traversal ordinal plus local test ranks",
            "queue" => "actual scheduler order, process/time/priority and actor creation ordinal",
            "rng" => "64 UInt64 samples from a copied final RNG, lossless hexadecimal",
        ),
        "profiles" => [Dict{String,Any}(
            "name" => case.name, "stage" => case.stage, "seeds" => [1, 2],
            "input_kind" => isempty(case.fpa) ? "existing_authored_test_factory" : "historical_synthetic_input_only",
            "input_path" => isempty(case.fpa) ? "test/test-architecture-model.jl:BotanicalArchitectureFixtures" : relpath(case.fpa, ROOT),
            "overrides" => Dict(string(key) => value for (key, value) in pairs(case.overrides)),
        ) for case in cases],
        "sources" => [Dict("path" => isabspath(path) && startswith(path, ROOT * "/") ? relpath(path, ROOT) : path,
                            "sha256" => before_hashes[path]) for path in sort(source_paths)],
    )
    OBSERVER.write_observation(output, receipt)
    @info "ledger whole-event equivalence receipt" output all_equal=receipt["all_equal"]
    receipt["all_equal"] || error("ledger equivalence or coverage failed; see $output")
    return receipt
end

end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    AMAPSimLedgerWholeEventEquivalence.main(ARGS)
end
