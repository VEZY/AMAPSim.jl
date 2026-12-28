@testitem "Detached axes are driven by their botanical sites" begin
    using TOML
    using LinearAlgebra: norm
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    # Deliberately reuse one unrelated 17-site axis with synthetic dimensions.
    # No species or ad hoc product name selects geometry.
    path = joinpath(pkgdir(AMAPSim),"examples","profiles","maize.toml")
    function assembly(shape;extras=Dict())
        doc = TOML.parsefile(path)
        t = only(doc["templates"])
        delete!(t,"provenance")
        t["organs"] = Dict("Leaf"=>Dict("shape"=>Dict(string(k)=>v for (k,v) in pairs(shape))))
        merge!(t["organs"]["Leaf"],extras)
        io = IOBuffer()
        TOML.print(io,doc)
        return read_profile(seekstart(io);source=path)
    end
    ranks(v) = [fill(v,17)]
    grass = (
        model="AMAPSim.TilleringCulm@1",degree_days_per_unit=100.,
        lengths_m=ranks(0.10),widths_m=ranks(0.01),sheath_m=ranks(0.04),
        sheath_diameter_m=ranks(0.005),internode_m=[[0.;fill(0.01,16)]],
        internode_diameter_m=[[0.;fill(0.003,16)]],
        emergence_dd=[collect(0.:30.:480.)],collar_dd=[collect(70.:30.:550.)],
        senescence_dd=ranks(1500.),removal_dd=ranks(1700.),
        axis_azimuth_deg=[0.],axis_lean_deg=[0.],blade_plane_deg=[15.],
        basal_elevation_deg=30.,apical_elevation_deg=60.,blade_bend_deg=60.,
        blade_twist_deg=12.,peduncle_m=0.1,peduncle_diameter_m=0.003,
        spike_m=0.04,awned_spike_m=0.05,heading_delay_dd=20.,
        heading_duration_dd=30.,grain_fill_end_dd=980.,spikelets=6
    )
    sheaths = Dict(
        "model"=>"AMAPSim.SheathingRosette@1","days_per_unit"=>10.,
        "ages_days"=>[30.,100.],"heights_m"=>[0.2,1.5],"girths_m"=>[0.1,0.3],
        "lengths_m"=>[0.3,1.],"widths_m"=>[0.15,0.30],"petioles_m"=>[0.1,0.2],
        "functional_leaves"=>[3.,6.],"opening_days"=>5.,
        "young_deg"=>70.,"old_deg"=>11.,"bend_deg"=>70.,"outline_power"=>0.35,
        "tear_deg"=>20.,"terminal_rank"=>17,"shooting_day"=>20.,
        "cluster_deg"=>0.,"peduncle_m"=>0.3,"hand_spacing_m"=>0.08,
        "fingers_per_hand"=>[10,8],"finger_length_m"=>0.14,"finger_girth_m"=>0.08,
        "bud_length_m"=>0.12,"bud_girth_m"=>0.18)
    culm = assembly(grass)
    rosette = assembly(sheaths)
    nodding = assembly((;grass...,model="AMAPSim.NoddingCulm@1"))
    pendant = assembly(merge(sheaths, Dict("model"=>"AMAPSim.PendantRosette@1")))
    key = "organs.Leaf.shape."
    @test !haskey(culm.models.shape,:spike_bend_deg)
    @test !haskey(rosette.models.shape,:bare_rachis_m)
    @test nodding.models.shape.spike_bend_deg == 0.
    @test pendant.models.shape.bare_rachis_m == 0.
    @test_throws DomainError with_parameter(nodding,key*"spike_bend_deg",65.01)
    @test_throws DomainError with_parameter(nodding,key*"spike_bend_deg",-1.)
    @test_throws DomainError with_parameter(pendant,key*"bare_rachis_m",-0.1)
    @test_throws ArgumentError with_parameter(with_parameter(nodding,key*"spike_bend_deg",25.),
        key*"grain_fill_end_dd",600.)
    @test_throws DomainError with_parameter(culm,key*"spike_width_scale",0.)
    @test_throws ArgumentError with_parameter(culm,key*"awned_spike_m",0.01)
    @test_throws ArgumentError with_parameter(culm,key*"widths_m",[[0.01]])
    @test_throws ArgumentError with_parameter(culm,key*"removal_dd",ranks(1200.))
    @test_throws ArgumentError with_parameter(rosette,key*"ages_days",[30.,30.])
    @test_throws ArgumentError with_parameter(rosette,key*"girths_m",[0.1])
    @test_throws ArgumentError with_parameter(rosette,key*"fingers_per_hand",[0])
    meshes(tree) = filter(PlantGeom.has_geometry,collect(MTG.traverse(tree,identity)))
    coords(n) = PlantGeom.GeometryBasics.coordinates(PlantGeom.refmesh_to_mesh(n))
    onepart(tree,sym) = only(n for n in meshes(tree) if MTG.symbol(n)==sym)
    angles=[[1.,100.,40.,50.,60.,-15.,-10.,-5.],[1.,300.,60.,70.,80.,5.,10.,15.],
            [2.,200.,30.,30.,30.,20.,20.,20.]]
    tabulated=Dict("posture"=>Dict("model"=>"AMAPSim.RankedPosture@1","angles"=>angles),
                   "outline"=>Dict("model"=>"AMAPSim.ExposedOutline@1","widths"=>[[1.,0.]],
                                   "dry_width_ratio"=>0.5))
    guided=assembly(grass;extras=tabulated)
    @test AMAPSim._posture_at(angles,1,200.,0.,0.)==(60.,0.)
    @test AMAPSim._posture_at(angles,1,0.,1.,-1.)==(60.,-15.)
    @test AMAPSim._posture_at(angles,1,500.,-1.,1.)==(60.,15.)
    @test AMAPSim._posture_at(angles,17,0.,0.,0.)==(30.,20.)
    @test_throws ArgumentError assembly(sheaths;extras=tabulated)
    @test_throws ArgumentError with_parameter(guided,"organs.Leaf.posture.angles",reverse(angles))
    @test_throws ArgumentError with_parameter(guided,"organs.Leaf.posture.angles",angles[[1,1]])
    @test_throws ArgumentError with_parameter(guided,"organs.Leaf.outline.widths",[[1.,0.,0.]])
    @test_throws ArgumentError with_parameter(guided,"organs.Leaf.outline.widths",[[1.,-1.]])
    @test_throws DomainError with_parameter(guided,"organs.Leaf.outline.dry_width_ratio",0.)
    blades(p)=[n for n in meshes(profile_geometry(p)) if MTG.symbol(n)===:Leaf]
    @testset "Drying continues after arrest without losing the bearer" begin
        rows=[[1.,j,1550.,.25,1650.,1.] for j in 1:17]
        timed=Dict("outline"=>Dict("model"=>"AMAPSim.SenescingOutline@1",
            "widths"=>[[1.,1.,0.]],"dry_width_ratio"=>0.5,"dry_fronts"=>rows))
        stopped=(;grass...,model="AMAPSim.MixedCulm@1",axis_stop_dd=[600.],
            axis_removal_dd=[1680.],spike_bend_deg=0.)
        prof=assembly(stopped;extras=timed)
        p=generate_plant(prof;seed=21)
        for (t,f) in ((15.,0.),(15.5,.25),(16.,.625),(16.5,1.))
            advance_to!(p,t)
            leaves=blades(p)
            @test !isempty(leaves) && all(n->n[:Senescence]≈f,leaves)
            @test all(n->n[:Expansion]≈1,leaves)
            @test all(n->n[:BladeSteps]==36 && n[:GreenMaterial] in (:old,:blade),leaves)
        end
        advance_to!(p,17.)
        @test isempty(blades(p))
        @test isequal(event_table(p),event_table(generate_plant(assembly(stopped);seed=21,stage=17)))
        for bad in (rows[1:end-1],reverse(rows),vcat(rows[1:1],rows[1:end-1]),
                    [[1.,1.,1500.,1.]],[[1.,1.,1550.,0.5,1540.,1.]],
                    [[1.,1.,1550.,.5,1560.,.2,1650.,1.]],[[1.,1.,1650.,.9]])
            x=length(bad)==1 ? vcat(bad,rows[2:end]) : bad
            @test_throws ArgumentError with_parameter(prof,"organs.Leaf.outline.dry_fronts",x)
        end
    end
    @testset "Paired trajectories, sheath outlet and tilted frames" begin
        tables = [[1.,100.,30.,-10.,50.,20.], [1.,300.,50.,10.,70.,40.]]
        posture=Dict("model"=>"AMAPSim.DeployingPosture@1",
            "directions"=>tables,"rank_offset"=>[2],"opening_fraction"=>0.6)
        compact=(;grass...,axis_lean_deg=[23.],internode_m=ranks(0.),
                 emergence_dd=[collect(0.:65.:1040.)],collar_dd=[collect(150.:65.:1190.)])
        dep=assembly(compact;extras=Dict("posture"=>posture))
        pk="organs.Leaf.posture."
        @test "AMAPSim.DeployingPosture@1" in available_models(:Leaf)
        @test AMAPSim._deploying_angles(dep.models.posture,1,200.,.5,1.)==(50.,35.)
        @test AMAPSim._deploying_angles(dep.models.posture,1,200.,.5,.3)==(70.,17.5)
        @test AMAPSim._deploying_angles(dep.models.posture,1,0.,1.,1.)==(50.,30.)
        @test AMAPSim._deploying_angles(dep.models.posture,1,500.,0.,1.)==(50.,40.)
        for bad in (reverse(tables),[tables[1],tables[1]],[[1,0,90,0]],[[1,0,0,181]],
                    [[1,0,45,10,5]],[tables[1],[1.,300.,30.,10.]])
            @test_throws ArgumentError with_parameter(dep,pk*"directions",bad)
        end
        for bad in ([-1],[0.2],[1,1])
            @test_throws ArgumentError with_parameter(dep,pk*"rank_offset",bad)
        end
        @test_throws DomainError with_parameter(dep,pk*"opening_fraction",1.01)
        @test_throws DomainError with_parameter(dep,pk*"azimuth_spread_deg",91.)
        @test_throws DomainError with_parameter(dep,pk*"sweep_deg",-2.)
        @test dep.models.posture.azimuth_spread_deg==12.
        @test dep.models.posture.sweep_deg==18.
        plant=generate_plant(dep;seed=21,stage=2)
        before=event_table(plant)
        leaves=sort(blades(plant);by=n->n[:BearerAxisInternodeIndex])
        @test length(leaves)>=2
        firstblade,nextblade=leaves[1:2]
        @test firstblade[:PostureRank]==19
        @test nextblade[:EnclosedDepth]>0
        @test firstblade[:VisualBase]≈nextblade[:VisualBase]
        @test norm(nextblade[:VisualBase]-nextblade[:SheathTip])≈nextblade[:EnclosedDepth]
        unshifted=blades(with_parameter(plant,pk*"sheath_exit",false))
        bare=only(x for x in unshifted if MTG.node_id(x)==MTG.node_id(nextblade))
        @test bare[:VisualBase]≈nextblade[:SheathTip]
        @test bare[:Expansion]==nextblade[:Expansion]
        @test bare[:Length]==nextblade[:Length]
        fixed=blades(with_parameter(plant,pk*"azimuth_spread_deg",0.))
        @test all(n->n[:BladeAzimuthRad]≈mod(n[:Phyllotaxy]+deg2rad(15),2π),fixed)
        @test all(n->n[:VisualBase]≈coords(n)[5] && n[:VisualTip]≈coords(n)[end-4],leaves)
        flat=blades(with_parameter(plant,pk*"local_frame",false))
        for leaf in leaves
            other=only(x for x in flat if MTG.node_id(x)==MTG.node_id(leaf))
            v=other[:VisualTip]-other[:VisualBase]
            @test leaf[:VisualTip]-leaf[:VisualBase]≈
                [cosd(23)*v[1]+sind(23)*v[3],v[2],cosd(23)*v[3]-sind(23)*v[1]]
            @test leaf[:BladeAzimuthRad]==other[:BladeAzimuthRad]
        end
        @test isequal(event_table(plant),before)
        @test isequal(before,event_table(generate_plant(assembly(compact);seed=21,stage=2)))
        advance_to!(plant,5.)
        later=blades(plant)
        for n in leaves
            x=only(y for y in later if MTG.node_id(y)==MTG.node_id(n))
            @test n[:BladeAzimuthRad]==x[:BladeAzimuthRad]
        end
    end
    tuned=generate_plant(guided;seed=21)
    for t in (2.,8.,16.)
        advance_to!(tuned,t)
        @test isequal(event_table(tuned),event_table(generate_plant(culm;seed=21,stage=Int(t))))
        visible=blades(tuned)
        @test !isempty(visible)
        @test all(n->n[:Width]≈n[:Expansion]*(t==16 ? 0.5 : 1.),visible)
        @test all(n->n[:BasalElevationDeg]==30. && n[:BladeDropDeg]==20.,
                  filter(n->n[:BearerAxisInternodeIndex]<17,visible))
    end
    for (profile,part,ref) in ((culm,:Spike,"TilleringCulm"),(rosette,:Hand,"SheathingRosette"))
        @test "AMAPSim.$ref@1" in available_models(:Leaf)
        p = generate_plant(profile; seed=2026)
        advance_to!(p,7.)
        @test !any(n->MTG.symbol(n)==part,meshes(profile_geometry(p)))
        advance_to!(p,10.)
        events = event_table(p)
        tree = profile_geometry(p)
        ids = Set(n.node_id for n in snapshot_table(p))
        @test all(n->n[:SourceID] in ids,meshes(tree))
        @test count(n->MTG.symbol(n)==part,meshes(tree)) == (part==:Spike ? 1 : 2)
        if part==:Spike
            @test p.profile.models.shape.spike_width_scale == 1.
            function spike_points(scene)
                n = only(n for n in meshes(scene) if MTG.symbol(n)==:Spikelet)
                PlantGeom.GeometryBasics.coordinates(PlantGeom.refmesh_to_mesh(n))
            end
            # The synthetic carrier is upright. Width can change without
            # changing the axial length or creating new botanical sites.
            a = spike_points(tree)
            wide = with_parameter(p,key*"spike_width_scale",1.5)
            b = spike_points(profile_geometry(wide))
            @test last.(a) ≈ last.(b)
            extent(xs) = maximum(first,xs)-minimum(first,xs)
            @test extent(b) ≈ 1.5*extent(a) rtol=1e-5
        end
        @test !isempty(meshes(profile_geometry(p;detailed=false)))
        @test_throws ArgumentError profile_geometry(p;bending=:planar)
        @test_throws ArgumentError build_geometry!(p)
        @test isequal(events,event_table(p))
        @test isequal(events,event_table(generate_plant(profile;stage=10,seed=2026)))
        # Opting into either model with its zero default leaves every mesh intact.
        alt = part==:Spike ? nodding : pendant
        other = generate_plant(alt;stage=10,seed=2026)
        @test isequal(events,event_table(other))
        @test coords.(meshes(profile_geometry(other))) == coords.(meshes(tree))
    end
    # Place both new clocks after the last FPA emission (before stage 10).
    # Full heading at 1100 degree-days, final angle at 1300. Rotate every
    # vertex about the base, including awns and the scaled spikelet surfaces.
    upright = assembly((;grass...,model="AMAPSim.NoddingCulm@1",heading_delay_dd=520.,
        grain_fill_end_dd=1300.,spike_width_scale=1.5))
    p = generate_plant(upright;seed=2026)
    bent = with_parameter(p,key*"spike_bend_deg",30.)
    for (time,angle) in ((11.,0.),(11.5,4.6875),(12.,15.),(13.,30.))
        advance_to!(p,time)
        a,b = profile_geometry(p),profile_geometry(bent)
        x,y = onepart(a,:Spike),onepart(b,:Spike)
        base = x[:VisualBase]
        @test y[:VisualBase] == base
        @test coords(onepart(a,:Peduncle)) == coords(onepart(b,:Peduncle))
        c,s = cosd(angle),sind(angle)
        rot = [c 0 s; 0 1 0; -s 0 c]
        for attr in (:VisualTip,:AwnTip)
            @test y[attr]-base ≈ rot*(x[attr]-base)
        end
        for sym in (:Spike,:Spikelet,:Glume,:Awn)
            xs,ys = coords(onepart(a,sym)),coords(onepart(b,sym))
            @test length(xs)==length(ys)>0
            @test all(isapprox(v-base,rot*(u-base);atol=1e-5) for (u,v) in zip(xs,ys))
        end
    end
    cluster = with_parameter(with_parameter(pendant,key*"ages_days",[30.,120.]),
        key*"shooting_day",100.)
    q = generate_plant(cluster;seed=2026)
    longer = with_parameter(q,key*"bare_rachis_m",0.30)
    for (time,extra) in ((11.,15.),(11.5,25.3125),(12.,30.))
        advance_to!(q,time)
        a,b = profile_geometry(q),profile_geometry(longer)
        x,y = onepart(a,:Infructescence),onepart(b,:Infructescence)
        @test x[:LastHandBase] == y[:LastHandBase]
        @test norm(y[:BudBase]-y[:LastHandBase]) ≈ 8+extra
        hands(tree) = [coords(n) for n in meshes(tree) if MTG.symbol(n)==:Hand]
        @test hands(a) == hands(b)
        before,after = onepart(a,:MaleBud),onepart(b,:MaleBud)
        delta = y[:BudBase]-x[:BudBase]
        @test norm(delta) ≈ extra
        @test norm(after[:BudTip]-y[:BudBase]) ≈ 12.
        @test after[:BudTip]-before[:BudTip] ≈ delta
        @test all(isapprox(v-u,delta;atol=1e-5) for (u,v) in zip(coords(before),coords(after)))
    end
end
