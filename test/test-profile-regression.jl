@testitem "Mixed culms keep site identity through growth arrest and loss" begin
    using TOML
    import PlantGeom
    import MultiScaleTreeGraph as MTG
    # A single 17-rank FPA is sufficient to check both fates. Its product name
    # and species do not select either fate. A second dossier tests branching.
    path=joinpath(pkgdir(AMAPSim),"examples","profiles","maize.toml")
    doc=TOML.parsefile(path)
    t=only(doc["templates"])
    delete!(t,"provenance")
    ranks(v)=[fill(v,17)]
    shape=(model="AMAPSim.MixedCulm@1",degree_days_per_unit=100.,
        lengths_m=ranks(0.1),widths_m=ranks(0.01),sheath_m=ranks(0.04),
        sheath_diameter_m=ranks(0.005),internode_m=ranks(0.01),
        internode_diameter_m=ranks(0.003),
        emergence_dd=[collect(220.:30.:700.)],collar_dd=[collect(320.:30.:800.)],
        senescence_dd=ranks(1100.),removal_dd=ranks(1500.),
        axis_azimuth_deg=[0.],axis_lean_deg=[0.],blade_plane_deg=[15.],
        basal_elevation_deg=30.,apical_elevation_deg=60.,blade_bend_deg=60.,
        blade_twist_deg=12.,peduncle_m=0.1,peduncle_diameter_m=0.003,
        spike_m=0.04,awned_spike_m=0.05,heading_delay_dd=20.,
        heading_duration_dd=30.,grain_fill_end_dd=1700.,spikelets=6,
        axis_stop_dd=[400.],axis_removal_dd=[1400.])
    t["organs"]=Dict("Leaf"=>Dict("shape"=>Dict(string(k)=>v for (k,v) in pairs(shape))))
    p=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=path)
    @test "AMAPSim.MixedCulm@1" in available_models(:Leaf)
    set(p,k,v)=with_parameter(p,"organs.Leaf.shape."*k,v)
    for (key,value) in (("axis_stop_dd",[0.,400.]),("axis_removal_dd",[350.]),
                        ("axis_stop_dd",[20.]),("axis_stop_dd",[-1.]),("axis_removal_dd",[true]))
        @test_throws ArgumentError set(p,key,value)
    end
    dormant=generate_plant(p;seed=2026)
    fertile=set(set(dormant,"axis_removal_dd",[0.]),"axis_stop_dd",[0.])
    retained=set(dormant,"axis_removal_dd",[0.])
    parts(g)=filter(PlantGeom.has_geometry,collect(MTG.traverse(profile_geometry(g),identity)))
    blades(ns)=filter(n->MTG.symbol(n)===:Leaf,ns)
    lengths(ns)=Dict(MTG.node_id(n)=>n[:Length] for n in blades(ns))
    advance_to!(dormant,4.)
    frozen=lengths(parts(dormant))
    @test !isempty(frozen)
    @test any(x -> 0 < x < 10,values(frozen))
    advance_to!(dormant,10.)
    ev=event_table(dormant)
    @test only(summary_table(dormant)).leaf_count==17
    @test lengths(parts(dormant))==frozen
    @test !any(n->MTG.symbol(n)==:Spike,parts(dormant))
    @test count(n->MTG.symbol(n)==:Spike,parts(fertile))==1
    @test isequal(event_table(dormant),ev)
    @test all(n->n[:Senescence]==0,blades(parts(dormant)))
    advance_to!(dormant,12.)
    @test all(n->n[:Senescence]==1,blades(parts(dormant)))
    @test lengths(parts(dormant))==frozen
    advance_to!(dormant,14.)
    stalks=parts(dormant)
    @test !isempty(stalks)
    @test all(n->MTG.symbol(n)==:Internode,stalks)
    @test lengths(parts(retained))==frozen
    @test only(summary_table(dormant)).leaf_count==17
    @test isequal(event_table(dormant),event_table(generate_plant(p;stage=14,seed=2026)))
end
