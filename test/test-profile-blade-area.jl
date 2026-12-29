@testitem "Match simple blade area on selected physiological ages" begin
    using TOML
    include(joinpath(pkgdir(AMAPSim),"skills/amapsim-calibration/scripts/blades.jl"))
    @test "AMAPSim.AreaMatchedBlade@1" in available_models(:Leaf)
    path=joinpath(pkgdir(AMAPSim),"examples","profiles","coffee.toml")
    doc=TOML.parsefile(path)
    leaf=only(doc["templates"])["organs"]["Leaf"]
    load()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=path)
    ref=load()
    leaf["surface"]["model"]="AMAPSim.AreaMatchedBlade@1"
    for invalid in ([],[false],[0],[1,1],[1.0],[2,-1])
        leaf["surface"]["area_match_ages"]=invalid
        @test_throws ArgumentError load()
    end
    leaf["surface"]["area_match_ages"]=[2]
    if AMAPSim._supports_lamina_area()
        p=load()
        @test inspect_profile(p)==inspect_profile(read_profile(seekstart(write_profile(IOBuffer(),p));source=path))
        x=generate_plant(ref;seed=2026,stage=3)
        y=generate_plant(p;seed=2026,stage=3)
        history=event_table(x)
        for level in (:canopy,:full)
            before=CalibrationBlades.blade_area_budget(x;foliage_detail=level)
            after=CalibrationBlades.blade_area_budget(y;foliage_detail=level)
            old=Dict(r.node_id=>r for r in before)
            @test keys(old)==Set(r.node_id for r in after)
            @test any(r->r.physiological_age==2 && abs(r.relative_error)>1e-4,before)
            @test any(r->r.physiological_age!=2,before)
            @test all(r->r.target_m2==old[r.node_id].target_m2,after)
            @test all(r->r.physiological_age==2 ? abs(r.relative_error)<1e-7 :
                       r.mesh_m2==old[r.node_id].mesh_m2,after)
            @test isequal(event_table(y),history)
        end
    else
        @test_throws ArgumentError load()
    end
end
