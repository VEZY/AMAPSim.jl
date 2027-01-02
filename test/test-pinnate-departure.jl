@testitem "Pinnate site dimensions and lateral departure" begin
    using TOML, LinearAlgebra
    import PlantGeom
    import MultiScaleTreeGraph as MTG
    G=AMAPSim.PinnateGeometry
    function grow(pr)
        p=generate_plant(pr;stage=0,seed=2026)
        advance_to!(p,1.5)
        p
    end
    for name in ("oil","pb121")
        file=joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc=TOML.parsefile(file)
        leaf=only(doc["templates"])["organs"]["Leaf"]
        n=leaf["shape"]["sites"]
        readmodel()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
        a=grow(readmodel())
        d=leaf["departure"]=Dict("model"=>"AMAPSim.PetioleDeparture@1","bearing_offsets_deg"=>[0.],"lateral_peaks_deg"=>[0.])
        l=leaf["axial_lengths"]=Dict("model"=>"AMAPSim.PinnateLengths@1","rachis_factors"=>[1.],"petiole_factors"=>[1.])
        b=grow(readmodel())
        @test G.state(a)==G.state(b)
        for xs in ([-90.],[NaN],[90.],[1.,2.])
            d["lateral_peaks_deg"]=xs
            @test_throws ArgumentError readmodel()
        end
        d["lateral_peaks_deg"]=[0.]
        for xs in ([0.],[-1.],[1.,1.])
            l["petiole_factors"]=xs
            @test_throws ArgumentError readmodel()
        end
        fs=G.state(a).fronds
        i=last(fs).site
        bysite(v,x)=[j==i ? v : x for j in 1:n]
        l["petiole_factors"]=bysite(1.2,1.)
        l["rachis_factors"]=bysite(1.05,1.)
        d["bearing_offsets_deg"]=bysite(24.,0.)
        d["lateral_peaks_deg"]=bysite(-35.,0.)
        pr=readmodel()
        @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
        p=grow(pr)
        @test isequal(event_table(p),event_table(a))
        target=G.state(p).fronds
        @test target[1:end-1]==fs[1:end-1]
        f=last(target)
        @test f.site==i && f.origin==last(fs).origin
        @test f.petiole≈1.2last(fs).petiole
        @test f.rachis≈1.05last(fs).rachis
        @test f.azimuth≈last(fs).azimuth+deg2rad(24.)
        @test f.insertion_azimuth==last(fs).azimuth
        r=G.radial(f.azimuth)
        for enclosed in (0.,.3f.petiole)
            g=merge(f,(;enclosed))
            straight=G.petiole_path(merge(g,(;lateral_peak=0.)),r,16)
            left=G.petiole_path(merge(g,(;lateral_peak=-g.lateral_peak)),r,16)
            right=G.petiole_path(g,r,16)
            @test sum(norm,diff(right))≈g.petiole
            @test first(right)==g.origin
            @test last(diff(right))≈last(diff(straight))
            @test first(diff(right))≈first(diff(straight))
            @test last(right)[3]≈last(left)[3]
            @test last(right)[3]<last(straight)[3]
            lat=cross(G.UP,r)
            @test dot(last(right)-first(right),lat)<0.
            @test abs(dot(last(left)+last(right)-2first(right),lat))<1.e-9
        end
        for mode in (:prescribed,:gravity)
            mode===:gravity && !isdefined(PlantGeom,:axis_interval_volumes) && continue
            t=profile_geometry(p;bending=mode)
            node=only(t for t in MTG.traverse(t,identity) if MTG.symbol(t)==:Leaf && t[:Insertion]==i)
            @test node[:LateralPeakDeg]≈-35.
            @test node[:BearingDeg]≈mod(rad2deg(f.azimuth),360)
            for x in MTG.traverse(t,identity)
                PlantGeom.has_geometry(x) || continue
                @test all(v->all(isfinite,v),G.GB.coordinates(PlantGeom.refmesh_to_mesh(x)))
            end
        end
        advance_to!(p,1.7)
        advance_to!(a,1.7)
        u=only(t for t in G.state(p).fronds if t.site==i)
        v=only(t for t in G.state(a).fronds if t.site==i)
        @test u.rachis≈1.05v.rachis
        @test u.petiole≈1.2v.petiole
        @test isequal(event_table(p),event_table(a))
    end
end
