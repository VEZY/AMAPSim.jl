# Optional parts of a broadleaf profile. All scene distances are centimetres.
function _register_broadleaf_parts!(r)
    series(label,unit="ratio") = ModelParameterSpec(AbstractVector;unit,description=label)
    count(label,hi=100000) = ModelParameterSpec(Int;unit="count",minimum=1,maximum=hi,description=label)
    positive(label,unit="cm") = ModelParameterSpec(Float64;unit,minimum=nextfloat(0.),description=label)
    angle(label) = ModelParameterSpec(Float64;unit="deg",minimum=0.,maximum=180.,description=label)
    _profile_model!(r,"AMAPSim.RankTransition@1",ProfileModel{:transition,:rank},(
        ranks=series("Increasing basal internode indices","rank"),
        length_scales=series("Blade length factors by rank"),
        width_scales=series("Blade width factors by rank"),
        petiole_scales=series("Petiole length factors by rank"),
        rooted=ModelParameterSpec(Bool;default=false,
            description="Use the attachment rank on the main axis for all laterals"),
    ))
    _profile_model!(r,"AMAPSim.DividedBlade@1",ProfileModel{:division,:pinnate},(
        leaflet_pairs=count("Opposite pairs of lateral leaflets",64),
        terminal_share=ModelParameterSpec(Float64;unit="fraction", minimum=0.01, maximum=0.99,
            description="Fraction of blade length occupied by the terminal leaflet"),
        leaflet_aspect=positive("Leaflet width divided by length","ratio"),
        leaflet_spread_deg=angle("Angle of lateral leaflets from rachis in plan view"),
        leaflet_drop_deg=angle("Declination along a leaflet"),
    ))
    _profile_model!(r,"AMAPSim.SympodialLeader@1",ProfileModel{:leader,:sympodium},(
        relay_production=count("Index of the lateral production taking over the leader"),
    ))
    raceme=(
        fruit_count=count("Number of fruits at full development",128),
        fruit_diameter_cm=positive("Mature fruit equatorial diameter"),
        fruit_aspect=positive("Fruit height divided by equatorial diameter","ratio"),
        stalk_cm=positive("Arc length of the supporting inflorescence axis"),
        cluster_delay=ModelParameterSpec(Float64;unit="development_time",minimum=0.,
            description="Delay from bearer emission (or later relay birth) to stalk emergence"),
        filling_time=positive("Duration of fruit expansion","development_time"),
        fruit_lag=ModelParameterSpec(Float64;unit="development_time",minimum=0.,
            description="Interval between adjacent fruits"),
    )
    _profile_model!(r,"AMAPSim.RankedCluster@1",ProfileModel{:cluster,:raceme},(;
        first_cluster_rank=count("First main-axis internode bearing a fruit cluster"),
        rank_interval=count("Number of main-axis internodes between clusters"),
        raceme...,
    ))
    orientation(label)=ModelParameterSpec(Float64;unit="deg",minimum=-360.,maximum=360.,description=label)
    _profile_model!(r,"AMAPSim.RelayCluster@1",ProfileModel{:cluster,:relay},(;
        cluster_azimuth_deg=orientation("First cluster direction from +X"),
        cluster_step_deg=orientation("Azimuth change between consecutive sympodial units"),
        raceme...,
    ))
end

function _check_broadleaf_parts(models)
    relay = haskey(models,:leader)
    if haskey(models,:cluster)
        haskey(models.cluster,:cluster_step_deg)==relay ||
            throw(ArgumentError("Use RelayCluster with SympodialLeader and RankedCluster otherwise"))
    end
    relay && haskey(models,:head) &&
        throw(ArgumentError("A solitary terminal head cannot be used with a continuing leader"))
    relay && haskey(models,:transition) && models.transition.rooted &&
        throw(ArgumentError("Choose either a cumulative leader rank or a rooted transition"))
    if haskey(models,:transition)
        haskey(models.shape,:blade_length_cm) || throw(ArgumentError(
            "RankTransition requires ExpandingBlade to preserve measured SimpleLeaf lengths"))
        t=models.transition
        _check_series(t.ranks,"ranks")
        all(x->x isa Integer,t.ranks) && issorted(t.ranks) &&
            allunique(t.ranks) || throw(ArgumentError("ranks must be strictly increasing positive integers"))
        for key in (:length_scales,:width_scales,:petiole_scales)
            xs=getproperty(t,key)
            _check_series(xs,key)
            length(xs)==length(t.ranks) || throw(ArgumentError("One $key value per rank is required"))
        end
    end
    if haskey(models,:division) && !haskey(models.shape,:blade_length_cm)
        throw(ArgumentError("DividedBlade requires ExpandingBlade"))
    end
    return nothing
end

# Read actual axis births from the development graph. Only this detached copy
# receives leader ranks. A relay may exist before its first internode expands.
function _label_leader!(nodes,by_id,production)
    tips=Dict{Int,Int}()
    successors=Dict{Int,Vector{Int}}()
    axes=Dict{Int,Vector{eltype(nodes)}}()
    for n in nodes
        if symbol(n)===:Internode && !_is_runtime_scaffold(n)
            ax=node_id(_mtg_owner_axis(n))
            rank=_internode_axis_index_value(n)
            tips[ax]=max(get(tips,ax,0),rank)
            push!(get!(axes,ax,eltype(nodes)[]),n)
        elseif symbol(n)===:Axis && n[:LateralProductionIndex]===production
            parent_id=Int(n[:BearerAxisID])
            push!(get!(successors,parent_id,Int[]),node_id(n))
        end
    end
    for id in keys(axes)
        isnothing(by_id[id][:BearerAxisID]) || continue
        offset,unit=0,1
        while haskey(axes,id)
            for stem in axes[id]
                stem[:LeaderRank]=offset+_internode_axis_index_value(stem)
                stem[:LeaderUnit]=unit
            end
            haskey(successors,id) || break
            length(successors[id])==1 || throw(ArgumentError("Ambiguous continuation on axis $id"))
            child=by_id[only(successors[id])]
            bearer=by_id[child[:BearerInternodeID]]
            (_internode_axis_index_value(bearer)==tips[id] && node_id(_mtg_owner_axis(bearer))==id) ||
                throw(ArgumentError("Relay on axis $id must attach at its last internode"))
            bearer[:RelayAxisID]=node_id(child)
            bearer[:RelayBirthTime]=child[:BirthTime]
            offset+=tips[id]
            unit+=1
            id=node_id(child)
        end
    end
end

function _transition!(leaf,plant,bearer,by_id)
    t = plant.profile.models.transition
    rank = something(bearer[:LeaderRank],leaf[:BearerAxisInternodeIndex])
    if t.rooted
        # The recorded ID on a lateral internode points to the bearing axis.
        parent = bearer[:BearerInternodeID]
        while !isnothing(parent) && !ismissing(parent)
            bearer = by_id[parent]
            rank = _internode_axis_index_value(bearer)
            parent = bearer[:BearerInternodeID]
        end
    end
    i=clamp(searchsortedlast(t.ranks,rank),1,length(t.ranks))
    j=min(i+1,length(t.ranks))
    f=i==j ? 0. : clamp((rank-t.ranks[i])/(t.ranks[j]-t.ranks[i]),0.,1.)
    factor(xs)=(1-f)*xs[i]+f*xs[j]
    l,w,p=factor(t.length_scales),factor(t.width_scales),factor(t.petiole_scales)
    leaf[:TransitionRank]=rank
    leaf[:LeafBladeLength]*=l
    leaf[:PetioleLength]*=p
    leaf[:EstimatedLeafAreaCm2]*=l*w
    _profile_blade!(leaf,leaf[:LeafBladeLength]+leaf[:PetioleLength],leaf[:Width]*w)
    return leaf
end

# One botanical leaf carries the complete lamina mesh, even when divided.
function _divided_leaf!(leaf,r,origin,branch_azimuth,lateral,plant)
    shape,s,d=plant.profile.models.shape,plant.profile.models.surface,plant.profile.models.division
    az,el,base,fresh,rng=_blade_frame(leaf,r,origin,branch_azimuth,lateral,plant)
    rachis,blades,veins=DG.Mesh(),DG.Mesh(),DG.Mesh()
    len=leaf[:LeafBladeLength]
    turn=deg2rad(shape.bend_deg*(1+0.20*_woody_signed(rng)))
    radius=0.006len
    DG.rod!(rachis,origin,base,1.3radius,radius;sides=6)
    # LeafBladeLength spans the rachis and terminal leaflet. Width is the
    # nominal span between tips for straight laterals at 90 degrees.
    parts=2d.leaflet_pairs+1
    step=len*(1-d.terminal_share)/parts
    path=[base]
    for i=1:parts
        push!(path,last(path)+step*DG.dir(az,el-turn*(i-0.5)/parts))
    end
    DG.tube!(rachis,path,range(radius,0.25radius;length=parts+1);sides=6)
    function add!(p,a,b,L)
        rib=DG.blade!(blades,p,a,b,L,L*d.leaflet_aspect;form=s.outline,
            drop=deg2rad(d.leaflet_drop_deg*(1+0.25*_woody_signed(rng))),
            roll=deg2rad(s.roll_deg*_woody_signed(rng)),
            sweep=deg2rad(s.sweep_deg*_woody_signed(rng)), phase=2π*rand(rng),
            camber=s.camber,wave=s.wave,steps=16,across=4)
        DG.tube!(veins,rib,range(0.005L,0.001L;length=length(rib));sides=4)
        return last(rib)
    end
    for i=1:d.leaflet_pairs
        j=2i-1
        L=0.5leaf[:Width]*(0.78+0.22sinpi(j/parts))
        for sign in (-1,1)
            a=az+sign*deg2rad(d.leaflet_spread_deg+5*_woody_signed(rng))
            b=0.4*(el-turn*j/parts)+deg2rad(6*_woody_signed(rng))
            add!(path[j+1],a,b,L)
        end
    end
    tip=add!(last(path),az,el-turn,d.terminal_share*len)
    color=fresh ? (s.flush_style===:bronze ? :shoot : :young) : (rand(rng)<0.32 ? :old : :blade)
    DG.attach!(leaf,blades,color)
    DG.part!(leaf,:Petiole,rachis,:petiole)
    DG.part!(leaf,:Midrib,veins,:midrib)
    leaf[:VisualBase]=origin
    leaf[:VisualTip]=tip
    leaf[:LeafletCount]=parts
end

# Fruit positions are visual subdivisions of an existing bearing internode.
# They do not modify initiation, topology or the simulation random stream.
function _broadleaf_clusters!(tree,plant)
    c=plant.profile.models.cluster
    now=DG.time(plant)
    relay=haskey(plant.profile.models,:leader)
    owners=[n for n in traverse(tree,identity) if symbol(n)===:Internode &&
        !_is_runtime_scaffold(n) && !isnothing(n[:VisualTip]) &&
        (relay ? !isnothing(n[:RelayAxisID]) :
         (isnothing(n[:BearerInternodeID]) || ismissing(n[:BearerInternodeID])))]
    for stem in owners
        if relay
            rank=stem[:LeaderRank]
            az=deg2rad(c.cluster_azimuth_deg+(stem[:LeaderUnit]-1)*c.cluster_step_deg)
            start=max(stem[:EmissionTime],stem[:RelayBirthTime])
        else
            rank=_internode_axis_index_value(stem)
            i=rank-c.first_cluster_rank
            i>=0 && i%c.rank_interval==0 || continue
            az=deg2rad(137.507764*div(i,c.rank_interval))
            start=stem[:EmissionTime]
        end
        age=now-start-c.cluster_delay
        age>0 || continue
        gain=DG.smooth(age/(0.30c.filling_time))
        gain>1e-4 || continue
        origin=stem[:VisualTip]
        path=[origin]
        parts=2c.fruit_count
        for j=1:parts
            u=(j-0.5)/parts
            push!(path,last(path)+(c.stalk_cm*gain/parts)*DG.dir(az,0.40-1.95u))
        end
        stalk=DG.Mesh()
        r=0.025c.fruit_diameter_cm*gain
        DG.tube!(stalk,path,range(r,0.47r;length=parts+1);sides=6)
        owner=DG.part!(stem,:Cluster,stalk,:twig)
        owner[:VisualBase]=origin
        owner[:VisualTip]=last(path)
        owner[:ClusterRank]=rank
        relay && (owner[:RelayAxisID]=stem[:RelayAxisID])
        source=node_id(stem)
        for j=1:c.fruit_count
            t=(age-0.18c.filling_time-(j-1)*c.fruit_lag)/c.filling_time
            growth=DG.smooth(t)
            growth>0.005 || continue
            p=path[c.fruit_count+j+1]
            side=isodd(j) ? 1 : -1
            q=p+gain*c.fruit_diameter_cm*(0.62side*DG.radial(az+π/2)-0.30DG.UP)
            pedicel,fruit=DG.Mesh(),DG.Mesh()
            DG.rod!(pedicel,p,q,r*0.52,r*0.31;sides=6)
            diameter=c.fruit_diameter_cm*growth
            for k=1:5
                direction=DG.dir(az+2π*k/5,-0.34)
                DG.rod!(pedicel,q,q+0.29diameter*direction,0.063diameter,0.002diameter;sides=4)
            end
            DG.part!(owner,:Pedicel,pedicel,:twig;source)
            center=q-0.5diameter*c.fruit_aspect*DG.UP
            DG.ellipsoid!(fruit,center,DG.UP,diameter*c.fruit_aspect,0.5diameter;sides=18,rings=12)
            body=DG.part!(owner,:Fruit,fruit,t<0.76 ? :young : t<0.9 ? :silk : :fruit;source)
            body[:Expansion]=growth
            body[:VisualBase]=q
            body[:VisualTip]=q-diameter*c.fruit_aspect*DG.UP
        end
    end
end
