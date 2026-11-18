# Diagnostic branch only. Run the public AMAPSim recipe, with exact public sources.
using Pkg, TOML, SHA, Dates
const AMAP_SHA = ENV["AMAP_APP_SHA"]
const GEOM_SHA = "1e00511430def53c2a24790f4a8b9a57aa39fac2"
const PSE_SHA = "1eec4bd5407d2d8f6f31894df87cddd4416a9cba"
const WORKSPACE = realpath(ENV["GITHUB_WORKSPACE"])
const SOURCE = joinpath(WORKSPACE, "scientific", "AMAPSim")
const ENGINE = joinpath(WORKSPACE, "scientific", "PlantSimEngine")
const GEOMETRY = joinpath(WORKSPACE,"scientific","PlantGeom")
const RECIPE = joinpath(SOURCE, "benchmark", "juliac")
const BUILD = RECIPE
const APP = joinpath(RECIPE, "app")
const OUT = abspath(ENV["AMAP_EVIDENCE"])
mkpath(OUT)
phase(name) = open(joinpath(OUT,"phase.toml"),"w") do io
    TOML.print(io,Dict("phase"=>name,"utc"=>string(now(UTC))))
end
save(path, value) = open(path,"w") do io
    TOML.print(io,value)
end
function exact_checkout(path, sha)
    strip(read(`git -C $path rev-parse HEAD`,String)) == sha || error("Wrong scientific checkout.")
end
exact_checkout(SOURCE, AMAP_SHA)
exact_checkout(ENGINE, PSE_SHA)
exact_checkout(GEOMETRY, GEOM_SHA)
occursin(r"^[0-9a-f]{40}$",AMAP_SHA) || error("Pass an exact public app SHA.")
function rows(manifest)
    deps=TOML.parsefile(manifest)["deps"]
    return Dict(name=>deepcopy(only(entries)) for (name,entries) in deps)
end
function science(manifest)
    available=rows(manifest)
    pending=["AMAPSim","PlantSimEngine","PlantGeom","Dates","Random","Serialization","SHA"]
    selected=Dict{String,Any}()
    while !isempty(pending)
        name=pop!(pending)
        haskey(selected,name) && continue
        haskey(available,name) || error("Missing scientific dependency: $name")
        row=available[name]
        dependencies=get(row,"deps",String[])
        append!(pending, dependencies isa AbstractDict ? collect(keys(dependencies)) : dependencies)
        if haskey(row,"path")
            row["path"]=normpath(joinpath(dirname(manifest),row["path"]))
        end
        # Pkg serializes dependency edges as names when every UUID is present,
        # and as name=>UUID tables otherwise. Compare their identical graph.
        for field in ("deps","weakdeps")
            edges=get(row,field,nothing)
            if edges isa AbstractVector
                row[field]=Dict(dependency=>available[dependency]["uuid"] for dependency in edges)
            end
        end
        # Source kind may become a path in the compiler's temporary environment.
        # All exact scientific source trees are checked independently below.
        if name in ("AMAPSim","PlantSimEngine","PlantGeom")
            expected=name=="AMAPSim" ? SOURCE : name=="PlantSimEngine" ? ENGINE : GEOMETRY
            if haskey(row,"path")
                assert_same_runtime_sources(row["path"],expected)
            else
                reference="HEAD^{tree}"
                expected_tree=strip(read(`git -C $expected rev-parse $reference`,String))
                get(row,"git-tree-sha1","")==expected_tree || error("Wrong scientific package source tree.")
            end
            for field in ("path","repo-url","repo-rev","git-tree-sha1")
                pop!(row,field,nothing)
            end
        end
        selected[name]=row
    end
    return selected
end
function runtime_sources(path)
    selected=Dict{String,String}()
    for component in ("src","ext")
        directory=joinpath(path,component)
        isdir(directory) || continue
        for (directory,_,files) in walkdir(directory), name in files
            endswith(name,".jl") || continue
            file=joinpath(directory,name)
            selected[relpath(file,path)]=bytes2hex(sha256(read(file)))
        end
    end
    selected["Project.toml"]=bytes2hex(sha256(read(joinpath(path,"Project.toml"))))
    return selected
end
assert_same_runtime_sources(actual, expected) =
    runtime_sources(actual)==runtime_sources(expected) || error("Scientific runtime source drift.")
function pin_project(project)
    file=joinpath(project,"Project.toml")
    data=TOML.parsefile(file)
    data["sources"]["PlantSimEngine"]=Dict("url"=>"https://github.com/VirtualPlantLab/PlantSimEngine.jl","rev"=>PSE_SHA)
    data["sources"]["AMAPSim"]=Dict("path"=>SOURCE)
    data["sources"]["PlantGeom"]=Dict("url"=>"https://github.com/VEZY/PlantGeom.jl","rev"=>GEOM_SHA)
    save(file,data)
end
function copy_manifest(source, target)
    data=TOML.parsefile(source)
    for entries in values(data["deps"]), row in entries
        haskey(row,"path") || continue
        row["path"]=normpath(joinpath(dirname(source),row["path"]))
    end
    save(target,data)
end
function prepare_environments()
    phase("before-exact-environment-resolution")
    # A hosted runner can start with an empty depot; resolve needs General.
    Pkg.Registry.add("General")
    pin_project(BUILD); pin_project(APP)
    Pkg.activate(APP)
    Pkg.resolve()
    Pkg.instantiate(;allow_autoprecomp=false)
    copy_manifest(joinpath(APP,"Manifest.toml"),joinpath(BUILD,"Manifest.toml"))
    Pkg.activate(BUILD)
    Pkg.resolve()
    Pkg.instantiate(;allow_autoprecomp=false)
    # Actual resolution, rather than a fabricated project hash or Pkg status.
    for (label,project) in (("build",BUILD),("app",APP)), filename in ("Project.toml","Manifest.toml")
        cp(joinpath(project,filename),joinpath(OUT,label*"-"*filename);force=true)
    end
    app_graph=science(joinpath(APP,"Manifest.toml"))
    build_graph=science(joinpath(BUILD,"Manifest.toml"))
    differences=Dict(name=>Dict("app"=>get(app_graph,name,Dict("absent"=>true)),
        "build"=>get(build_graph,name,Dict("absent"=>true)))
        for name in union(keys(app_graph),keys(build_graph))
        if get(app_graph,name,nothing)!=get(build_graph,name,nothing))
    save(joinpath(OUT,"scientific-graph-differences.toml"),differences)
    isempty(differences) || error("Build and app scientific dependency graphs differ; exact entries archived.")
    save(joinpath(OUT,"common-scientific-graph.toml"),science(joinpath(APP,"Manifest.toml")))
    save(joinpath(OUT,"source-pins.toml"),Dict("AMAPSim"=>AMAP_SHA,"PlantSimEngine"=>PSE_SHA,"PlantGeom"=>GEOM_SHA,
        "Julia"=>string(VERSION),"app_and_build_science_equal"=>true))
    phase("environment-resolution-returned")
end
function verify_compiler(receipt)
    observations=TOML.parsefile(joinpath(OUT,"compiler-verification-input.toml"))
    count=0
    expected=science(joinpath(APP,"Manifest.toml"))
    for item in get(observations,"observations",Any[])
        get(item,"is_safe_compiler",false) || continue
        get(item,"safe",false) && get(item,"generic",false) && get(item,"no_L",false) ||
            error("The actual compiler flags were not stock safe/generic/no-L.")
        science(item["manifest"])==expected || error("Actual compiler scientific dependency drift.")
        count+=1
    end
    count>0 || error("No actual compiler Project/Manifest and CLI captured.")
    save(joinpath(OUT,"compiler-science-verified.toml"),Dict("verified"=>true,"actual_compilers"=>count))
end
function qualification()
    VERSION==v"1.13.4" || error("This diagnostic requires Julia1.13.4.")
    phase("before-public-package-load")
    Base.pkgversion(JuliaC)==v"0.3.12" || error("Wrong JuliaC version.")
    assert_same_runtime_sources(pkgdir(PlantSimEngine),ENGINE)
    assert_same_runtime_sources(pkgdir(AMAPSim),SOURCE)
    assert_same_runtime_sources(pkgdir(PlantGeom),GEOMETRY)
    science(joinpath(APP,"Manifest.toml"))==science(joinpath(BUILD,"Manifest.toml")) ||
        error("Scientific dependency drift before build.")
    phase("before-public-ordinary-checks")
    DownstreamAMAPSimChecks.run_checks()
    phase("before-public-build_amapsim")
    logfile=joinpath(OUT,"compile.log")
    finished=joinpath(OUT,"compile-finished")
    monitor=joinpath(WORKSPACE,"ci","amap_native_monitor.py")
    receipt=joinpath(OUT,"compiler-monitor.json")
    process=open(joinpath(OUT,"monitor.log"),"w") do io
        run(pipeline(`python3 $monitor --parent $(getpid()) --log $logfile --finished $finished --receipt $receipt --errors 3 --seconds 4800`;
            stdout=io,stderr=io);wait=false)
    end
    artifact=try
        open(logfile,"w") do io
            redirect_stdio(stdout=io,stderr=io) do
                build_amapsim(destination=ENV["AMAP_EVIDENCE_BUNDLE"])
            end
        end
    finally
        write(finished,"The public build returned or threw.\n")
        wait(process)
    end
    isfile(artifact.executable) || error("No real executable was produced.")
    run(`python3 $monitor --verify-receipt $receipt --verification $(joinpath(OUT,"compiler-verification-input.toml"))`)
    verify_compiler(receipt)
    save(joinpath(OUT,"build-result.toml"),Dict("executable"=>artifact.executable,"directory"=>artifact.directory))
    phase("before-public-check_native")
    result=open(joinpath(OUT,"qualification.log"),"w") do io
        redirect_stdio(stdout=io,stderr=io) do
            DownstreamAMAPSimNativeChecks.check_native(artifact.executable)
        end
    end
    phase("public-check_native-returned")
    save(joinpath(OUT,"native-check.toml"),Dict("passed"=>true,"plants"=>result.plants,
        "steps"=>result.steps,"outputs"=>String(result.outputs),"profile"=>String(result.profile),
        "bytes"=>result.bytes,"sha256"=>result.sha256,"objects"=>result.work.objects,
        "internodes"=>result.work.internodes,"newborns"=>length(result.work.newborn_ids)))
    # The unchanged AMAP @main emits all 17 checkpoints in one invocation.
    DownstreamAMAPSimRecords.write_ordinary_records(joinpath(OUT,"ordinary.records");
        nplants=1,steps=16,outputs=:all,increment=.5,seed=1)
    open(joinpath(OUT,"native.records"),"w") do io
        run(pipeline(Cmd([artifact.executable]);stdout=io))
    end
    read(joinpath(OUT,"ordinary.records"))==read(joinpath(OUT,"native.records")) ||
        error("Complete ordinary/native AMAP records differ.")
    assert_same_runtime_sources(pkgdir(PlantSimEngine),ENGINE)
    assert_same_runtime_sources(pkgdir(AMAPSim),SOURCE)
    assert_same_runtime_sources(pkgdir(PlantGeom),GEOMETRY)
    save(joinpath(OUT,"completed.toml"),Dict("completed"=>true,"public_build_and_checker_returned"=>true,
        "native_pair_compared"=>true,"real_checkpoints"=>17,"native_development_steps"=>16,
        "plants"=>1,"increment"=>0.5,"seed"=>1,"outputs"=>"all","JuliaC"=>"0.3.12",
        "PSE"=>PSE_SHA,"AMAPSim"=>AMAP_SHA))
    phase("complete")
end
length(ARGS)==1 || error("Pass prepare or run.")
if ARGS[1]=="prepare"
    prepare_environments()
elseif ARGS[1]=="run"
    using AMAPSim, PlantSimEngine, PlantGeom, JuliaC
    include(joinpath(RECIPE,"downstream_amapsim_build.jl"))
    include(joinpath(RECIPE,"downstream_amapsim_checks.jl"))
    include(joinpath(RECIPE,"downstream_amapsim_native_checks.jl"))
    include(joinpath(RECIPE,"downstream_amapsim_records.jl"))
    qualification()
else
    error("Unknown mode.")
end
