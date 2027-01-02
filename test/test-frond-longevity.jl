@testitem "Pinnate green age integrates exposure after opening across calendar intervals" begin
    using TOML
    import MultiScaleTreeGraph as M
    G=AMAPSim.PinnateGeometry
    file=joinpath(pkgdir(AMAPSim),"examples","profiles","pb121.toml")
    doc=TOML.parsefile(file)
    leaf=only(doc["templates"])["organs"]["Leaf"]
    readmodel()=read_profile(IOBuffer(sprint(io->TOML.print(io,doc)));source=file)
    leaf["cohort"]["model"]="AMAPSim.UniformCrown@2"
    leaf["cohort"]["rank_at_full_opening"]=true
    leaf["shape"]["crown_size"]=40
    base=readmodel()
    leaf["frond_longevity"]=Dict("model"=>"AMAPSim.FrondLongevity@1","green_duration"=>1.5,
        "ageing_times"=>[0.,7.,8.,9.],"ageing_rates"=>[1.,2.,0.,1.])
    pr=readmodel()
    @test "AMAPSim.FrondLongevity@1" in available_models(:Leaf)
    @test read_profile(IOBuffer(sprint(io->write_profile(io,pr)));source=file).models==pr.models
    path="organs.Leaf.frond_longevity."
    @test_throws DomainError with_parameter(pr,path*"green_duration",0.)
    for ts in (Float64[],[0.],[1.,2.,3.,4.],[0.,1.,1.,2.],[0.,2.,1.,3.],[0.,2.,3.,Inf])
        @test_throws ArgumentError with_parameter(pr,path*"ageing_times",ts)
    end
    for rs in ([1.,1.],[1.,-1.,1.,1.],[true,false,true,false])
        @test_throws ArgumentError with_parameter(pr,path*"ageing_rates",rs)
    end
    law=pr.models.frond_longevity
    @test G.green_age(law,5.,4.)==0.
    @test G.green_age(law,6.,10.)==4.
    @test G.green_age(law,7.5,8.5)==1.
    @test G.green_age(law,8.,9.)==0.
    @test G.green_age(law,9.,12.)==3.
    @test G.green_age(law,7.25,8.)==law.green_duration
    tree(pr)=generate_plant(pr;stage=0,seed=2026)
    p=tree(pr)
    previous=Set{Int}(); expired=Set{Int}()
    for t in (6.,7.,7.6,8.,8.5,9.,9.9,10.)
        advance_to!(p,t)
        z=G.state(p)
        alive=Set(f.site for f in z.fronds if f.rank<=z.retained)
        @test alive==Set(f.site for f in z.fronds if G.green_age(law,f.rank_time,z.time)<law.green_duration)
        @test isempty(intersect(expired,alive))
        union!(expired,setdiff(previous,alive))
        empty!(previous)
        union!(previous,alive)
        @test all(f->0<=f.u<=1,z.fronds)
    end
    direct=tree(pr); advance_to!(direct,10.)
    @test G.state(p)==G.state(direct)
    old=tree(base);advance_to!(old,10.)
    @test isequal(event_table(p),event_table(old))
    @test G.state(old).retained==40
    @test count(f->f.rank==0,G.state(p).fronds)==3
    nodes=M.traverse(profile_geometry(p;bending=:prescribed),identity)
    live=filter(x->M.symbol(x)==:Leaf,nodes)
    @test all(x->0<=x[:GreenAge]<1.5,live)
    @test all(x->x[:GreenAge]==0,filter(x->x[:Rank]==0,live))
    leaf["pruning"]=Dict("model"=>"AMAPSim.FrondPruning@1","prune_at"=>[90],"keep_open"=>[2])
    cut=tree(readmodel());advance_to!(cut,10.)
    @test G.state(cut).retained==7
    # A very short lifetime may remove all ranked fronds, leaving spears.
    short=tree(with_parameter(pr,path*"green_duration",.001));advance_to!(short,10.)
    @test G.state(short).retained==0
    @test all(f->isfinite(f.u),G.state(short).fronds)
    @test count(x->M.symbol(x)==:Leaf,M.traverse(profile_geometry(short;bending=:prescribed),identity))==3
end
