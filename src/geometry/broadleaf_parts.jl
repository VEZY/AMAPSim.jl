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
    _profile_model!(r,"AMAPSim.CohortBlade@1",ProfileModel{:transition,:cohort},(
        cohort_ages=series("Physiological ages of internodes receiving the size rule","physiological_age"),
        cohort_ranks=series("Increasing local ranks plus the axis insertion rank minus one","rank"),
        cohort_lengths_cm=series("Mature midrib lengths at the cohort ranks","cm"),
        basal_scales=series("Mature length factors starting at local site one, then unity"),
        expansion_by_rank=series("Fraction of mature length at zero, one or more newer local sites"),
        area_linear_cm=ModelParameterSpec(Float64;unit="cm",minimum=0.,
            description="Linear coefficient in area as a function of blade length"),
        area_quadratic=ModelParameterSpec(Float64;unit="ratio",minimum=0.,
            description="Quadratic coefficient in area as a function of blade length"),
        cohort_area_fraction=ModelParameterSpec(Float64;unit="fraction",minimum=nextfloat(0.),maximum=1.,
            description="One-sided area divided by length times inferred maximum width"),
        match_mesh_area=ModelParameterSpec(Bool;default=false,
            description="Ask PlantGeom to match the one-sided area while preserving maximum width"),
    ))
    pairs=(
        leaflet_pairs=count("Opposite pairs of lateral leaflets",64),
        leaflet_aspect=positive("Leaflet width divided by length","ratio"),
        leaflet_spread_deg=angle("Angle of lateral leaflets from rachis in plan view"),
        leaflet_drop_deg=angle("Declination along a leaflet"),
    )
    _profile_model!(r,"AMAPSim.DividedBlade@1",ProfileModel{:division,:pinnate},(;
        pairs...,
        terminal_share=ModelParameterSpec(Float64;unit="fraction", minimum=0.01, maximum=0.99,
            description="Fraction of blade length occupied by the terminal leaflet"),
    ))
    _profile_model!(r,"AMAPSim.DividedBlade@2",ProfileModel{:division,:paired},(;
        pairs...,
        rachis_share=ModelParameterSpec(Float64;unit="fraction", minimum=0.01, maximum=0.99,
            description="Rachis length relative to blade length, excluding petiole"),
        terminal_leaflet=ModelParameterSpec(Bool;description="Add an unpaired leaflet of the remaining length"),
        simple_nodes=ModelParameterSpec(Int;unit="count",minimum=0,default=0,
            description="Keep simple leaves through this main-axis rank, zero disables"),
    ))
    time(label)=ModelParameterSpec(Float64;unit="development_time",minimum=0.,description=label)
    _profile_model!(r,"AMAPSim.PodSet@1",ProfileModel{:cluster,:pods},(
        bearer_age=count("Physiological age class of bearing internodes"),
        first_cluster_rank=count("First eligible local rank"),
        last_cluster_rank=count("Last eligible local rank"),
        fruit_count=count("Potential pods per bearing node",64),
        first_bloom=time("Earliest flowering time on the plant clock"),
        bloom_lag=time("Minimum age of the bearer at flowering"),
        bloom_duration=positive("Time from flower opening to stalk extension","development_time"),
        stalk_time=positive("Time for pedicel or peg growth","development_time"),
        stalk_cm=positive("Pedicel length or maximum peg reach"),
        burial_cm=ModelParameterSpec(Float64;unit="cm",minimum=0.,
            description="Depth of pod axis below z=0. Zero gives hanging pods"),
        burial_spread_cm=ModelParameterSpec(Float64;unit="cm",minimum=0.,default=0.,
            description="Half range of uniform variation in burial depth by site"),
        filling_time=positive("Duration of pod expansion","development_time"),
        pod_length_cm=positive("Mature pod length"),
        pod_width_cm=positive("Maximum mature pod width"),
        seed_count=count("Swollen segments per pod",16),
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
            throw(ArgumentError("Only RelayCluster can accompany a SympodialLeader"))
        c=models.cluster
        if haskey(c,:pod_length_cm)
            c.first_cluster_rank<=c.last_cluster_rank ||
                throw(ArgumentError("Invalid local rank interval for pods"))
            (c.burial_cm==0 && c.burial_spread_cm==0) ||
                c.burial_cm-c.burial_spread_cm>c.pod_width_cm/2 ||
                throw(ArgumentError("Buried pods require clearance for the entire mature pod"))
        end
    end
    relay && haskey(models,:head) &&
        throw(ArgumentError("A solitary terminal head cannot be used with a continuing leader"))
    relay && haskey(models,:transition) && haskey(models.transition,:rooted) && models.transition.rooted &&
        throw(ArgumentError("Choose either a cumulative leader rank or a rooted transition"))
    if haskey(models,:transition)
        haskey(models.shape,:blade_length_cm) || throw(ArgumentError(
            "Blade transitions require ExpandingBlade to preserve measured SimpleLeaf lengths"))
        t=models.transition
        if haskey(t,:cohort_ages)
            _check_cohort_blade(t,models)
        else
            _check_rank_transition(t)
        end
    end
    if haskey(models,:division) && !haskey(models.shape,:blade_length_cm)
        throw(ArgumentError("DividedBlade requires ExpandingBlade"))
    end
    return nothing
end

function _check_rank_transition(t)
    _check_series(t.ranks,"ranks")
    all(x->x isa Integer,t.ranks) && issorted(t.ranks) &&
        allunique(t.ranks) || throw(ArgumentError("ranks must be strictly increasing positive integers"))
    for key in (:length_scales,:width_scales,:petiole_scales)
        xs=getproperty(t,key)
        _check_series(xs,key)
        length(xs)==length(t.ranks) || throw(ArgumentError("One $key value per rank is required"))
    end
    return nothing
end

_supports_lamina_area() = hasmethod(DG.blade!,
    Tuple{DG.Mesh,DG.V,Float64,Float64,Float64,Float64}, (:target_area,))

function _check_cohort_blade(t,models)
    t.match_mesh_area && !_supports_lamina_area() &&
        throw(ArgumentError("match_mesh_area requires PlantGeom.add_lamina! with target_area support"))
    (haskey(models,:division) || haskey(models,:spray)) &&
        throw(ArgumentError("CohortBlade requires a single lamina per leaf"))
    for k in (:cohort_ages,:cohort_ranks,:cohort_lengths_cm,:basal_scales,:expansion_by_rank)
        _check_series(getproperty(t,k),string(k))
    end
    all(x->x isa Integer,t.cohort_ages) && allunique(t.cohort_ages) ||
        throw(ArgumentError("Supply unique positive integer cohort ages"))
    all(x->x isa Integer,t.cohort_ranks) && issorted(t.cohort_ranks) && allunique(t.cohort_ranks) &&
        length(t.cohort_ranks)==length(t.cohort_lengths_cm) ||
        throw(ArgumentError("Supply one mature blade length per strictly increasing integer cohort rank"))
    issorted(t.expansion_by_rank) && last(t.expansion_by_rank)==1 ||
        throw(ArgumentError("Expansion fractions must increase monotonically to one"))
    t.area_linear_cm > 0 || t.area_quadratic > 0 ||
        throw(ArgumentError("At least one blade area coefficient must be positive"))
    return nothing
end

# These ranks never depend on the current tip of the parent. Growth of a
# parent cannot change the mature length assigned to an existing leaf.
function _cohort_length(t, rank, site, newer, fraction=nothing)
    xs=t.cohort_ranks
    i=clamp(searchsortedlast(xs,rank),1,length(xs))
    j=min(i+1,length(xs))
    f=i==j ? 0. : clamp((rank-xs[i])/(xs[j]-xs[i]),0.,1.)
    mature=(1-f)*t.cohort_lengths_cm[i]+f*t.cohort_lengths_cm[j]
    basal=site<=length(t.basal_scales) ? t.basal_scales[site] : 1.
    g = isnothing(fraction) ? t.expansion_by_rank[min(newer+1,length(t.expansion_by_rank))] : fraction
    return mature*basal*g
end

function _cohort_blade!(leaf, t, by_id, variation, fraction=nothing)
    axis=by_id[leaf[:BearerAxisID]]
    site=leaf[:BearerAxisInternodeIndex]
    insertion=get(MultiScaleTreeGraph.node_attributes(axis),:BearerAxisInternodeIndex,nothing)
    rank=insertion isa Integer && insertion>0 ? insertion+site-1 : site
    blade=variation*_cohort_length(t,rank,site,axis[:PhytomerCount]-site,fraction)
    area=blade*(t.area_linear_cm+t.area_quadratic*blade)
    width=(t.area_linear_cm+t.area_quadratic*blade)/t.cohort_area_fraction
    leaf[:TransitionRank]=rank
    leaf[:LeafBladeLength]=blade
    leaf[:EstimatedLeafAreaCm2]=organ_is_active(leaf) ? area : 0.
    t.match_mesh_area && (leaf[:TargetLaminaAreaCm2]=area)
    _profile_blade!(leaf,blade+leaf[:PetioleLength],width)
    return leaf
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
    extended=haskey(d,:terminal_leaflet)
    if extended && !lateral && leaf[:BearerAxisInternodeIndex]<=d.simple_nodes
        _woody_leaf!(leaf,r,origin,branch_azimuth,lateral,plant)
        leaf[:LeafletCount]=1
        return
    end
    az,el,base,fresh,rng=_blade_frame(leaf,r,origin,branch_azimuth,lateral,plant)
    rachis,blades,veins=DG.Mesh(),DG.Mesh(),DG.Mesh()
    len=leaf[:LeafBladeLength]
    turn=deg2rad(shape.bend_deg*(1+0.20*_woody_signed(rng)))
    radius=0.006len
    DG.rod!(rachis,origin,base,1.3radius,radius;sides=6)
    # LeafBladeLength spans the rachis and terminal leaflet. Width is the
    # nominal span between tips for straight laterals at 90 degrees.
    terminal=!extended || d.terminal_leaflet
    share=extended ? d.rachis_share : 1-d.terminal_share
    parts=2d.leaflet_pairs+1
    step=len*share/parts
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
        j=terminal ? 2i-1 : (i==d.leaflet_pairs ? parts : 2i-1)
        L=0.5leaf[:Width]*(0.78+0.22sinpi(j/parts))
        for sign in (-1,1)
            a=az+sign*deg2rad(d.leaflet_spread_deg+5*_woody_signed(rng))
            b=0.4*(el-turn*j/parts)+deg2rad(6*_woody_signed(rng))
            add!(path[j+1],a,b,L)
        end
    end
    tip=last(path)
    if terminal
        length_ratio=extended ? 1-share : d.terminal_share
        tip=add!(tip,az,el-turn,length_ratio*len)
    end
    color=fresh ? (s.flush_style===:bronze ? :shoot : :young) : (rand(rng)<0.32 ? :old : :blade)
    DG.attach!(leaf,blades,color)
    DG.part!(leaf,:Petiole,rachis,:petiole)
    DG.part!(leaf,:Midrib,veins,:midrib)
    leaf[:VisualBase]=origin
    leaf[:VisualTip]=tip
    leaf[:LeafletCount]=2d.leaflet_pairs+Int(terminal)
end

# Fruit positions are visual subdivisions of an existing bearing internode.
# They do not modify initiation, topology or the simulation random stream.
function _broadleaf_clusters!(tree,plant)
    c=plant.profile.models.cluster
    haskey(c,:pod_length_cm) && return _pod_sets!(tree,plant,c)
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

# The common pod model uses attached visual parts. An aerial ovary hangs from
# a pedicel. A geocarpic ovary must first be carried into the soil by a peg.
# The soil plane is z = 0 in the untransformed plant reference frame.
function _pod_sets!(tree,plant,c)
    now=DG.time(plant)
    stems=[n for n in traverse(tree,identity) if symbol(n)===:Internode &&
        !_is_runtime_scaffold(n) && !isnothing(n[:VisualTip]) &&
        n[:PhysiologicalAge]==c.bearer_age]
    for stem in stems
        rank=_internode_axis_index_value(stem)
        c.first_cluster_rank<=rank<=c.last_cluster_rank || continue
        age=now-max(c.first_bloom,stem[:EmissionTime]+c.bloom_lag)
        age>0 || continue
        origin=stem[:VisualTip]
        axis=origin-stem[:VisualBase]
        bearing=abs(axis[1])+abs(axis[2])<1e-8 ? 0. : atan(axis[2],axis[1])
        for i in 1:c.fruit_count
            radial=c.burial_cm>0 && abs(origin[1])+abs(origin[2])>1e-8
            az=radial ? atan(origin[2],origin[1]) : bearing+deg2rad(137.507764rank)
            az+=deg2rad(45*(i-0.5*(c.fruit_count+1)))
            depth=c.burial_cm
            if c.burial_spread_cm>0
                rng=stochastic_stream(plant.result.seed,"view/pods/$(node_id(stem))/$i")
                depth+=c.burial_spread_cm*(2rand(rng)-1)
            end
            _pod_site!(stem,origin,az,age,c,depth)
        end
    end
end

function _pod_site!(stem,origin,az,age,c,depth)
    buried=c.burial_cm>0
    side=DG.radial(az)
    # The bearing height and the arc length limit whether a pod can set.
    h=origin[3]+depth
    offset=min(c.pod_width_cm*1.6,0.5c.stalk_cm)
    distance=buried ? hypot(h,offset) : c.stalk_cm
    direction=buried ? (offset*side-h*DG.UP)/distance : DG.dir(az,-0.36)
    if age<c.bloom_duration
        petals=DG.Mesh()
        width=c.pod_width_cm
        length=buried ? offset : c.stalk_cm
        center=origin+length*side
        DG.rod!(petals,origin,center,0.045width,0.042width;sides=5)
        for (a,e,size) in ((0.,1.15,0.65),(-0.88,0.37,0.48),(0.88,0.37,0.48),(0.,-0.20,0.43))
            u=DG.dir(az+a,e)
            DG.ellipsoid!(petals,center+0.45width*size*u,u,width*size,0.22width;sides=7,rings=4)
        end
        DG.part!(stem,:Flower,petals,buried ? :ray : :silk)
        return
    end
    duration=age-c.bloom_duration
    progress=DG.smooth(duration/c.stalk_time)
    progress>1e-5 || return
    extension=min(c.stalk_cm,distance)*progress
    base=origin+extension*direction
    stalk=DG.Mesh()
    DG.rod!(stalk,origin,base,0.059c.pod_width_cm,0.038c.pod_width_cm;sides=6)
    support=DG.part!(stem,buried ? :Peg : :Pedicel,stalk,:twig)
    support[:VisualBase]=origin
    support[:VisualTip]=base
    distance<=c.stalk_cm || return
    fill=DG.smooth((duration-c.stalk_time)/c.filling_time)
    fill>1e-4 || return
    body=DG.Mesh()
    # The ovary turns horizontally only after reaching the target depth.
    n=8c.seed_count
    path=DG.V[base]
    radii=Float64[]
    for k=0:n
        f=k/n
        if k>0
            d=buried ? side : DG.dir(az,-0.98-0.60f)
            push!(path,last(path)+(c.pod_length_cm*fill/n)*d)
        end
        bulge=0.76+0.24sinpi(c.seed_count*f)^2
        taper=min(1.,0.06+7min(f,1-f))
        push!(radii,0.5c.pod_width_cm*fill*taper*bulge)
    end
    DG.tube!(body,path,radii;sides=10)
    pod=DG.part!(support,:Fruit,body,fill>=1 ? :dry : buried ? :silk : :husk;source=node_id(stem))
    pod[:VisualBase]=base
    pod[:VisualTip]=last(path)
    pod[:Expansion]=fill
end
