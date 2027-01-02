@testitem "Pinnate ranks can start at full opening, with measured tip directions" begin
    using TOML
    import MultiScaleTreeGraph as MTG
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    c = leaf["cohort"]
    c["model"] = "AMAPSim.PinnateCohorts@2"
    c["rank_at_full_opening"] = true
    c["tip_declinations_deg"] = fill(117.,length(c["join_profile"]))
    c["curvature_shape"] = 2.
    profile = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    @test "AMAPSim.PinnateCohorts@2" in available_models(:Leaf)
    path = "organs.Leaf.cohort."
    for input in (Float64[], [99.], fill(181.,length(c["join_profile"])))
        @test_throws ArgumentError with_parameter(profile,path*"tip_declinations_deg",input)
    end
    @test_throws DomainError with_parameter(profile,path*"curvature_shape",-1.)
    p = generate_plant(profile;stage=0,seed=2026)
    G = AMAPSim.PinnateGeometry
    @test isempty(G.state(p).fronds)
    advance_to!(p,1.)
    events = event_table(p)
    first_state = G.state(p)
    startview = with_parameter(p,path*"rank_at_full_opening",false)
    starts = G.state(startview)
    @test [f.id for f in starts.fronds] == [f.id for f in first_state.fronds]
    @test [f.opening for f in starts.fronds] == [f.opening for f in first_state.fronds]
    @test count(f->f.rank==0,first_state.fronds)>0
    @test last(starts.fronds).rank==1
    @test all(f->(f.rank==0)==(f.opening<1),first_state.fronds)
    @test all(f->f.rank==0 || f.rank_time<=first_state.time,first_state.fronds)
    @test all(f->f.rank_time≈f.opening_time+p.profile.models.expansion.opening_duration,first_state.fronds)
    @test all(f->f.rank_time==f.opening_time,starts.fronds)
    @test [f.opening_time for f in starts.fronds] == [f.opening_time for f in first_state.fronds]
    y = only(f for f in first_state.fronds if f.rank==1)
    m = p.profile.models
    a = G.prescribed_angles(m.shape,y,m.cohort,12)
    @test first(a) ≈ y.tip_angle
    @test last(a) ≈ deg2rad(117.)
    @test a[7] ≈ (first(a)+last(a))/2
    distal = with_parameter(p,path*"curvature_shape",-0.17)
    delayed = G.prescribed_angles(m.shape,y,distal.profile.models.cohort,12)
    @test first(a)<delayed[7]<a[7] && last(delayed)≈last(a)
    alternative = with_parameter(p,path*"tip_declinations_deg",fill(95.,length(c["join_profile"])))
    # An angle used for prescribed geometry cannot alter mechanical bending.
    @test profile_parts(p;scene=profile_geometry(p;bending=:planar)) ==
          profile_parts(alternative;scene=profile_geometry(alternative;bending=:planar))
    tree = profile_geometry(p)
    ranks = sort([n[:Rank] for n in MTG.traverse(tree,identity) if MTG.symbol(n)==:Leaf])
    @test ranks == sort([f.rank for f in first_state.fronds])
    @test isequal(event_table(p),events)
    advance_to!(p,2.)
    older = only(f for f in G.state(p).fronds if f.id==y.id)
    @test older.rank>1 && older.site==y.site && older.rachis≈y.rachis
end

@testitem "Stem establishment and periodic frond pruning share the opening clock" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as MTG
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    t = only(doc["templates"])
    leaf = t["organs"]["Leaf"]
    c = leaf["cohort"]
    c["model"] = "AMAPSim.PinnateCohorts@2"
    c["rank_at_full_opening"] = true
    c["tip_declinations_deg"] = fill(117.,length(c["join_profile"]))
    c["curvature_shape"] = 2.
    m = leaf["shape"]
    sites = m["sites"]
    ratios = collect(range(0.1,1.;length=sites+1))
    t["organs"]["Internode"] = Dict("establishment"=>Dict("model"=>"AMAPSim.StemEstablishment@1",
        "basal_diameter_ratios"=>ratios,"basal_flare"=>0.25))
    leaf["pruning"] = Dict("model"=>"AMAPSim.FrondPruning@1","prune_at"=>[8,10,14],"keep_open"=>[4,8,3])
    x = read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
    @test "AMAPSim.StemEstablishment@1" in available_models(:Internode)
    @test "AMAPSim.FrondPruning@1" in available_models(:Leaf)
    for arr in (reverse(ratios), [0.,ratios[2:end]...], ratios[2:end], 2 .* ratios)
        @test_throws ArgumentError with_parameter(x,"organs.Internode.establishment.basal_diameter_ratios",arr)
    end
    for arr in ([7,7,10], [10,8,14], [6], [8,10,sites+1], [1,10,14], [8.,10.,14.])
        @test_throws ArgumentError with_parameter(x,"organs.Leaf.pruning.prune_at",arr)
    end
    for arr in ([2,1,3],[8,8,3],[3,12,4])
        @test_throws ArgumentError with_parameter(x,"organs.Leaf.pruning.keep_open",arr)
    end
    G = AMAPSim.PinnateGeometry
    p = generate_plant(x;stage=0,seed=2026)
    @test isempty(G.state(p).radii)
    q = generate_plant(read_profile(file);stage=0,seed=2026)
    advance_to!(q,2.)
    direct = generate_plant(x;stage=0,seed=2026)
    advance_to!(direct,2.)
    times = [f.rank_time for f in G.state(direct).fronds]
    for (i,n) in ((0,0),(7,7),(8,4),(9,5),(10,6),(13,9),(14,3),(15,4))
        advance_to!(p,i==0 ? prevfloat(first(times))-1e-6 : times[i]+1e-6)
        u = G.state(p)
        @test 2first(u.radii) ≈ ratios[i+1]*m["stem_diameter_m"]
        @test all(f->hypot(f.origin[1],f.origin[2])≈u.radii[f.site+1],u.fronds)
        events = event_table(p)
        nodes = MTG.traverse(profile_geometry(p),identity)
        live = filter(v->MTG.symbol(v)==:Leaf,nodes)
        @test sort([v[:Insertion] for v in live if v[:Rank]>0])==collect(i-n+1:i)
        @test count(v->v[:Rank]==0,live)==count(f->f.rank==0,u.fronds)
        @test isequal(event_table(p),events)
    end
    advance_to!(p,2.)
    @test G.state(p).retained==G.state(direct).retained
    @test G.state(p).radii≈G.state(direct).radii
    @test isequal(event_table(q),event_table(direct))
    # A cut leaving only three open fronds removes all the ordinary
    # leaf parents of the visible clusters but leaves their bearers intact.
    advance_to!(direct,9.)
    latest = maximum(f.rank for f in G.state(direct).fronds)
    trimmed = with_parameter(direct,"organs.Leaf.pruning.prune_at",[8,10,latest])
    fruit(v) = sort([(n.source_id,n.area_m2) for n in profile_parts(v) if n.part==:Fruit])
    @test !isempty(fruit(direct))
    @test fruit(direct)==fruit(trimmed)
    @test G.state(trimmed).retained==3
    @test all(n->n.source_symbol==:Internode,filter(n->n.part==:Fruit,profile_parts(trimmed)))
end

@testitem "Pinnate attachment, exposed length, pinna outline and ground support" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as M
    import PlantGeom as PG
    G = AMAPSim.PinnateGeometry
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    readit() = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    function grow()
        p = generate_plant(readit();stage=0,seed=2026)
        advance_to!(p,8.)
        p
    end
    # A shorter stem makes the unsupported control cross the plane.
    leaf["shape"]["stem_height_m"] = .46
    raw = grow()
    leaf["attachment"] = Dict("model"=>"AMAPSim.PinnateAttachment@1","apex_rate"=>.3,
        "min_apex_ratio"=>.025,"excluded_diameter_m"=>0.,"base_width_m"=>.30,"base_thickness_m"=>.10,
        "junction_intercept_m"=>.01,"junction_slope"=>.012,"junction_aspect"=>.57,
        "distal_width_m"=>.003,"snag_dimensions_m"=>[.1,.2,.15])
    leaf["pinna"] = Dict("model"=>"AMAPSim.PinnaBeta@1","peak_positions"=>[.18,.26],"beta_scales"=>[.51,.48])
    leaf["petiole"] = Dict("model"=>"AMAPSim.PetioleExposure@1","exposed_fractions"=>[.4,.65,1.])
    free = grow()
    leaf["support"] = Dict("model"=>"AMAPSim.FrondSupport@1","floor_z_m"=>0.)
    p = grow()
    @test isequal(event_table(p),event_table(raw))
    s = G.state(p)
    @test s.radii[1] ≈ G.state(raw).radii[1]
    for (old,new) in zip(G.state(raw).fronds,s.fronds)
        if new.rank in (1,3)
            @test new.rachis == old.rachis
            @test new.petiole ≈ old.petiole*(new.rank==1 ? .4 : 1.)
            @test norm(new.origin[1:2]) ≈ norm(old.origin[1:2])*(1-exp(-.3new.rank))
        end
    end
    for n in (2,7,24)
        q = G.beta_profile(p.profile.models.pinna,.36,n)
        @test all(>(0),q.w)
        @test sum(diff(q.t).*(q.w[1:end-1].+q.w[2:end]))/2 ≈ q.area
    end
    parts(x) = [v for v in M.traverse(x,identity) if M.symbol(v) in (:Leaflets,:Rachis,:Petiole)]
    vertices(x) = PG.GeometryBasics.coordinates(PG.refmesh_to_mesh(x))
    g,h = profile_geometry(free),profile_geometry(p)
    # Opposite corners on the last petiole ring measure the two C diameters.
    v = first(n for n in parts(h) if M.symbol(n)==:Petiole)
    f = only(f for f in s.fronds if f.id==v[:SourceID])
    q = vertices(v)
    w,d = G.junction(f,p.profile.models.attachment)
    @test norm(q[end-7]-q[end-3]) ≈ w
    @test norm(q[end-5]-q[end-1]) ≈ d
    @test minimum(x[3] for v in parts(g) for x in vertices(v)) < -.01
    @test minimum(x[3] for v in parts(h) for x in vertices(v)) >= -1e-10
    @test any(v->M.parent(v)[:SupportAngleDeg]>0,parts(h))
    @test any(v->M.symbol(v)==:PetioleBase,M.traverse(h,identity))
    @test [x.area_m2 for x in profile_parts(free;scene=g)] ≈ [x.area_m2 for x in profile_parts(p;scene=h)]
    @test all(norm(first(vertices(a))-last(vertices(a))) ≈ norm(first(vertices(b))-last(vertices(b)))
              for (a,b) in zip(parts(g),parts(h)))
    for (key,value) in (("petiole.exposed_fractions",[.8,.7]),("pinna.peak_positions",[.5]),
            ("attachment.snag_dimensions_m",[.1,.2]),("attachment.min_apex_ratio",0.))
        @test_throws ArgumentError with_parameter(p.profile,"organs.Leaf."*key,value)
    end
    @test_throws DomainError with_parameter(p.profile,"organs.Leaf.support.floor_z_m",.1)
end

@testitem "Rachis roll follows a phytomer through rank changes" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as M
    import PlantGeom as PG
    G = AMAPSim.PinnateGeometry
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    readit() = read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    old = readit()
    n = leaf["shape"]["sites"]
    leaf["roll"] = Dict("model"=>"AMAPSim.RachisRoll@1",
        "base_roll_deg"=>[4.],"tip_roll_deg"=>[isodd(i) ? -20. : 17. for i in 1:n],
        "base_roll_fractions"=>[.4,.75,1.],"tip_roll_fractions"=>[.25,.5,1.],"roll_exponent"=>1.3)
    new = readit()
    for (key,value) in (("base_roll_deg",Float64[]),("tip_roll_deg",[0.,1.]),
                        ("tip_roll_deg",[181.]),("base_roll_fractions",[-.5]))
        @test_throws ArgumentError with_parameter(new,"organs.Leaf.roll."*key,value)
    end
    @test_throws DomainError with_parameter(new,"organs.Leaf.roll.roll_exponent",0.)
    @test "AMAPSim.RachisRoll@1" in available_models(:Leaf)
    p = generate_plant(new;stage=0,seed=2026)
    q = generate_plant(old;stage=0,seed=2026)
    for x in (p,q)
        advance_to!(x,6.)
    end
    m = new.models
    f = only(f for f in G.state(p).fronds if f.rank==1)
    a = G.roll_angles(m.roll,f)
    @test rad2deg(a.base) ≈ 1.6f.opening
    @test G.roll_at(a,0.) ≈ a.base
    @test G.roll_at(a,1.) ≈ a.tip
    @test G.roll_at(a,.5) ≈ a.base+(a.tip-a.base)*.5^1.3
    advance_to!(p,6.5)
    advance_to!(q,6.5)
    r = only(x for x in G.state(p).fronds if x.id==f.id)
    b = G.roll_angles(m.roll,r)
    @test r.rank>=3 && r.site==f.site
    @test sign(a.tip)==sign(b.tip) && abs(b.tip)>abs(a.tip)
    @test rad2deg(b.base) ≈ 4.
    @test isequal(event_table(p),event_table(q))
    g = profile_geometry(p)
    v = only(v for v in M.traverse(g,identity) if M.symbol(v)==:Rachis && v[:SourceID]==r.id)
    @test M.parent(v)[:TipRollDeg]≈rad2deg(b.tip)
    pt = PG.GeometryBasics.coordinates(PG.refmesh_to_mesh(v))
    trace = [sum(pt[i:i+7])/8 for i in 1:8:length(pt)]
    lat = cross(G.UP,G.radial(r.azimuth))
    for (d,x,y) in ((trace[2]-trace[1],pt[1]-pt[5],b.base),
                     (trace[end]-trace[end-1],pt[end-7]-pt[end-3],b.tip))
        @test atan(dot(normalize(d),cross(lat,x)),dot(lat,x)) ≈ y atol=1e-8
    end
    # In a mechanical view the prescribed endpoint cannot override the solver.
    for mode in (:balanced,:gravity)
        beam = G.spatial(r,m.shape,m.rachis,mode;cohort=m.cohort,roll=b)
        @test first(beam.twist)≈b.base && last(beam.twist)≈b.base
    end
    @test profile_parts(p;scene=g)==profile_parts(p;scene=profile_geometry(p))
    leaf["loading"] = Dict("model"=>"AMAPSim.LateralLoad@1",
        "left_fractions"=>[.55],"lever_multipliers"=>[1.],"normal_ratios"=>[0.,0.,0.,0.])
    @test_throws ArgumentError readit()
    leaf["rachis"]["mode"]="gravity"
    loaded=readit()
    bad="organs.Leaf.loading."
    for (key,v) in (("normal_ratios",[0.,1.]),("left_fractions",[-.2]),("lever_multipliers",[0.]))
        @test_throws ArgumentError with_parameter(loaded,bad*key,v)
    end
    geom=loaded.models
    result=G.spatial(r,geom.shape,geom.rachis,:gravity;cohort=geom.cohort,roll=b,loading=geom.loading)
    @test last(result.twist)>b.base
    x=generate_plant(loaded;stage=0,seed=2026)
    advance_to!(x,6.5)
    @test profile_geometry(x;bending=:prescribed)[:Bending] === :prescribed
    @test_throws ArgumentError profile_geometry(x;bending=:planar)
    @test !isempty(profile_parts(x;scene=profile_geometry(x)))
end

@testitem "Pinnate loads use measured sides and the unrolled mesh" begin
    using TOML
    G=AMAPSim.PinnateGeometry
    file=joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc=TOML.parsefile(file)
    leaf=only(doc["templates"])["organs"]["Leaf"]
    readit()=read_profile(IOBuffer(sprint(io -> TOML.print(io,doc))); source=file)
    leaf["mechanics"]=Dict("model"=>"AMAPSim.RachisMechanics@1",
        "lever_source"=>"leaflets","torsion_model"=>"saint_venant")
    leaf["rachis"]["mode"]="prescribed"
    @test_throws ArgumentError readit()
    leaf["rachis"]["mode"]="gravity"
    prof=readit()
    @test "AMAPSim.RachisMechanics@1" in available_models(:Leaf)
    p=generate_plant(prof;stage=0,seed=2026)
    advance_to!(p,6.5)
    m=p.profile.models
    f=only(x for x in G.state(p).fronds if x.rank==17)
    c,t=G.crown_parameters(m)
    pts=G.spatial_inputs(f,m.shape,m.rachis,t;cohort=c).points
    bins=G.leaflet_centres(m.shape,m.rachis,f,pts;cohort=c,taper=t)
    @test all(>(0),bins[2:end,:,1])
    @test all(<(0),bins[2:end,1,2])
    @test all(>(0),bins[2:end,2,2])
    h=profile_geometry(p)
    @test !isempty(profile_parts(p;scene=h))
    @test_throws ArgumentError profile_geometry(p;bending=:planar)
    @test profile_parts(p;scene=h)==profile_parts(p;scene=profile_geometry(p))
    leaf["mechanics"]["lever_source"]="profile"
    leaf["mechanics"]["torsion_model"]="polar"
    legacy=readit().models.mechanics
    q=G.spatial(f,m.shape,m.rachis,:gravity,t;cohort=c)
    same=G.spatial(f,m.shape,m.rachis,:gravity,t;cohort=c,mechanics=legacy)
    @test q.twist ≈ same.twist
    @test q.points ≈ same.points
end
