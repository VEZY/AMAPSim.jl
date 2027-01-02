@testitem "Ranked retention and posture across two woody architectures" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as M
    @test "AMAPSim.RankedCrown@2" in available_models(:Axis)
    @test "AMAPSim.LeafLongevity@2" in available_models(:Leaf)
    @test "AMAPSim.LeafLongevity@3" in available_models(:Leaf)
    for (name,t) in (("coffee",3),("cacao",10))
        path=joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc=TOML.parsefile(path)
        organs=only(doc["templates"])["organs"]
        for k in ("insertion_spread_deg","upturn_spread_deg","upturn_deg","secondary_upturn_deg")
            organs["Axis"]["branch"][k]=0.
        end
        organs["Axis"]["crown"]=Dict(
            "model"=>"AMAPSim.RankedCrown@2","crown_ages"=>[2],
            "tip_inclination_deg"=>[40.],"basal_inclination_deg"=>[80.],
            "crown_rank_span"=>[20],"extra_upturn_deg"=>[0.],"fan_angle_deg"=>[0.],
            "azimuth_spread_deg"=>0.,"undulation_deg"=>0.,
            "crown_size_knots"=>[10,30],"juvenile_inclination_offsets_deg"=>[-20.],
            "length_upturn_deg_m2"=>[10.])
        organs["Leaf"]["longevity"]=Dict(
            "model"=>"AMAPSim.LeafLongevity@2","leaf_lifetimes"=>[0.],
            "leaf_fall_time"=>0.,"leaf_fall_duration"=>0.,"retention_ages"=>[2],
            "retention_midpoints"=>[4.],"retention_scales"=>[2.],
            "parent_rank_lags"=>[5],"parent_rank_weights"=>[0.5],
            "shared_axis_fractions"=>[0.3],"shared_site_fractions"=>[0.4])
        p=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=path)
        q=read_profile(seekstart(write_profile(IOBuffer(),p));source=path)
        @test inspect_profile(q)==inspect_profile(p)
        l=p.models.longevity
        c=p.models.crown
        @test AMAPSim._ranked_retention(l,1,4,0)==0.5
        @test AMAPSim._ranked_retention(l,1,3,7)==0.5
        @test AMAPSim._ranked_retention(l,1,0,500)<1e-10
        @test first(AMAPSim._crown_inclination(c,1,6,0))==20.
        @test first(AMAPSim._crown_inclination(c,1,20,10))==50.
        @test first(AMAPSim._crown_inclination(c,1,40,25))==80.
        leaf="organs.Leaf.longevity."
        crown="organs.Axis.crown."
        for (f,v) in ((leaf*"retention_scales",[0.]),(leaf*"parent_rank_lags",[-1]),
                      (leaf*"shared_site_fractions",[0.8]),(leaf*"leaf_lifetimes",[1.]),
                      (leaf*"shared_axis_fractions",[NaN]),(leaf*"retention_ages",[2,2]),
                      (leaf*"retention_midpoints",Float64[]),(leaf*"parent_rank_weights",[false]),
                      (crown*"length_upturn_deg_m2",[-1.]),(crown*"crown_size_knots",[2,2]),
                      (crown*"juvenile_inclination_offsets_deg",[-41.]))
            @test_throws ArgumentError with_parameter(p,f,v)
        end
        x=generate_plant(p;seed=2026)
        function snapshot(plant)
            g=profile_geometry(plant;foliage_detail=:canopy)
            nodes=Dict(M.node_id(n)=>n for n in M.traverse(g,identity))
            green=Dict(i=>n[:EstimatedLeafAreaCm2]>0 for (i,n) in nodes if M.symbol(n)===:Leaf)
            return (;nodes,green,g)
        end
        advance_to!(x,t-0.5)
        early=snapshot(x)
        advance_to!(x,t)
        final=snapshot(x)
        @test all(v || !get(final.green,i,false) for (i,v) in early.green)
        @test snapshot(x).green==final.green
        @test snapshot(generate_plant(q;stage=t,seed=2026)).green==final.green
        ref=generate_plant(read_profile(path);stage=t,seed=2026)
        @test isequal(event_table(ref),event_table(x))
        function groups(s)
            ids=Dict{Int,Vector{Int}}()
            for r in geometry_table(s.g)
                r.organ_symbol===:Internode || continue
                push!(get!(ids,r.axis_id,Int[]),r.organ_id)
            end
            return ids
        end
        axes=groups(final)
        @test axes==groups(snapshot(ref))
        byid=final.nodes
        valid=0
        for (id,seq) in axes
            a=byid[id]
            a[:InitialPhysiologicalAge]==2 && length(seq)>1 || continue
            sort!(seq)
            parent=a[:BearerAxisID]
            H=length(axes[parent])
            I=40+40clamp((H-a[:BearerAxisInternodeIndex])/20,0.,1.)-20clamp((30-H)/20,0.,1.)
            tangent(j)=byid[j][:VisualTip]-byid[j][:VisualBase]
            inclination(j)=acosd(clamp(last(normalize(tangent(j))),-1.,1.))
            L=sum(j->norm(tangent(j)),seq)/100
            @test inclination(first(seq))≈I atol=1e-5
            @test inclination(last(seq))≈max(0.,I-10L^2*sind(I)) atol=1e-5
            @test byid[first(seq)][:VisualBase]≈byid[a[:BearerInternodeID]][:VisualTip]
            valid+=1
        end
        @test valid>0
        # A first-level reference reproduces v2, even in a different
        # template. Check actual insertion ranks across two bearer links.
        l3=organs["Leaf"]["longevity"]
        l3["model"]="AMAPSim.LeafLongevity@3"
        l3["retention_ancestor_levels"]=[1]
        v3=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=path)
        parameter=leaf*"retention_ancestor_levels"
        for invalid in ([0],[-1],[1.0],[true],[1,2],Int[])
            @test_throws ArgumentError with_parameter(v3,parameter,invalid)
        end
        @test snapshot(generate_plant(v3;stage=t,seed=2026)).green==final.green
        higher=with_parameter(v3,parameter,[2])
        roundtrip=read_profile(seekstart(write_profile(IOBuffer(),higher));source=path)
        @test inspect_profile(roundtrip)==inspect_profile(higher)
        @test all(AMAPSim._ancestor_newer(byid[i],byid,100)==0 for i in keys(axes))
        if name=="coffee"
            h=with_parameter(higher,leaf*"retention_ages",[3])
            y=generate_plant(h;seed=2026)
            advance_to!(y,t-0.5)
            start=snapshot(y)
            advance_to!(y,t)
            finish=snapshot(y)
            @test isequal(event_table(y),event_table(x))
            @test finish.green==snapshot(generate_plant(h;stage=t,seed=2026)).green
            @test all(v || !get(finish.green,i,false) for (i,v) in start.green)
            tested=0
            for id in keys(axes)
                a=byid[id]
                a[:InitialPhysiologicalAge]==3 || continue
                bearer=byid[a[:BearerAxisID]]
                parent=bearer[:BearerAxisID]
                @test AMAPSim._ancestor_newer(a,byid,1)==bearer[:PhytomerCount]-a[:BearerAxisInternodeIndex]
                @test AMAPSim._ancestor_newer(a,byid,2)==length(axes[parent])-bearer[:BearerAxisInternodeIndex]
                @test AMAPSim._ancestor_newer(a,byid,3)==0
                tested+=1
            end
            @test tested>0
            # With all other sources of loss disabled, a very steep
            # response separates the tip insertion from all older ranks.
            steep=with_parameter(h,leaf*"retention_midpoints",[100.])
            steep=with_parameter(steep,leaf*"parent_rank_lags",[0.])
            steep=with_parameter(steep,leaf*"parent_rank_weights",[1000.])
            steep=with_parameter(steep,leaf*"retention_scales",[0.001])
            masked=snapshot(generate_plant(steep;stage=t,seed=2026)).green
            counted=0
            for (id,visible) in masked
                a=byid[byid[id][:BearerAxisID]]
                a[:InitialPhysiologicalAge]==3 || continue
                primary=byid[a[:BearerAxisID]]
                main=byid[primary[:BearerAxisID]]
                @test visible==(main[:PhytomerCount]==primary[:BearerAxisInternodeIndex])
                counted+=1
            end
            @test counted>0
            fixed=with_parameter(p,leaf*"shared_site_fractions",[0.])
            whole=with_parameter(fixed,leaf*"shared_axis_fractions",[1.])
            group=snapshot(generate_plant(whole;stage=t,seed=2026))
            states=Dict{Int,Vector{Tuple{Int,Bool}}}()
            for (i,green) in group.green
                n=group.nodes[i]
                id=n[:BearerAxisID]
                group.nodes[id][:InitialPhysiologicalAge]==2 || continue
                push!(get!(states,id,Tuple{Int,Bool}[]),(n[:BearerAxisInternodeIndex],green))
            end
            @test !isempty(states)
            @test all(v->issorted(last.(sort!(v;by=first))),values(states))
            @test any(v->any(!last(t) for t in v),values(states))
        end
    end
end
