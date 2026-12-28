"""Audit one FPA-backed AMAPSim profile without changing the model or growing a plant."""
module CalibrationDossier

using AMAPSim, SHA, TOML

const METHODS = ("measured","derived","fitted","literature","image","transferred","assumed")
digest(path) = bytes2hex(open(sha256,path))

function localfile(dir, name)
    name isa AbstractString && !isabspath(name) && !(".." in splitpath(name)) ||
        error("Use a relative path inside the dossier: $name")
    path = joinpath(dir,name)
    isfile(path) && !(".." in splitpath(relpath(realpath(path),realpath(dir)))) ||
        error("Missing or external file: $name")
    return path
end

"""Return effective values, including model selections, implicit defaults and changed FPA lines."""
function inventory(dir, spec)
    path = localfile(dir,spec["profile"])
    info = inspect_profile(path)
    fpa = info.architecture.source
    endswith(lowercase(fpa),".fpa") || error("This audit targets FPA-backed profiles")
    src = localfile(dirname(path), fpa)
    entries = Dict("architecture" => (value=string(fpa," · ",info.architecture.products),
        unit="", origin="", source=info.architecture.sha256))
    for r in info.parameters
        slot = first(rsplit(r.path,'.';limit=2))
        entries[slot*".model"] = (value=string(r.model), unit="", origin="", source="")
        entries[r.path] = (value=string(r.value), unit=string(something(r.unit,"")),
                            origin=r.origin, source=r.source)
    end
    if haskey(spec,"parent_fpa")
        parent = readlines(localfile(dir,spec["parent_fpa"]))
        current = readlines(src)
        length(current)==length(parent) ||
            error("Different FPA layouts. Establish a matching baseline before line comparison.")
        for i in eachindex(parent)
            current[i]==parent[i] && continue
            entries["architecture.line.$i"] = (value=parent[i]*" → "*current[i],unit="",origin="",source="")
        end
    end
    return entries, relpath(src,dir)
end

"""Copy a starting profile into a new directory. No source file or existing dossier is changed."""
function init(source, dest)
    p = read_profile(source)
    fpa = inspect_profile(p).architecture.source
    endswith(lowercase(fpa),".fpa") || error("Expected an FPA-backed profile")
    ispath(dest) && error("Choose a new directory. Existing dossiers are never overwritten.")
    base = basename(source)
    mkpath(dirname(abspath(dest)))
    mktempdir(dirname(abspath(dest))) do tmp
        work = joinpath(tmp,"case")
        mkpath(joinpath(work,"data"))
        mkpath(joinpath(work,"figures"))
        mkpath(joinpath(work,"results"))
        mkpath(dirname(joinpath(work,fpa)))
        src = localfile(dirname(abspath(source)),fpa)
        cp(src,joinpath(work,fpa);follow_symlinks=true)
        cp(src,joinpath(work,"data","parent.fpa");follow_symlinks=true)
        write_profile(joinpath(work,base),p)
        spec = Dict{String,Any}("profile"=>base,"parent_fpa"=>"data/parent.fpa",
            "scope"=>"","access"=>"private","files"=>String[])
        fields,_ = inventory(work,spec)
        spec["decision"] = [Dict("paths"=>[key], "method"=>"", "source"=>"", "why"=>"",
            "confidence"=>"", "limit"=>"", "evidence"=>String[]) for key in sort!(collect(keys(fields)))]
        open(io->TOML.print(io,spec;sorted=true),joinpath(work,"decisions.toml"),"w")
        mv(work,dest)
    end
    return dest
end

function required(record, key)
    v=get(record,key,nothing)
    v isa String && !isempty(strip(v)) || error("Missing $key in $(get(record,"paths","dossier"))")
    v
end

"""Resolve the ledger. An assumption is allowed. An unreviewed parameter is not."""
function audit(dir)
    spec=TOML.parsefile(localfile(dir,"decisions.toml"))
    required(spec,"scope")
    required(spec,"access") in ("public","private","restricted") || error("Unknown access status")
    entries,fpa=inventory(dir,spec)
    files=Set{String}(["decisions.toml",spec["profile"],fpa])
    haskey(spec,"parent_fpa") && push!(files,spec["parent_fpa"])
    union!(files,get(spec,"files",String[]))
    for trial in get(spec,"view",[])
        other=required(trial,"profile")
        required(trial,"why")
        view,source=inventory(dir,Dict("profile"=>other))
        original=filter(kv->!startswith(first(kv),"architecture.line."),entries)
        view["architecture"]==original["architecture"] || error("The view changes the architecture: $other")
        keys(view)==keys(original) || error("The view changes available fields: $other")
        changed=Set(k for k in keys(original) if view[k].value!=original[k].value)
        !isempty(changed) && changed==Set(trial["changes"]) ||
            error("Different view changes in $other: $(sort!(collect(changed)))")
        push!(files,other,source)
    end
    seen=Set{String}()
    for d in spec["decision"]
        for k in ("why","source","limit")
            required(d,k)
        end
        method=required(d,"method")
        method in METHODS || error("Unknown evidence method: $method")
        level=required(d,"confidence")
        level in ("low","medium","high") || error("Unknown confidence: $level")
        method=="assumed" && level!="low" && error("Assumptions require low confidence")
        paths=d["paths"]
        paths isa Vector && !isempty(paths) || error("Choose at least one path")
        for path in paths
            haskey(entries,path) || error("Unknown decision path: $path")
            path in seen && error("Duplicate decision for $path")
            push!(seen,path)
            entries[path].origin=="unspecified" && error("Declare profile provenance for $path")
        end
        evidence = get(d,"evidence",String[])
        evidence isa Vector || error("evidence must be a list of relative files")
        workflow = get(d,"workflow","local")
        workflow in ("local","external") || error("Unknown workflow for $paths")
        if workflow == "external"
            method == "image" || error("Only an image observation may use the external workflow")
            for key in ("stage","observable","uncertainty")
                required(d,key)
            end
            any(f -> startswith(f,"data/") &&
                lowercase(splitext(f)[2]) in (".csv",".toml",".tsv",".md",".txt"),evidence) ||
                error("An external observation needs a measurement or source note in data/ for $paths")
        elseif method in ("image","fitted")
            any(f->lowercase(splitext(f)[2]) in (".png",".jpg",".jpeg",".svg",".pdf"),evidence) ||
                error("A fit or image needs a figure for $paths")
            any(f->endswith(f,".jl"),evidence) || error("Missing Julia analysis for $paths")
            any(f->startswith(f,"data/"),evidence) || error("Missing source or access record for $paths")
        end
        union!(files,evidence)
    end
    missing=setdiff(keys(entries),seen)
    isempty(missing) || error("Undocumented parameters: $(join(sort!(collect(missing)),", "))")
    hashes=Dict(f=>digest(localfile(dir,f)) for f in files)
    return (;spec,entries,hashes)
end

"""Write a new review snapshot only on explicit request. Check file identities on later runs."""
function review(dir; record=false)
    a=audit(dir)
    if haskey(a.spec,"report")
        report=required(a.spec,"report")
        a.hashes[report]=digest(localfile(dir,report))
    end
    path=joinpath(dir,"review.toml")
    if record
        islink(path) && error("Refusing to write a symbolic link")
        mktemp(dir) do tmp,io
            TOML.print(io,Dict("sha256"=>a.hashes, "julia"=>string(VERSION),
                "amapsim"=>string(pkgversion(AMAPSim)));sorted=true)
            close(io)
            mv(tmp,path;force=true)
        end
    else
        ref=TOML.parsefile(localfile(dir,"review.toml"))["sha256"]
        changed=sort!([k for k in union(keys(ref),keys(a.hashes)) if get(ref,k,"")!=get(a.hashes,k,"")])
        isempty(changed) || error("Review changed files: $(join(changed,", "))")
    end
    println(length(a.entries)," decisions covered, ",length(a.hashes)," files checked.")
    return a
end

function appendix(io,dir; title="Decision record")
    a=audit(dir)
    println(io,"\n## ",title,"\n\n",a.spec["scope"],"\n")
    for v in get(a.spec,"view",[])
        println(io,"[",v["profile"],"](",v["profile"],") — ",v["why"],"\n")
    end
    for d in a.spec["decision"]
        println(io,"### ",d["why"],"\n\n**",d["method"]," · ",d["confidence"],"** — ",d["source"],"\n")
        println(io,d["limit"],"\n")
        if get(d,"workflow","local") == "external"
            println(io,d["stage"]," · ",d["observable"]," · ",d["uncertainty"],"\n")
        end
        for k in d["paths"]
            e=a.entries[k]
            value=length(e.value)>145 ? "["*k*"]("*a.spec["profile"]*")" : "`"*e.value*"`"
            println(io,"- `",k,"`  ",value," ",e.unit,isempty(e.origin) ? "" : " ("*e.origin*")")
        end
        println(io)
        for f in get(d,"evidence",String[])
            println(io,"[",basename(f),"](",f,")  ")
        end
        println(io)
    end
end

function cli(args)
    if length(args)==3 && args[1]=="init"
        init(args[2],args[3])
    elseif length(args)==2 && args[1]=="paths"
        dir=args[2]
        entries,_=inventory(dir,TOML.parsefile(localfile(dir,"decisions.toml")))
        foreach(println,sort!(collect(keys(entries))))
    elseif length(args)==2 && args[1] in ("check","record")
        review(args[2];record=args[1]=="record")
    else
        error("Use init PROFILE NEW_DIR, paths DIR, record DIR or check DIR")
    end
end
end

if abspath(PROGRAM_FILE)==@__FILE__
    CalibrationDossier.cli(ARGS)
end
