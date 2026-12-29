@testitem "Local expansion links internodes, petioles and blades without moving births" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as M
    @test "AMAPSim.CoordinatedExpansion@1" in available_models(:Axis)
    path=joinpath(pkgdir(AMAPSim),"examples","profiles","coffee.toml")
    doc=TOML.parsefile(path)
    o=only(doc["templates"])["organs"]
    o["Leaf"]["shape"]["blade_variation"]=0.
    load()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=path)
    ref=load()
    rule=Dict("model"=>"AMAPSim.CoordinatedExpansion@1","expansion_ages"=>[2],
        "internode_by_rank"=>[.25,.8,1.],"blade_by_rank"=>[.4,.9,1.])
    o["Axis"]["coordination"]=rule
    rank=load()
    key="organs.Axis.coordination."
    for (field,bad) in (("expansion_ages",Int[]),("expansion_ages",[2,2]),("expansion_ages",[true]),
            ("internode_by_rank",[.2,0.,1.]),("blade_by_rank",Float64[]),
            ("blade_by_rank",[.6,.5,1.]),("internode_by_rank",[.2,.9]),("blade_by_rank",[NaN,1.]))
        @test_throws ArgumentError with_parameter(rank,key*field,bad)
    end
    @test_throws DomainError with_parameter(rank,key*"internode_duration",-1.)
    @test_throws DomainError with_parameter(rank,key*"blade_duration",-1.)
    q=with_parameter(with_parameter(rank,key*"blade_duration",.35),key*"internode_duration",.2)
    @test inspect_profile(read_profile(seekstart(write_profile(IOBuffer(),q));source=path))==inspect_profile(q)
    nodes(g)=Dict(M.node_id(a)=>a for a in M.traverse(g,identity))
    x=generate_plant(ref;seed=2026,stage=3)
    y=generate_plant(q;seed=2026)
    advance_to!(y,2.5)
    early=nodes(profile_geometry(y;detailed=false))
    advance_to!(y,3.)
    baseline=nodes(profile_geometry(x;detailed=false))
    live=nodes(y.result.topology.scene)
    plain=nodes(profile_geometry(generate_plant(rank;seed=2026,stage=3);detailed=false))
    for mode in (:full,:canopy)
        scene=profile_geometry(y;foliage_detail=mode)
        snap=nodes(scene)
        tips=expanded=0
        for row in geometry_table(scene)
            row.organ_symbol===:Internode || continue
            id=row.organ_id
            n=snap[id]
            @test n[:Length]≈row.model_length
            @test norm(n[:VisualTip]-n[:VisualBase])≈n[:Length]
            @test live[id][:Length]==baseline[id][:Length]
            @test !haskey(M.node_attributes(live[id]), :ExpansionFraction)
            if n[:PhysiologicalAge]!=2
                @test n[:Length]==baseline[id][:Length]
                continue
            end
            d=n[:NewerSites]
            f=rule["internode_by_rank"][min(d+1,3)]
            tips+=d==0
            @test plain[id][:Length]≈f*baseline[id][:Length]
            @test n[:MatureLength]==baseline[id][:Length]
            g=AMAPSim.expansion_fraction(AMAPSim.ExpansionLaw(duration=.2,initial=.25),n[:ExpansionAge])
            @test n[:Length]≈max(g,f)*n[:MatureLength]
            expanded+=g>f
            haskey(early,id) && @test n[:Length]>=early[id][:Length]
        end
        @test tips>0 && expanded>0
        for (id,a) in snap
            M.symbol(a)===:Leaf || continue
            b=snap[a[:BearerInternodeID]]
            if b[:PhysiologicalAge]!=2
                @test a[:Length]==baseline[id][:Length]
                continue
            end
            @test a[:NewerSites]==b[:NewerSites]
            @test a[:ExpansionAge]<=b[:ExpansionAge]
            g=AMAPSim.expansion_fraction(AMAPSim.ExpansionLaw(duration=.35,initial=.4),a[:ExpansionAge])
            f=max(g,rule["blade_by_rank"][min(a[:NewerSites]+1,3)])
            @test a[:LeafBladeLength]≈f*q.models.shape.blade_length_cm
            @test a[:PetioleLength]≈f*q.models.shape.petiole_cm
            @test a[:VisualBase]≈b[:VisualTip]
            haskey(early,id) && @test a[:Length]>=early[id][:Length]
        end
        @test isequal(event_table(x),event_table(y))
    end
    # CohortBlade already owns its fractions. Never apply them twice.
    o["Leaf"]["transition"]=Dict("model"=>"AMAPSim.CohortBlade@1","cohort_ages"=>[2],
        "cohort_ranks"=>[1],"cohort_lengths_cm"=>[10.],"basal_scales"=>[1.],
        "expansion_by_rank"=>[.4,.9,1.],"area_linear_cm"=>.4,"area_quadratic"=>.3,
        "cohort_area_fraction"=>.69)
    @test_throws ArgumentError load()
    delete!(rule,"blade_by_rank")
    c=load()
    @test_throws ArgumentError with_parameter(c,key*"expansion_ages",[1,2])
    z=generate_plant(c;stage=3,seed=2026)
    for (id,a) in nodes(profile_geometry(z;detailed=false))
        M.symbol(a)===:Leaf && a[:NewerSites]===0 || continue
        @test a[:LeafBladeLength]≈4.
        @test a[:EstimatedLeafAreaCm2]≈6.4
    end
    @test isequal(event_table(x),event_table(z))
end
