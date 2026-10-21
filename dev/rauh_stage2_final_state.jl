"""Independent physical projection of the final MTG; no simulation or RNG draws."""
module AMAPSimRauhFinalState

using AMAPSim
using SHA, TOML
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE

const AXIS_FIELDS = ("axis_id", "parent_axis_id", "nature",
    "physiological_age_initial", "growth_unit_count", "test_count", "realized_count")
const CHILD_FIELDS = ("birth_time", "bearer_test_index_zero_based", "lateral_production_index_zero_based")
const GU_FIELDS = ("axis_id", "gu_index_zero_based", "physiological_age",
    "cycle_count", "zone_count", "test_count", "internode_count")
const CYCLE_FIELDS = ("axis_id", "gu_index_zero_based", "cycle_index_zero_based",
    "zone_count", "test_count", "internode_count")
const ZONE_FIELDS = ("axis_id", "gu_index_zero_based", "cycle_index_zero_based",
    "zone_index_zero_based", "test_count", "internode_count")
const TEST_FIELDS = ("axis_id", "gu_index_zero_based", "cycle_index_zero_based",
    "zone_index_zero_based", "test_index_within_zone_zero_based",
    "test_index_within_cycle_zero_based", "test_index_within_gu_zero_based",
    "test_index_within_axis_zero_based", "internode_count")
const INTERNODE_FIELDS = (TEST_FIELDS[1:end-1]..., "internode_index_within_axis_zero_based",
    "birth_time", "physiological_age_inherited_from_growth_unit")
const SECTIONS = ("axes", "growth_units", "cycles", "zones", "tests", "internodes")
const FIELDS = (AXIS_FIELDS, GU_FIELDS, CYCLE_FIELDS, ZONE_FIELDS, TEST_FIELDS, INTERNODE_FIELDS)

const INDEX_SHA = "3706514eecfd494ba5de786e0b55642093a8d17d9a4f337b91eec70697e917b3"
"""Authenticate the independent final-state supplement and its frozen owners."""
function load_reference(root=joinpath(pkgdir(AMAPSim),"test","fixtures","rauh_final_mtg_replay"))
    bytes2hex(sha256(read(joinpath(root,"index.toml")))) == INDEX_SHA ||
        throw(ArgumentError("final native index SHA mismatch"))
    index = TOML.parsefile(joinpath(root,"index.toml"))
    index["schema_version"] == 1 && index["requested_stage"] == 2 &&
        index["uniform_count"] == 414 && index["expected_data_origin"] == "native_cpp_rauh_final_mtg_profile_source" ||
        throw(ArgumentError("final native source scope differs"))
    for (table,base) in (("artifacts",root),("dependencies",pkgdir(AMAPSim)),("tools",pkgdir(AMAPSim)))
        for artifact in values(index[table])
            bytes2hex(sha256(read(joinpath(base,artifact["path"])))) == artifact["sha256"] ||
                throw(ArgumentError("final native artifact SHA mismatch"))
        end
    end
    return TOML.parsefile(joinpath(root,index["artifacts"]["expected.toml"]["path"]))
end

attrs(node) = MTG.node_attributes(node)
ancestor(node, symbol) = AMAPSim._ancestor_with_symbol(node, symbol)
required(node, key) = haskey(attrs(node), key) ? attrs(node)[key] :
    throw(ArgumentError("final MTG node $(MTG.node_id(node)) lacks $key"))
own_nodes(nodes, symbol, scope) = filter(nodes) do node
    MTG.symbol(node) == symbol && ancestor(node, MTG.symbol(scope)) === scope
end

"""Project surviving physical nodes and their surviving private test ledger.

Axis IDs are construction ordinals established by the runtime observer, not
survivor ranks. Indices explicitly named zero_based are translated from the
actual one-based MTG attributes/ledger. Runtime seed scaffolds are excluded
from developed GUs; every surviving axis, including empty axes, is retained.
"""
function project_final_state(topology, rng, site_records)
    nodes = MTG.traverse(topology.scene, identity)
    by_id = Dict(UInt64(MTG.node_id(node)) => node for node in nodes)
    axes = filter(node -> MTG.symbol(node) == :Axis, nodes)
    root_id = UInt64(MTG.node_id(topology.axis))
    axis_id(node) = UInt64(MTG.node_id(node)) == root_id ? 1 :
        get(rng.axis_ordinals, Int(MTG.node_id(node))) do
            throw(ArgumentError("surviving axis has no observed construction ordinal"))
        end
    sort!(axes; by=axis_id)
    result = Dict{String,Any}(section => Dict{String,Any}[] for section in SECTIONS)
    for axis in axes
        id = axis_id(axis)
        units = AMAPSim._axis_growth_units(axis)
        own_internodes = filter(nodes) do node
            MTG.symbol(node) == :Internode && !AMAPSim._is_runtime_scaffold(node) &&
                ancestor(node, :Axis) === axis
        end
        row = Dict{String,Any}("axis_id"=>id,
            "parent_axis_id"=>id == 1 ? 0 : axis_id(ancestor(MTG.parent(axis), :Axis)),
            "nature"=>Int(required(axis,:Nature)),
            "physiological_age_initial"=>AMAPSim._axis_initial_physiological_age(axis;allow_legacy=false),
            "growth_unit_count"=>length(units),
            "test_count"=>Int(required(axis,:DevelopmentSiteCount)),
            "realized_count"=>length(own_internodes))
        if id != 1
            row["birth_time"] = Float64(required(axis,:BirthTime))
            # The frozen C++ field name is historical: Hierarc's lowest
            # physical level is INTERNODE, so this is a realized-organ rank.
            row["bearer_test_index_zero_based"] = AMAPSim._legacy_bearer_realized_rank(axis)-1
            row["lateral_production_index_zero_based"] = Int(required(axis,:LateralProductionIndex))-1
        end
        push!(result["axes"],row)
        for unit in units
            gu = Int(required(unit,:GrowthUnitIndex))-1
            cycles = own_nodes(nodes,:GrowthCycle,unit)
            sort!(cycles;by=node -> Int(required(node,:CycleIndex)))
            zones = own_nodes(nodes,:Zone,unit)
            push!(result["growth_units"], Dict{String,Any}("axis_id"=>id,
                "gu_index_zero_based"=>gu,"physiological_age"=>required(unit,:PhysiologicalAge),
                "cycle_count"=>length(cycles),"zone_count"=>length(zones),
                "test_count"=>Int(required(unit,:DevelopmentSiteCount)),
                "internode_count"=>length(own_nodes(own_internodes,:Internode,unit))))
            for cycle in cycles
                ci = Int(required(cycle,:CycleIndex))-1
                czones = own_nodes(nodes,:Zone,cycle)
                sort!(czones;by=node -> Int(required(node,:ZoneIndex)))
                push!(result["cycles"],Dict{String,Any}("axis_id"=>id,
                    "gu_index_zero_based"=>gu,"cycle_index_zero_based"=>ci,
                    "zone_count"=>length(czones),"test_count"=>Int(required(cycle,:DevelopmentSiteCount)),
                    "internode_count"=>length(own_nodes(own_internodes,:Internode,cycle))))
                for zone in czones
                    push!(result["zones"],Dict{String,Any}("axis_id"=>id,
                        "gu_index_zero_based"=>gu,"cycle_index_zero_based"=>ci,
                        "zone_index_zero_based"=>Int(required(zone,:ZoneIndex))-1,
                        "test_count"=>Int(required(zone,:DevelopmentSiteCount)),
                        "internode_count"=>length(own_nodes(own_internodes,:Internode,zone))))
                end
            end
        end
    end
    # The ledger deliberately retains history after pruning. Membership in all
    # four surviving scopes is checked against the actual MTG before projection.
    for site in site_records
        ids = (site.axis_id,site.growth_unit_id,site.cycle_id,site.zone_id)
        all(id -> haskey(by_id,id),ids) || continue
        axis,unit,cycle,zone = (by_id[id] for id in ids)
        ancestor(zone,:GrowthCycle) === cycle && ancestor(cycle,:GrowthUnit) === unit &&
            ancestor(unit,:Axis) === axis || throw(ArgumentError("surviving ledger scopes disagree with the MTG"))
        id = axis_id(axis)
        realized = site.outcome === AMAPSim.RealizedDevelopmentSite
        row = Dict{String,Any}("axis_id"=>id,
            "gu_index_zero_based"=>Int(required(unit,:GrowthUnitIndex))-1,
            "cycle_index_zero_based"=>Int(required(cycle,:CycleIndex))-1,
            "zone_index_zero_based"=>Int(required(zone,:ZoneIndex))-1,
            "test_index_within_zone_zero_based"=>site.zone_test_index-1,
            "test_index_within_cycle_zero_based"=>site.cycle_test_index-1,
            "test_index_within_gu_zero_based"=>site.growth_unit_test_index-1,
            "test_index_within_axis_zero_based"=>site.axis_test_index-1,
            "internode_count"=>Int(realized))
        push!(result["tests"],row)
        realized || continue
        product = get(by_id,site.realized_object_id,nothing)
        product !== nothing && MTG.symbol(product) == :Internode ||
            throw(ArgumentError("realized surviving test lacks its actual internode"))
        phytomer = MTG.parent(product)
        MTG.symbol(phytomer) == :Phytomer && ancestor(phytomer,:Zone) === zone ||
            throw(ArgumentError("internode and ledger disagree on their bearer zone"))
        for (attribute,value) in ((:LegacyZoneTestIndex,site.zone_test_index),
            (:LegacyCycleTestIndex,site.cycle_test_index),(:LegacyGrowthUnitTestIndex,site.growth_unit_test_index),
            (:LegacyAxisTestIndex,site.axis_test_index))
            required(phytomer,attribute) == value || throw(ArgumentError("ledger and Phytomer ranks disagree"))
        end
        internode = copy(row)
        delete!(internode,"internode_count")
        internode["internode_index_within_axis_zero_based"] = site.axis_internode_index-1
        internode["birth_time"] = Float64(required(product,:EmissionTime))
        internode["physiological_age_inherited_from_growth_unit"] = required(unit,:PhysiologicalAge)
        push!(result["internodes"],internode)
    end
    for (section,fields) in zip(SECTIONS,FIELDS)
        rank_fields = section == "axes" ? ("axis_id",) :
            section == "growth_units" ? GU_FIELDS[1:2] : section == "cycles" ? CYCLE_FIELDS[1:3] :
            section == "zones" ? ZONE_FIELDS[1:4] : TEST_FIELDS[1:8]
        sort!(result[section];by=row -> Tuple(row[key] for key in rank_fields))
    end
    return result
end

function canonical_reference(reference)
    result = Dict{String,Any}()
    for (section,fields) in zip(SECTIONS,FIELDS)
        rows = Dict{String,Any}[]
        for source in reference[section]
            keys = section == "axes" && source["axis_id"] != 1 ? (fields...,CHILD_FIELDS...) : fields
            all(key -> haskey(source,key),keys) || throw(ArgumentError("incomplete native final $section record"))
            push!(rows,Dict{String,Any}(key=>source[key] for key in keys))
        end
        rank_fields = section == "axes" ? ("axis_id",) : section == "growth_units" ? GU_FIELDS[1:2] :
            section == "cycles" ? CYCLE_FIELDS[1:3] : section == "zones" ? ZONE_FIELDS[1:4] : TEST_FIELDS[1:8]
        sort!(rows;by=row -> Tuple(row[key] for key in rank_fields))
        result[section] = rows
    end
    return result
end

"""Return the first stable field difference, including absent/extra records."""
function first_difference(actual, expected, path="final_mtg")
    if actual isa AbstractDict && expected isa AbstractDict
        for key in sort!(collect(union(keys(actual),keys(expected))))
            haskey(actual,key) || return ("$path.$key",expected[key],"<absent>")
            haskey(expected,key) || return ("$path.$key","<absent>",actual[key])
            difference = first_difference(actual[key],expected[key],"$path.$key")
            difference === nothing || return difference
        end
    elseif actual isa AbstractVector && expected isa AbstractVector
        for index in 1:min(length(actual),length(expected))
            difference = first_difference(actual[index],expected[index],"$path[$index]")
            difference === nothing || return difference
        end
        length(actual) == length(expected) || return ("$path.length",length(expected),length(actual))
    else
        actual == expected || return (path,expected,actual)
    end
    return nothing
end

"""A stage-completion callback; compare actual surviving MTG before acceptance.

`expected` is the independently captured C++ final-state supplement. Neither
its values nor its identities participate in MTG projection or simulation.
"""
function finalizer(expected=load_reference())
    wanted = canonical_reference(expected)
    return function(model,topology,rng,reference)
        sites = only(PSE.model_objects(model;scale=:Plant)).status.development_sites
        actual = project_final_state(topology,rng,sites)
        receipt = Dict{String,Any}("status"=>"comparison_started",
            "actual"=>actual,"compared_fields"=>Dict(section=>collect(fields)
                for (section,fields) in zip(SECTIONS,FIELDS)),
            "additional_child_axis_fields"=>collect(CHILD_FIELDS),
            "uncompared_cpp_axis_fields"=>["death","end_unit","mechanism_source_code"],
            "unavailable_primary_axis_fields"=>["birth_time"],
            "non_applicable_primary_axis_fields"=>collect(CHILD_FIELDS[2:end]),
            "uncompared_cpp_growth_unit_fields"=>["test_interval"],
            "uncompared_cpp_cycle_fields"=>["intrinsic_ended"],
            "excluded_julia_representation"=>["AnnualShoot grouping","runtime seed scaffolds"],
            "geometry_compared"=>false)
        receipt["additional_cpp_fields_not_compared"] = Dict(section=>sort!(collect(setdiff(
            union(Set{String}(),(Set(keys(row)) for row in expected[section])...),
            Set(section == "axes" ? (fields...,CHILD_FIELDS...) : fields))))
            for (section,fields) in zip(SECTIONS,FIELDS))
        rng.state_observer.final_state = receipt
        for section in SECTIONS
            difference = first_difference(actual[section],wanted[section],"final_mtg.$section")
            if difference !== nothing
                receipt["status"] = "first_divergence"
                parentmodule(typeof(rng)).diverge!(rng,"final_mtg_divergence",difference...)
            end
        end
        receipt["status"] = "final_mtg_shared_state_matched"
        receipt["matched_counts"] = Dict(section=>length(actual[section]) for section in SECTIONS)
        return receipt
    end
end

end # module
