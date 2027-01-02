# A single, unbranched axis with overlapping leaf sheaths. The FPA owns
# sites and emission dates. All dimensions in the resulting MTG are cm.
function _register_sheathing!(r)
    series(label, unit="m") = ModelParameterSpec(AbstractVector; unit, description=label)
    value(label, unit="m"; lo=nextfloat(0.), hi=typemax(Float32)) =
        ModelParameterSpec(Float64; unit, description=label, minimum=lo, maximum=hi)
    common = (
        days_per_unit=value("Days per unit of development time","d"),
        ages_days=series("Strictly increasing observation ages","d"),
        heights_m=series("Sheath column height at each age"),
        girths_m=series("Sheath column circumference at each age"),
        lengths_m=series("Reference blade length at each age"),
        widths_m=series("Reference blade width at each age"),
        petioles_m=series("Petiole length at each age"),
        functional_leaves=series("Mean retained expanded blades at each age","count"),
        opening_days=value("Time from available bearer to open blade","d"),
        young_deg=value("Young petiole elevation","deg"; lo=0., hi=90.),
        old_deg=value("Old petiole elevation","deg"; lo=0., hi=90.),
        bend_deg=value("Tip deflection of a mature blade","deg"; lo=0., hi=140.),
        outline_power=value("Taper exponent for the blade outline","1"; hi=3.),
        tear_deg=value("Maximum marginal tear deflection","deg"; lo=0., hi=80.),
        terminal_rank=ModelParameterSpec(Int; unit="count", minimum=1, description="Last leaf site, bearing the terminal cluster"),
        shooting_day=value("Earliest terminal emergence","d"),
        cluster_deg=value("Azimuth of the pendant cluster","deg"; lo=-360., hi=360.),
        peduncle_m=value("Peduncle arc length"),
        hand_spacing_m=value("Interval between successive fruit tiers"),
        fingers_per_hand=series("Digit counts by tier from proximal to distal","count"),
        finger_length_m=value("Arc length of a curved fruit"),
        finger_girth_m=value("Maximum fruit circumference"),
        bud_length_m=value("Terminal bud length"),
        bud_girth_m=value("Terminal bud circumference"),
    )
    _profile_model!(r, "AMAPSim.SheathingRosette@1", ProfileModel{:shape,:sheathing}, common)
    _profile_model!(r, "AMAPSim.PendantRosette@1", ProfileModel{:shape,:pendant}, (;common...,
        bare_rachis_m=ModelParameterSpec(Float64; unit="m", minimum=0., default=0.,
            description="Additional exposed rachis beyond the last tier at the final age"),
    ))
end

function _check_sheathing(shape)
    s = shape.values
    for name in (:ages_days, :heights_m, :girths_m, :lengths_m, :widths_m, :petioles_m, :functional_leaves)
        xs = s[name]
        _check_series(xs, String(name))
        length(xs)==length(s.ages_days) || throw(ArgumentError("One $name value required per age"))
    end
    length(s.ages_days)>=2 && all(>(0),diff(s.ages_days)) ||
        throw(ArgumentError("ages_days must be strictly increasing and include at least two ages"))
    s.shooting_day < last(s.ages_days) || throw(ArgumentError("No age after shooting_day"))
    all(x -> x isa Integer && !(x isa Bool) && 1<=x<=256, s.fingers_per_hand) &&
        length(s.fingers_per_hand)<=128 || throw(ArgumentError("Expected up to 128 tiers of 1–256 fruits"))
end

module SheathingGeometry
import ..AMAPSim: DG, snapshot_table
import MultiScaleTreeGraph as MTG
import ..DetailGeometry: V, UP, Point, Face, Mesh, dir, radial, smooth

# The pre-observation part is an explicit zero-to-first-size interpolation.
function state(s,day)
    x = s.ages_days
    i = clamp(searchsortedfirst(x, day),1,length(x))
    a = i==1 ? 0. : x[i-1]
    t = clamp((day-a)/(x[i]-a),0.,1.)
    interp(y) = (1-t)*(i==1 ? 0. : y[i-1])+t*y[i]
    return (height=100interp(s.heights_m), radius=50interp(s.girths_m)/pi,
            len=100interp(s.lengths_m), width=100interp(s.widths_m),
            petiole=100interp(s.petioles_m), retained=interp(s.functional_leaves))
end

function pseudostem!(root,src,e)
    center(t) = e.height*t*UP
    radius(t) = e.radius*(1+0.20exp(-14t)-0.25t^3)
    ts = range(0.,1.;length=16)
    core = Mesh()
    DG.tube!(core,center.(ts),radius.(ts); sides=24)
    stem = DG.part!(root,:Pseudostem,core,:petiole;source=src)
    # Longitudinal sheath margins, taper and patches of sloughing tissue.
    edges, dry = Mesh(), Mesh()
    for j in 1:11
        a = 2pi*j/11
        path = [center(t)+0.03*e.radius*(1-2t)*UP+
                radius(t)*radial(a+0.45t+0.13sin(5t+j)) for t in ts]
        DG.tube!(edges,path,[0.027*e.radius*(1-0.65t) for t in ts];sides=4)
        top = 0.18+0.35*(1+cos(3.21j))
        for k in 0:9
            u = k/9
            t = top*u
            b = a+0.45t+0.13sin(5t+j)
            w = (0.12+0.15sin(1.7j)^2)*(1-0.985u^3)
            for f in (0.,1.)
                push!(dry.points,Point(center(t)+radius(t)*(1.01+0.11u^8)*radial(b+f*w)))
            end
            k==0 && continue
            i = length(dry.points)
            push!(dry.faces,Face(i-3,i-2,i-1),Face(i-1,i-2,i))
        end
    end
    DG.part!(stem,:Margin,edges,:midrib;source=src)
    DG.part!(stem,:Scar,dry,:fiber;source=src)
end

# Arc integration for the midrib. Two half-blades join at the rib.
# A tear is an opening between opposing margins, never a detached fragment.
function blade!(m,base,a,b,len,width,drop,unroll,phase,tear,power,sections)
    rib = V[base]
    sweep = 0.16sin(phase)
    for i in 1:sections
        t = (i-0.5)/sections
        push!(rib,last(rib)+(len/sections)*dir(a+sweep*t,b-drop*t^1.28))
    end
    across = 5
    for side in (-1,1)
        for i in 0:sections-1
            for j in i:i+1
                t = j/sections
                phi = a+sweep*t
                beta = b-drop*t^1.28
                x,y = radial(phi+pi/2),dir(phi,beta+pi/2)
                half = 0.5width*max(0.004,sinpi(t)^power)
                # Same cuts at each resolution and age. Only the opening changes.
                slit = 0.
                for k in 1:6
                    u = (k+0.30sin(phase+2.6k+side))/7
                    if j == round(Int,sections*u)
                        slit = tear*(0.5-0.5cos(phase+3.1k+side))^2*(i==j ? 1 : -1)
                    end
                end
                twist = t*(0.25sin(phase)+0.13cos(9t+phase))*side
                for c in 0:across
                    f = c/across
                    wave = (0.10sin(42t+2side+4*f+phase)+0.035cos(105t+side))*f^2
                    tilt = (1-unroll)*1.44+unroll*(twist-0.46*f+wave+slit*f^2)
                    push!(m.points,Point(rib[j+1]+half*f*(side*cos(tilt)*x+sin(tilt)*y)))
                    (j==i || c==0) && continue
                    l = length(m.points)
                    p,q = l-across-2,l-across-1
                    if side<0
                        push!(m.faces,Face(p,q,l),Face(p,l,l-1))
                    else
                        push!(m.faces,Face(q,p,l),Face(l,p,l-1))
                    end
                end
            end
        end
    end
    return rib
end

function leaf!(root,f,s,e,age,rank,sections,offset)
    # "rank" counts open leaf intervals from the logical apex, including
    # a fractional interval, then stops progressing at the terminal site.
    age > 1e-5 || return
    spent = rank+offset-e.retained
    spent>=1.15 && return
    dry = smooth(spent/1.15)
    u = clamp(rank/max(1.,e.retained),0.,1.)
    grow = smooth(age/s.opening_days)
    unroll = smooth((age/s.opening_days-0.42)/0.67)
    opened = age>=s.opening_days
    functional = opened && spent<0.
    site = Int(f.attr_BearerAxisInternodeIndex)
    phase = 2.163site
    a = f.attr_Phyllotaxy + 0.10sin(phase)
    # Short juvenile columns cannot support a deeply pendulous margin.
    clear = smooth(e.height/e.len)
    old = max(s.old_deg,45*(1-clear))
    elevation = s.young_deg+(old-s.young_deg)*u+4.5sin(2phase)
    b = deg2rad(89+(elevation-89)*unroll)
    drop = deg2rad(s.bend_deg)*(0.36+0.69u+0.08cos(phase))*unroll*(0.6+0.4clear)
    reach = grow*(1-dry)
    origin = e.height*(1-0.08u)*UP+0.42*e.radius*u*radial(a)
    tip = origin+reach*e.petiole*dir(a,b)
    width = e.width*reach*(0.19+0.81unroll)
    len = e.len*reach
    owner = MTG.Node(root,MTG.NodeMTG(:+,:Leaf,site,2),
        Dict{Symbol,Any}(:SourceID=>f.node_id,:BearerID=>f.attr_BearerInternodeID,
            :Insertion=>site,:Opening=>unroll,:Functional=>functional))
    petiole, lamina, vein = Mesh(), Mesh(), Mesh()
    DG.rod!(petiole,origin,tip,width*0.057,width*0.029;sides=9)
    DG.part!(owner,:Petiole,petiole,spent>=0 ? :dry : :petiole;source=f.node_id)
    tear = deg2rad(s.tear_deg)*smooth((u-0.20)/0.80)
    rib = blade!(lamina,tip,a,b,len,width,drop,unroll,phase,tear,s.outline_power,sections)
    material = spent>=0 ? :dry : !opened || u<0.11 ? :young : u>0.70 ? :old : :blade
    DG.part!(owner,:Blade,lamina,material;source=f.node_id)
    DG.tube!(vein,rib,[width*0.029*(1-0.96t) for t in range(0.,1.;length=length(rib))];sides=6)
    DG.part!(owner,:Midrib,vein,spent>=0 ? :fiber : :midrib;source=f.node_id)
end

function terminal!(root,src,s,e,day,birth)
    isempty(s.fingers_per_hand) && return
    start = max(birth,s.shooting_day)
    day>start && start<last(s.ages_days) || return
    t = clamp((day-start)/(last(s.ages_days)-start),0.,1.)
    extension = smooth(t/0.28)
    extension>1e-4 || return
    stalk, bracts, tips = Mesh(),Mesh(),Mesh()
    a = deg2rad(s.cluster_deg)
    base = e.height*UP
    ped = V[base]
    for i in 1:15
        push!(ped,last(ped)+(100s.peduncle_m*extension/15)*dir(a,0.65-1.95*(i-0.5)/15))
    end
    r = 100s.finger_girth_m/(2pi)
    DG.tube!(stalk,ped,[extension*r*(1.60-0.45t) for t in range(0.,1.;length=16)];sides=9)
    n = length(s.fingers_per_hand)
    spacing = 100s.hand_spacing_m*smooth((t-0.07)/0.43)
    down = dir(a,-pi/2+0.10)
    extra = 100get(s,:bare_rachis_m,0.)*smooth(t)
    bottom = last(ped)+((n+1)*spacing+extra)*down
    DG.rod!(stalk,last(ped),bottom,r*1.17extension,r*0.46extension;sides=9)
    owner = DG.part!(root,:Infructescence,stalk,:node;source=src)
    owner[:BudBase] = bottom
    owner[:LastHandBase] = nothing
    for (i,count) in enumerate(s.fingers_per_hand)
        fraction = (i-1)/n
        gain = smooth((t-0.10-0.19fraction)/(0.8-0.12fraction))
        gain>1e-4 || continue
        hand = Mesh()
        parent = last(ped)+i*spacing*down
        for j in 1:count
            phase = i*1.76+j*2.39
            angle = a+i*2.39+2pi*j/count
            p = parent + (isodd(j) ? -1 : 1)*0.10spacing*UP
            len = 100s.finger_length_m*gain
            radius = r*gain
            path = V[p]
            for k in 1:8
                u = (k-0.5)/8
                elev = -0.46+1.97u+(isodd(j) ? 0.11 : -0.11)+0.06sin(phase)
                push!(path,last(path)+(len/8)*dir(angle+0.09u,elev))
            end
            DG.tube!(hand,path,radius .* (0.25,0.53,0.84,0.98,1.,1.,0.93,0.74,0.33);sides=7)
            DG.ellipsoid!(tips,last(path),UP,0.65radius,0.34radius;sides=5,rings=4)
        end
        h = DG.part!(owner,:Hand,hand,:finger;source=src)
        h[:FruitCount] = count
        owner[:LastHandBase] = parent
    end
    DG.part!(owner,:Style,tips,:tip;source=src)
    # Pointed male bud with outer curling bracts.
    len = 100s.bud_length_m*extension
    radius = 100s.bud_girth_m*extension/(2pi)
    ts = range(0.,1.; length=19)
    DG.tube!(bracts,[bottom+len*x*down for x in ts],
        [radius*max(0.01,sinpi(x)^0.65*(1.38-0.90x)) for x in ts];sides=15)
    for j in 1:3
        DG.blade!(bracts,bottom+0.06len*down,a+j*2pi/3,-0.87,0.55len,1.35radius;
                  form=:point,drop=-1.85,camber=0.36,steps=14)
    end
    bud = DG.part!(owner,:MaleBud,bracts,:bract;source=src)
    bud[:BudTip] = bottom+len*down
    return bud
end

function build(plant; sections=56, detailed=true)
    sections isa Integer && sections>=12 || throw(ArgumentError("Use at least 12 blade sections"))
    s = plant.profile.models.shape
    time = DG.time(plant)
    day = time*s.days_per_unit
    e = state(s,day)
    root = MTG.Node(MTG.NodeMTG(:/,:Plant,1,1),Dict{Symbol,Any}(
        :Time=>time,:Day=>day,:HeightCm=>e.height,:GirthCm=>2pi*e.radius))
    rows = snapshot_table(plant.result;attributes=(:RuntimeScaffold,:EmissionTime,
        :BearerInternodeID,:BearerAxisInternodeIndex,:BearerAxisID,:Phyllotaxy))
    wood = Dict(x.node_id=>x.attr_EmissionTime for x in rows if
        x.symbol===:Internode && x.attr_RuntimeScaffold!==true)
    leaves = sort!(filter(x -> x.symbol===:Leaf && haskey(wood,x.attr_BearerInternodeID),rows);
        by=x->x.attr_BearerAxisInternodeIndex)
    isempty(leaves) && return root
    allunique(x.attr_BearerAxisInternodeIndex for x in leaves) &&
        all(x->x.attr_BearerAxisID==first(leaves).attr_BearerAxisID,leaves) ||
        throw(ArgumentError("SheathingRosette expects one leaf per site on a single axis"))
    last(leaves).attr_BearerAxisInternodeIndex<=s.terminal_rank ||
        throw(ArgumentError("The FPA emits leaves beyond terminal_rank"))
    active(f) = max(f.attr_EmissionTime,wood[f.attr_BearerInternodeID])*s.days_per_unit
    tip = last(leaves)
    age = day-active(tip)
    phase = clamp(age/s.opening_days,0.,1.)
    # Fractional ranks sample a moving window until the last site opens.
    # Centre the final, stationary window on the nearest integer count.
    offset = tip.attr_BearerAxisInternodeIndex==s.terminal_rank ? 0.5phase : 0.
    pseudostem!(root,first(leaves).attr_BearerInternodeID,e)
    for f in leaves
        rank = tip.attr_BearerAxisInternodeIndex-f.attr_BearerAxisInternodeIndex+phase-1
        leaf!(root,f,s,e,day-active(f),rank,sections,offset)
    end
    if detailed && tip.attr_BearerAxisInternodeIndex==s.terminal_rank
        terminal!(root,tip.attr_BearerInternodeID,s,e,day,active(tip))
    end
    return root
end
end

function profile_geometry(::_SheathingShape,plant::ProfiledPlant; bending=nothing, kwargs...)
    isnothing(bending) || throw(ArgumentError("Sheathing rosettes do not support a bending override"))
    return SheathingGeometry.build(plant;kwargs...)
end
