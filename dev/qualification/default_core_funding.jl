"""Separate-world default-engine funding retries, including another bud's RNG draws.

Uses the package's maintained botanical parameter fixture and public growth-demand
example unchanged. Only private plan representation is normalized by Q.tree.
"""
module DefaultCoreFundingQualification
using AMAPSim, TOML, SHA
import PlantSimEngine as PSE
import ..DefaultCoreQualification as Q
include(joinpath(pkgdir(AMAPSim),"examples","growth_demand","run.jl"))
const FIXTURE_SOURCE=read(joinpath(pkgdir(AMAPSim),"test","test-architecture-model.jl"),String)
const FIXTURE_BODY=split(split(FIXTURE_SOURCE,"@testmodule BotanicalArchitectureFixtures begin";limit=2)[2],
    "\n@testitem";limit=2)[1]
Base.include_string(@__MODULE__,"module BotanicalArchitectureFixtures\n"*FIXTURE_BODY,
    "maintained-botanical-parameter-fixture.jl")
const F=BotanicalArchitectureFixtures
const E=GrowthDemandExample
rng_hash(rng)=Q.fingerprint_hash(Q.tree(rng))
function payload(plan)
    names=Tuple(propertynames(plan))
    return (names,types=map(n->Q.label(typeof(getproperty(plan,n))),names),
        values=map(n->deepcopy(getproperty(plan,n)),names))
end
function capture!(rows,state,destination,step)
    fp=Q.fingerprint(state)
    write(joinpath(destination,"boundary-$step.record"),repr(fp.data))
    push!(rows,(step,all=fp.all,graph=fp.graph,registry=fp.registry,
        streams=fp.streams,events=fp.events,rng=fp.rng))
end
function run_case(destination;other_bud=false)
    mkpath(destination)
    parameters=F.with_organ_symbol(F.parameters(survival_probability=0.999,
        lateral_nature=0.0,axillary_count=other_bud ? 1.0 : 2.0,
        axillary_probability=other_bud ? 1.0 : 0.5,
        immediate_branched_state_probability=0.0,maximum_branching_order=1.0),:Leaf)
    organs=other_bud ? (Internode=(potential_dry_mass_g=0.5,construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.25,construction_cost_gC_per_gDM=0.5)) :
        (Internode=(potential_dry_mass_g=0.02,construction_cost_gC_per_gDM=0.5),
        Leaf=(potential_dry_mass_g=0.01,construction_cost_gC_per_gDM=0.6))
    steps=other_bud ? 4 : 3
    setup=E.scenario(;parameters,rate_per_second=1.0,organs,seed=61,
        duration_seconds=fill(0.5,steps),initial_reserve_gC=other_bud ? 0.375 : 0.0,
        cumulative_carbon_supply_gC=vcat(zeros(steps-1),1.0))
    simulation=PSE.run!(setup.model;steps=0,outputs=:all)
    state=(model=setup.model,scene=setup.topology.scene,simulation)
    rows=NamedTuple[]; capture!(rows,state,destination,0)
    status=only(PSE.model_objects(setup.model;scale=:Plant)).status
    initial_rng=rng_hash(status.rng)
    PSE.continue!(simulation;steps=1);capture!(rows,state,destination,1)
    if other_bud
        expensive=only(e for e in values(status.event_queue.events)
            if e.time==1.0 && status.bud_states[e.bud_id].organ_symbol===:Internode)
        AMAPSim.reschedule_event!(status.event_queue,expensive.id,expensive.time;legacy_priority=1_000_000)
        PSE.continue!(simulation;steps=1);capture!(rows,state,destination,2)
        event_id=expensive.id
    else
        event_id=only(keys(status.pending_growth_plans))
    end
    cached=status.pending_growth_plans[event_id]
    held=cached.plan; before=payload(held)
    @assert length(before.names)==28 && cached.rng_committed
    rng_before_retry=rng_hash(status.rng)
    @assert rng_before_retry!=initial_rng
    if other_bud
        @assert rng_before_retry!=rng_hash(cached.candidate_rng)
        for event in collect(values(status.event_queue.events))
            event.id==event_id && continue
            event.time<=2.0 || continue
            @assert !haskey(status.pending_growth_plans,event.id)
            AMAPSim.reschedule_event!(status.event_queue,event.id,2.5)
        end
    end
    PSE.continue!(simulation;steps=1)
    capture!(rows,state,destination,other_bud ? 3 : 2)
    retry=status.pending_growth_plans[event_id]
    @assert retry.plan===held && isequal(payload(retry.plan),before)
    @assert retry.plan.immediate_branches===held.immediate_branches
    @assert retry.plan.floating_cleanup_lateral_indices===held.floating_cleanup_lateral_indices
    @assert rng_hash(status.rng)==rng_before_retry
    PSE.continue!(simulation;steps=1);capture!(rows,state,destination,steps)
    @assert !haskey(status.pending_growth_plans,event_id)
    @assert isequal(payload(held),before)
    result=(other_bud,rows,field_names=collect(String.(before.names)),field_types=collect(before.types),
        reused_plan_identity=true,reused_branch_vector_identity=true,
        rng_draw_before_retry=true,retry_preserved_rng=true,cache_removed_after_funding=true,
        source_root=Q.ROOT,pse_root=realpath(pkgdir(PSE)),fixture_sha256=bytes2hex(sha256(FIXTURE_BODY)))
    open(joinpath(destination,"result.toml"),"w") do io;TOML.print(io,Q.plain(result));end
    return result
end
end
