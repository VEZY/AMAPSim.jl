using Test, AMAPSim, TOML
include(joinpath(@__DIR__, "..", "scripts", "dossier.jl"))
const D = CalibrationDossier

@testset "Evidence completeness and recalibration" begin
    mktempdir() do root
        origin = joinpath(pkgdir(AMAPSim),"examples","profiles")
        for species in ("maize","coffee","pb121","cacao","oil")
            src = joinpath(origin,species*".toml")
            dir = joinpath(root,species)
            D.init(src,dir)
            @test_throws ErrorException D.init(src,dir)
            @test_throws ErrorException D.audit(dir)
            ledger = joinpath(dir,"decisions.toml")
            spec = TOML.parsefile(ledger)
            spec["scope"]="Synthetic audit test"
            for d in spec["decision"]
                merge!(d,Dict("source"=>"test", "why"=>"coverage", "limit"=>"test only",
                              "method"=>"assumed", "confidence"=>"low"))
            end
            save()=open(io->TOML.print(io,spec;sorted=true),ledger,"w")
            file=joinpath(dir,"data","fixture.csv")
            write(file,"1")
            spec["files"]=["data/fixture.csv"]
            save()
            x=D.review(dir;record=true)
            @test length(x.entries)>length(inspect_profile(src).parameters)
            @test D.review(dir).hashes==x.hashes
            @test !isempty(sprint(io->D.appendix(io,dir)))
            write(file,"2")
            @test_throws ErrorException D.review(dir)
            @test_throws ErrorException D.localfile(dir,"../coffee/coffee.toml")
            d=pop!(spec["decision"])
            save()
            @test_throws ErrorException D.audit(dir)
            push!(spec["decision"],d,d)
            save()
            @test_throws ErrorException D.audit(dir)
            pop!(spec["decision"])
            d["method"]="fitted"
            save()
            @test_throws ErrorException D.audit(dir)
            merge!(d,Dict("workflow"=>"external","stage"=>"juvenile","observable"=>"projected W/H",
                          "uncertainty"=>"0.4 to 0.6","evidence"=>["data/fixture.csv"]))
            save()
            @test_throws ErrorException D.audit(dir)
            d["method"]="image"
            save()
            @test haskey(D.audit(dir).hashes,"data/fixture.csv")
            d["uncertainty"]=""
            save()
            @test_throws ErrorException D.audit(dir)
            delete!(d,"workflow")
            save()
            @test_throws ErrorException D.audit(dir)
            d["method"]="assumed"
            save()
            parent=joinpath(dir,"data","parent.fpa")
            lines=readlines(parent)
            lines[2]="Different baseline"
            write(parent,join(lines,"\n")*"\n")
            @test_throws ErrorException D.audit(dir)
        end
    end
end

@testset "First report and declared geometry differences" begin
    mktempdir() do root
        dir=joinpath(root,"case")
        D.init(joinpath(pkgdir(AMAPSim),"examples","profiles","coffee.toml"),dir)
        file=joinpath(dir,"decisions.toml")
        spec=TOML.parsefile(file)
        spec["scope"]="Synthetic comparison"
        spec["report"]="report.md"
        for d in spec["decision"]
            merge!(d,Dict("source"=>"test","why"=>"coverage","limit"=>"test only",
                          "method"=>"assumed","confidence"=>"low"))
        end
        p=read_profile(joinpath(dir,"coffee.toml"))
        key="organs.Axis.branch.upturn_deg"
        write_profile(joinpath(dir,"trial.toml"),with_parameter(p,key,42.))
        spec["view"]=[Dict("profile"=>"trial.toml","why"=>"posture","changes"=>[key])]
        save()=open(io->TOML.print(io,spec;sorted=true),file,"w")
        save()
        content=sprint(io->D.appendix(io,dir))
        @test occursin("trial.toml",content)
        @test_throws ErrorException D.review(dir;record=true)
        write(joinpath(dir,"report.md"),content)
        @test haskey(D.review(dir;record=true).hashes,"report.md")
        spec["view"][1]["changes"]=["organs.Axis.branch.pair_error_deg"]
        save()
        @test_throws ErrorException D.audit(dir)
    end
end
