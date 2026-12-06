# Qt writes the current editor configuration separately from the numerical model.
function _cfg_custom_record(c)
    if !isempty(c.qt_record)
        fields = split(c.qt_record)
        c.production > 0 && (fields[2] = string(c.production-1))
        return join(fields, " ")
    end
    for (name, index) in _CFG_AXIS_WIDGETS
        index == c.axis && return "-1 -1 -1 $name"
    end
    for (name, indices) in _CFG_SHOOT_WIDGETS
        shoot = findfirst(==(c.axis), indices)
        isnothing(shoot) || return "-1 -1 $(shoot-1) $name"
    end
    for widgets in (_CFG_ZONE_WIDGETS, _CFG_GLOBAL_WIDGETS), (name, law) in widgets
        law in c.laws && return "$(c.zone-1) $(c.production-1) -1 $name"
    end
    return nothing
end

function _cfg_text(d)
    table = d.reference_columns
    header = table isa CFGTable ? copy(table.header) : ones(Int,16)
    switches = [Int(!(s.key in d.disabled_branch_sections)) for s in _BRANCH_SWITCHES]
    header[[1,2,5,6,7,8,9,10]] = switches[1:8]
    io = IOBuffer()
    println(io, "#Parameter configuration file Version 2")
    println(io, join(header[1:13], " "))
    println(io, join(header[14:16], " "))
    laterals = d.parameters.lateral_productions
    println(io, length(laterals))
    for (p, lp) in pairs(laterals)
        families = (:delayed,:immediate,:cycle_delayed,:traumatic)
        flags = [Int(!((p,f) in d.disabled_mechanisms)) for f in families]
        append!(flags, (Int(!((p,z) in d.disabled_zones)) for z in 1:2))
        append!(flags, (get(d.branch_states,(p,f),f === :delayed ? 3 : 2)-1 for f in families))
        push!(flags, Int(!(p in d.simple_productions)))
        append!(flags, Int.(lp.branching_models))
        println(io, join(flags, " "))
    end
    println(io, last(switches))
    println(io, Int(d.metamorphosis_mode === :semi_markov), " ", clamp(round(Int,_growth_value(d,99,1)),1,5))
    println(io, length(d.labels))
    for (age,label) in sort!(collect(d.labels); by=first)
        println(io, age, " ", label)
    end
    columns = table isa CFGTable ? filter(c->!c.automatic,table.columns) :
        [CFGColumn(rule_name(only(s for s in RULES if s.index == i)),0,0,Symbol[],i) for i in something(table,Int[])]
    records = String[]
    for c in columns
        record = _cfg_custom_record(c)
        isnothing(record) || push!(records, "$record $(c.title)")
    end
    println(io, length(records))
    foreach(line -> println(io,line), records)
    return take!(io)
end

function _fpa_bundle(d)
    io = IOBuffer()
    stem = splitext(basename(d.filename))[1]
    ZipArchives.ZipWriter(io) do archive
        ZipArchives.zip_newfile(archive, stem*".fpa"; compress=true)
        write(archive, _effective_branch_draft(d).bytes)
        ZipArchives.zip_newfile(archive, stem*".cfg"; compress=true)
        write(archive, _cfg_text(d))
    end
    return take!(io)
end

function _open_fpa_bundle(bytes)
    archive = ZipArchives.ZipReader(bytes)
    names = collect(ZipArchives.zip_names(archive))
    fpas = filter(n -> endswith(lowercase(n),".fpa"), names)
    length(fpas) == 1 || throw(ArgumentError("Choose a ZIP containing one FPA and its matching CFG."))
    fpa = only(fpas)
    cfgs = filter(n -> lowercase(n) == lowercase(splitext(fpa)[1]*".cfg"), names)
    length(cfgs) == 1 || throw(ArgumentError("The ZIP must contain a CFG with the same base name as the FPA."))
    d = AxisDraft(ZipArchives.zip_readentry(archive,fpa),basename(fpa))
    return _axis_import_cfg(d,ZipArchives.zip_readentry(archive,only(cfgs)))
end
