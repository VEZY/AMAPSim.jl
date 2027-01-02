@testitem "Pinnate equilibrium and fresh tissue mass from sections" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as MTG
    import PlantGeom
    G = AMAPSim.PinnateGeometry
    file = joinpath(pkgdir(AMAPSim),"examples","profiles","oil.toml")
    doc = TOML.parsefile(file)
    leaf = only(doc["templates"])["organs"]["Leaf"]
    readmodel() = read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
    function plant(pr)
        p = generate_plant(pr;stage=0,seed=2026)
        advance_to!(p,1.)
        p
    end
    c = leaf["cohort"]
    c["model"] = "AMAPSim.PinnateCohorts@2"
    c["rank_at_full_opening"] = true
    c["tip_declinations_deg"] = fill(117.,length(c["join_profile"]))
    c["curvature_shape"] = 2.
    for ref in ("AMAPSim.RachisMechanics@2","AMAPSim.RachisSections@1","AMAPSim.RachisMass@1")
        @test ref in available_models(:Leaf)
    end
    mech=leaf["mechanics"]=Dict("model"=>"AMAPSim.RachisMechanics@2",
        "solver"=>"equilibrium","torsion_model"=>"polar","lever_source"=>"profile")
    @test_throws ArgumentError readmodel()
    leaf["rachis"]["mode"]="gravity"
    leaf["rachis"]["load_n_m"]=0.
    plain=plant(readmodel())
    mass=leaf["rachis_mass"]=Dict("model"=>"AMAPSim.RachisMass@1",
        "density_kg_m3"=>800.,"leaflet_mass_ratio"=>.7,"distribution"=>"volume")
    attach=Dict("model"=>"AMAPSim.PinnateAttachment@1","apex_rate"=>.3,"min_apex_ratio"=>.025,
        "excluded_diameter_m"=>0.,"base_width_m"=>.25,"base_thickness_m"=>.1,
        "junction_intercept_m"=>.01,"junction_slope"=>.012,"junction_aspect"=>.57,
        "distal_width_m"=>.003,"snag_dimensions_m"=>[.1,.2,.1])
    pop!(leaf,"attachment",nothing)
    @test_throws ArgumentError readmodel()
    leaf["attachment"]=attach
    sec=leaf["rachis_sections"]=Dict("model"=>"AMAPSim.RachisSections@1",
        "width_factors"=>[1.,2.,3.],"height_factors"=>ones(5))
    @test_throws ArgumentError readmodel()
    sec["width_factors"]=ones(5)
    sec["height_factors"]=fill(1.05,5length(c["rachis_profile"]))
    pr=readmodel()
    @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
    p=plant(pr)
    @test isequal(event_table(plain),event_table(p))
    @test profile_geometry(p;bending=:prescribed)[:Bending] === :prescribed
    @test_throws ArgumentError profile_geometry(p;bending=:planar)
    @test_throws DomainError with_parameter(pr,"organs.Leaf.rachis_mass.density_kg_m3",0.)
    @test_throws DomainError with_parameter(pr,"organs.Leaf.rachis_mass.leaflet_mass_ratio",-.2)
    if isdefined(PlantGeom,:axis_interval_volumes)
        m=pr.models
        cc,taper=G.crown_parameters(m)
        f=only(f for f in G.state(p).fronds if f.rank==1)
        function inputs(r,model,sp=m.rachis_sections)
            G.spatial_inputs(f,m.shape,r,taper;cohort=cc,attachment=m.attachment,
                mass_model=model,section_profile=sp)
        end
        a=inputs(m.rachis,m.rachis_mass)
        b=inputs(m.rachis,nothing,nothing)
        @test a.height≈1.05 .* b.height
        @test a.width==b.width
        v=PlantGeom.axis_interval_volumes(a.points;sections=a.sections,width=a.width,height=a.height)
        @test a.mass≈800 .* v
        @test sum(a.mass_left+a.mass_right)≈.7sum(a.mass)
        r=merge(m.rachis,(;load_n_m=4.))
        extra=inputs(r,m.rachis_mass)
        @test extra.mass_left==extra.mass_right==a.mass_right
        @test sum(extra.mass-a.mass)*a.gravity≈4f.rachis*f.scale^2*f.growth^2
        ref=inputs(m.rachis,merge(m.rachis_mass,(;distribution=:reference)))
        @test ref.mass!=a.mass && sum(ref.mass)≈sum(a.mass)
        @test ref.mass_left==a.mass_left
        opt=G.spatial(f,m.shape,m.rachis,:gravity,taper;cohort=cc,attachment=m.attachment,
            mechanics=m.mechanics,mass_model=m.rachis_mass,section_profile=m.rachis_sections)
        @test opt.equilibrium.residual<=1e-9
        @test sum(norm,diff(opt.points))≈f.rachis
        @test !isnothing(profile_geometry(p))
        mech["solver"]="incremental"
        @test isequal(event_table(plant(readmodel())),event_table(p))
    end
end
