@testitem "Cohort blades use stable attachment ranks and one-sided area" begin
    using TOML
    import MultiScaleTreeGraph as M
    @test "AMAPSim.CohortBlade@1" in available_models(:Leaf)
    for (name,t) in (("coffee",3),("cacao",10))
        path=joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc=TOML.parsefile(path)
        leaf=only(doc["templates"])["organs"]["Leaf"]
        leaf["shape"]["blade_variation"]=0.
        leaf["surface"]["outline"]="oval"
        load()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=path)
        ref=load()
        leaf["transition"]=Dict(
            "model"=>"AMAPSim.CohortBlade@1","cohort_ages"=>[2],
            "cohort_ranks"=>[2,6,9],"cohort_lengths_cm"=>[8.,12.,9.],
            "basal_scales"=>[0.75],"expansion_by_rank"=>[0.5,0.8,1.],
            "area_linear_cm"=>0.35,"area_quadratic"=>0.25,"cohort_area_fraction"=>0.69,
            "match_mesh_area"=>false)
        p=load()
        @test inspect_profile(read_profile(seekstart(write_profile(IOBuffer(),p));source=path))==inspect_profile(p)
        key="organs.Leaf.transition."
        for (f,bad) in (("cohort_ages",[0]),("cohort_ages",[true]),("cohort_ages",[2,2]),
                ("cohort_ranks",[1,1,3]),("cohort_ranks",[3,2,1]),("cohort_ranks",[1.,2.,3.]),
                ("cohort_lengths_cm",[1.,2.]),("cohort_lengths_cm",[1.,NaN,2.]),
                ("basal_scales",Float64[]),("basal_scales",[0.]),("expansion_by_rank",[0.5,0.4,1.]),
                ("expansion_by_rank",[0.]),("expansion_by_rank",[0.8,0.9]))
            @test_throws ArgumentError with_parameter(p,key*f,bad)
        end
        @test_throws DomainError with_parameter(p,key*"cohort_area_fraction",1.01)
        @test_throws DomainError with_parameter(p,key*"area_linear_cm",-1.)
        no_linear=with_parameter(p,key*"area_linear_cm",0.)
        @test_throws ArgumentError with_parameter(no_linear,key*"area_quadratic",0.)
        rule=p.models.transition
        @test AMAPSim._cohort_length(rule,1,1,0)≈3.
        @test AMAPSim._cohort_length(rule,4,2,1)≈8.
        @test AMAPSim._cohort_length(rule,100,2,10)≈9.
        if AMAPSim._supports_lamina_area()
            p=with_parameter(p,key*"match_mesh_area",true)
        else
            @test_throws ArgumentError with_parameter(p,key*"match_mesh_area",true)
        end
        function lengths(x)
            nodes=M.traverse(profile_geometry(x;detailed=false),identity)
            Dict(M.node_id(a)=>a[:LeafBladeLength] for a in nodes if M.symbol(a)==:Leaf)
        end
        y=generate_plant(p;seed=2026)
        advance_to!(y,t-0.5)
        first_snapshot=lengths(y)
        advance_to!(y,t)
        final=lengths(y)
        @test all(haskey(final,i) && final[i]>=l for (i,l) in first_snapshot)
        @test lengths(generate_plant(p;stage=t,seed=2026))==final
        x=generate_plant(ref;stage=t,seed=2026)
        old=lengths(x)
        events=event_table(x)
        @test keys(old)==keys(final)
        for detail in (:canopy,:full)
            g=profile_geometry(y;foliage_detail=detail)
            area=Dict(r.node_id=>1e4*r.area_m2 for r in profile_parts(y;scene=g) if r.part==:Leaf)
            nodes=Dict(M.node_id(n)=>n for n in M.traverse(g,identity))
            seen=0
            for (i,v) in area
                n=nodes[i]
                b=nodes[n[:BearerInternodeID]]
                if b[:PhysiologicalAge]!=2
                    @test n[:LeafBladeLength]==old[i]
                    continue
                end
                seen+=1
                axis=nodes[n[:BearerAxisID]]
                site=n[:BearerAxisInternodeIndex]
                @test n[:TransitionRank]==axis[:BearerAxisInternodeIndex]+site-1
                l=final[i]
                @test n[:Length]≈l+n[:PetioleLength]
                @test n[:EstimatedLeafAreaCm2]≈l*(0.35+0.25l)≈0.69l*n[:Width]
                if AMAPSim._supports_lamina_area()
                    @test isapprox(v,n[:EstimatedLeafAreaCm2];rtol=1e-6)
                end
            end
            @test seen>0
            @test isequal(event_table(y),events)
        end
    end
end
