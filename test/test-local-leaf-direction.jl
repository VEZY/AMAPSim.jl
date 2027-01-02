@testitem "Local leaf chords preserve geometry, sides and emission history" begin
    using TOML, LinearAlgebra
    import MultiScaleTreeGraph as M
    @test "AMAPSim.LocalLeafDirection@1" in available_models(:Leaf)
    for (name,t) in (("coffee",4.),("cacao",12.5))
        file = joinpath(pkgdir(AMAPSim),"examples","profiles",name*".toml")
        doc = TOML.parsefile(file)
        leaf = only(doc["templates"])["organs"]["Leaf"]
        leaf["surface"]["placement"] = name=="coffee" ? "opposed" : "alternate"
        readmodel() = read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
        baseline = readmodel()
        leaf["orientation"] = Dict("model"=>"AMAPSim.LocalLeafDirection@1","direction_ages"=>[2],
            "chord_angles_deg"=>[20.,83.],"chord_rotations_deg"=>[10.,-35.],"direction_weights"=>[0.,2.])
        trial = readmodel()
        @test read_profile(IOBuffer(sprint(io->write_profile(io,trial)));source=file).models == trial.models
        for (k,v) in (("direction_ages",[1]),("direction_ages",[2,2]),("direction_ages",[2.2]),
                      ("chord_angles_deg",[0.,181.]),("chord_rotations_deg",[-91.,1.]),
                      ("direction_weights",[0.,0.]),("direction_weights",[-.2,1.]),
                      ("direction_weights",[true,true]),("direction_weights",[1.]))
            @test_throws ArgumentError with_parameter(trial,"organs.Leaf.orientation."*k,v)
        end
        function grow(pr)
            p=generate_plant(pr;seed=2050)
            advance_to!(p,t)
            p
        end
        p,q=grow(baseline),grow(trial)
        before=event_table(q)
        scene(p)=Dict(M.node_id(n)=>n for n in M.traverse(profile_geometry(p),identity))
        a,b,c=scene(p),scene(q),scene(q)
        @test isequal(event_table(p),before) && isequal(event_table(q),before)
        count=0
        for (id,n) in b
            M.symbol(n)==:Leaf && haskey(M.node_attributes(n),:VisualTip) || continue
            j=n[:BearerInternodeID]
            u=b[j][:VisualTip]-b[j][:VisualBase]
            if b[j][:PhysiologicalAge]!=2 || norm(u)<1e-10
                @test !haskey(M.node_attributes(n),:DirectionIndex)
                @test a[id][:VisualTip]==n[:VisualTip]
                continue
            end
            n[:LeafAge]>=trial.models.surface.flush_time || continue
            @test n[:DirectionIndex]==2
            @test n[:VisualTip]==c[id][:VisualTip]
            @test n[:VisualBase]==a[id][:VisualBase]
            v=n[:VisualTip]-n[:VisualBase]
            @test norm(v)≈norm(a[id][:VisualTip]-a[id][:VisualBase])
            f=normalize(u)
            @test dot(f,normalize(v))≈cosd(83.)
            right=cross(f,[0.,0.,1.])
            norm(right)>1e-10 || continue
            slot=name=="coffee" ? n[:WhorlSlot] : n[:BearerAxisInternodeIndex]
            @test sign(dot(right,v))==(isodd(slot) ? -1 : 1)
            @test dot(normalize(v),cross(normalize(right),f))≈sind(83.)*sind(-35.)
            count+=1
        end
        @test count>0
    end
end
