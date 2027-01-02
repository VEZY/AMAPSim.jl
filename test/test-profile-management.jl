@testitem "Cuts act on the living tree and the incident queue" begin
    using TOML
    import MultiScaleTreeGraph as M
    f=joinpath(pkgdir(AMAPSim),"examples","profiles","cacao.toml")
    doc=TOML.parsefile(f)
    org=only(doc["templates"])["organs"]
    org["Axis"]["management"]=Dict("model"=>"AMAPSim.AxisThinning@1",
        "cut_times"=>[7.,7.],"cut_ages"=>[2,2],"cut_first_ranks"=>[30,30],
        "cut_last_ranks"=>[30,30],"cut_slots"=>[1,1])
    io=IOBuffer()
    TOML.print(io,doc)
    prof=read_profile(seekstart(io);source=f)
    ctl=with_parameter(prof,"organs.Axis.management.cuts_enabled",false)
    @test_throws ArgumentError with_parameter(prof,"organs.Axis.management.cut_times",[7.,6.])
    @test_throws ArgumentError with_parameter(prof,"organs.Axis.management.cut_first_ranks",[31,30])
    @test_throws ArgumentError with_parameter(prof,"organs.Axis.management.cut_slots",[-1,0])
    @test_throws ArgumentError with_parameter(prof,"organs.Axis.management.cut_ages",[2])
    p=generate_plant(prof;seed=2026)
    @test_throws ArgumentError advance_to!(p,Inf)
    @test isempty(management_table(p))
    advance_to!(p,6.99)
    @test isempty(management_table(p))
    @test_throws ArgumentError with_parameter(p,"organs.Axis.management.cuts_enabled",false)
    advance_to!(p,7.)
    row=only(management_table(p))
    @test row.time==7 && row.rank==30 && row.slot==1 && row.events_cancelled>0
    @test row.axes_removed>1
    advance_to!(p,7.)
    @test only(management_table(p))==row
    advance_to!(p,9.)
    q=generate_plant(prof;stage=9,seed=2026)
    @test q.result.requested_stage==9
    @test isequal(event_table(q),event_table(p))
    @test isequal(summary_table(q),summary_table(p))
    @test management_table(q)==management_table(p)
    @test all(n->M.node_id(n)!=row.axis_id,M.traverse(p.result.topology.plant,identity))
    @test !isempty(profile_parts(p))
    b=generate_plant(ctl;stage=7,seed=2026)
    @test isempty(management_table(b))
    @test_throws ArgumentError prune_axis!(b,row.bearer_id)
    @test_throws ArgumentError prune_axis!(b,-1)
    build_geometry!(b)
    manual=prune_axis!(b,row.axis_id)
    @test b.frame===nothing && manual.rule==0
    @test_throws ArgumentError prune_axis!(b,row.axis_id)
    advance_to!(b,9.)
    @test isequal(event_table(p),event_table(b))
    @test isequal(summary_table(p),summary_table(b))
end

@testitem "Seasonal reproductive sites, leaf fall and organ identity" begin
    using TOML
    import MultiScaleTreeGraph as M
    f=joinpath(pkgdir(AMAPSim),"examples","profiles","cacao.toml")
    d=TOML.parsefile(f)
    o=only(d["templates"])["organs"]
    o["Leaf"]["longevity"]=Dict("model"=>"AMAPSim.LeafLongevity@1","leaf_lifetimes"=>[0.,0.],
        "leaf_fall_time"=>7.,"leaf_fall_duration"=>0.35)
    o["Axis"]["bearing"]=Dict("model"=>"AMAPSim.WoodBearing@1","bearing_ages"=>[1],
        "bearing_first_rank"=>28,"bearing_age_min"=>.4,"bearing_age_max"=>12.,
        "bloom_onset"=>6.,"bloom_period"=>3.,"bloom_duration"=>.4,"bloom_spread"=>0.,
        "fruit_duration"=>1.,"ripe_duration"=>1.,"bloom_probability"=>1.,"set_probability"=>1.,
        "flowers_per_site"=>2,"flower_diameter_cm"=>2.,"fruit_length_cm"=>14.,
        "fruit_width_cm"=>7.,"fruit_mode"=>"ribbed")
    io=IOBuffer()
    TOML.print(io,d)
    model=read_profile(seekstart(io);source=f)
    @test_throws ArgumentError with_parameter(model,"organs.Axis.bearing.bloom_period",1.)
    @test_throws ArgumentError with_parameter(model,"organs.Axis.bearing.bearing_ages",[0])
    @test_throws ArgumentError with_parameter(model,"organs.Leaf.longevity.leaf_lifetimes",[-1.])
    @test_throws DomainError with_parameter(model,"organs.Axis.bearing.set_probability",1.01)
    p=generate_plant(model;seed=2026)
    sources(part,scene)=sort([r.source_id for r in scene if r.part===part])
    @test isempty(sources(:Flower,profile_parts(advance_to!(p,5.9))))
    a=profile_parts(advance_to!(p,6.0))
    @test length(sources(:Flower,a))==6 && isempty(sources(:Fruit,a))
    b=profile_parts(advance_to!(p,6.6))
    @test sources(:Flower,a)==sources(:Fruit,b)
    @test !isempty(sources(:Leaf,b))
    advance_to!(p,7.6)
    trace=event_table(p)
    sc=profile_geometry(p)
    c=profile_parts(p;scene=sc)
    @test isempty(sources(:Leaf,c))
    @test sources(:Flower,a)==sources(:Fruit,c)
    @test count(n->M.symbol(n)===:Fruit && n[:Ripe]===true,M.traverse(sc,identity))==6
    @test isequal(event_table(p),trace)
    @test isempty(sources(:Fruit,profile_parts(advance_to!(p,8.6))))
    @test sources(:Flower,a)==sources(:Flower,profile_parts(advance_to!(p,9.)))
    berry=with_parameter(model,"organs.Axis.bearing.fruit_mode",:berry)
    @test length(sources(:Fruit,profile_parts(generate_plant(berry;stage=8,seed=2026))))==6
end

@testitem "A terminal spray has one botanical owner and multiple displayed blades" begin
    using TOML
    import MultiScaleTreeGraph as M
    f=joinpath(pkgdir(AMAPSim),"examples","profiles","cacao.toml")
    d=TOML.parsefile(f)
    o=only(d["templates"])["organs"]
    o["Leaf"]["spray"]=Dict("model"=>"AMAPSim.FoliageSpray@1","spray_age"=>2,"spray_blades"=>6,
        "spray_length_cm"=>28.,"spray_turn_deg"=>137.5)
    io=IOBuffer()
    TOML.print(io,d)
    model=read_profile(seekstart(io);source=f)
    @test_throws ArgumentError with_parameter(model,"organs.Axis.branch.pipe_factor",1.)
    p=generate_plant(model;stage=8,seed=2026)
    q=generate_plant(f;stage=8,seed=2026)
    sc=profile_geometry(p;foliage_detail=:canopy)
    branches=[x for x in profile_parts(p;scene=sc) if x.part===:Twig]
    @test !isempty(branches)
    @test all(x->x.source_symbol===:Leaf,branches)
    by_id=Dict(M.node_id(n)=>n for n in M.traverse(sc,identity))
    @test all(r->1<=by_id[r.source_id][:DisplayedBladeCount]<=6,branches)
    @test isequal(event_table(p),event_table(q))
    @test isequal(summary_table(p),summary_table(q))
end
