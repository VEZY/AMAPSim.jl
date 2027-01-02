@testitem "Ranked crown adjusts wood without changing order or initiation" begin
    using TOML
    import MultiScaleTreeGraph as M
    include(joinpath(pkgdir(AMAPSim),"skills","amapsim-calibration","scripts","orders.jl"))
    @test "AMAPSim.RankedCrown@1" in available_models(:Axis)
    for (name,t) in [("coffee",3),("cacao",10)]
        f=joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc=TOML.parsefile(f)
        o=only(doc["templates"])["organs"]
        o["Axis"]["crown"]=Dict("model"=>"AMAPSim.RankedCrown@1","crown_ages"=>[2,3],
            "tip_inclination_deg"=>[30.,61.],"basal_inclination_deg"=>[75.,71.],
            "crown_rank_span"=>[11,7],"extra_upturn_deg"=>[0.,0.],
            "fan_angle_deg"=>[0.,59.],"azimuth_spread_deg"=>0.,"undulation_deg"=>0.,
            "divergence_spread_deg"=>25.)
        for k in ("pair_error_deg","insertion_spread_deg","upturn_spread_deg","upturn_deg","secondary_upturn_deg")
            o["Axis"]["branch"][k]=0.
        end
        if name=="coffee"
            o["Leaf"]["surface"]["placement"]="opposed"
        end
        p=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=f)
        @test_throws ArgumentError with_parameter(p,"organs.Axis.crown.crown_ages",[2,2])
        @test_throws ArgumentError with_parameter(p,"organs.Axis.crown.crown_rank_span",[1,0])
        @test_throws ArgumentError with_parameter(p,"organs.Axis.crown.fan_angle_deg",[1.])
        @test_throws ArgumentError with_parameter(p,"organs.Axis.crown.tip_inclination_deg",[30.,Inf])
        @test_throws DomainError with_parameter(p,"organs.Axis.crown.divergence_spread_deg",-1.)
        x=generate_plant(p;stage=t,seed=2026)
        original=generate_plant(read_profile(f);stage=t,seed=2026)
        g=profile_geometry(x)
        rows=AxisOrders.census(g)
        old=AxisOrders.census(profile_geometry(original))
        @test maximum(r.order for r in rows)>=2
        @test getproperty.(rows,:id)==getproperty.(old,:id)
        @test getproperty.(rows,:length_cm)≈getproperty.(old,:length_cm)
        @test getproperty.(rows,:visible)==getproperty.(old,:visible)
        @test isequal(event_table(original),event_table(x))
        trunk=only(filter(r->r.order==1,rows))
        primary=filter(r->r.order==2,rows)
        @test all(r->isapprox(r.elevation,60-45*clamp((trunk.internodes-r.rank)/11,0.,1.);atol=1.e-6),primary)
        if name=="coffee"
            pairs=[filter(r->r.rank==k,primary) for k in unique(r.rank for r in primary)]
            @test any(a->length(a)==2,pairs)
            # A slightly tilted trunk gives a small deviation from 180° in
            # horizontal projection. Drift must preserve the projected angle.
            ref=with_parameter(p,"organs.Axis.crown.divergence_spread_deg",0.)
            base=AxisOrders.census(profile_geometry(generate_plant(ref;stage=t,seed=2026)))
            az=Dict(r.id=>r.azimuth for r in base)
            @test any(a->abs(a.azimuth-az[a.id])>1,primary)
            for (a,b) in filter(a->length(a)==2,pairs)
                @test abs(abs(a.azimuth-b.azimuth)-180)<0.02
                @test abs(rem2pi(deg2rad(a.azimuth-b.azimuth-az[a.id]+az[b.id]),RoundNearest))<1e-10
            end
        end
        y=generate_plant(p;seed=2026)
        advance_to!(y,t/2)
        profile_geometry(y;foliage_detail=:canopy)
        advance_to!(y,t)
        @test AxisOrders.census(profile_geometry(y;foliage_detail=:canopy))==rows
        nodes=Dict(M.node_id(n)=>n for n in M.traverse(g,identity))
        @test all(rows) do r
            r.order==1 && return true
            attach=nodes[nodes[r.id][:BearerInternodeID]][:VisualTip]
            return (r.x,r.y,r.z)==Tuple(attach)
        end
    end
end
