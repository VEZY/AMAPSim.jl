# A tuft with one table per physiological age. The organ keys are those of
# the emitted MTG. The calendar describes *visibility*, never creates sites.
function _register_tillering!(r)
    series(label,unit="m") = ModelParameterSpec(AbstractVector; unit,description=label)
    measure(label,unit="m";minimum=nextfloat(0.),maximum=nothing) =
        ModelParameterSpec(Float64;unit,minimum,maximum,description=label)
    common = (
        degree_days_per_unit=measure("Thermal time per development unit","degC d"),
        lengths_m=series("Mature blade lengths by axis class and basal rank"),
        widths_m=series("Maximum blade widths by class and rank"),
        sheath_m=series("Individual sheath lengths by class and rank"),
        sheath_diameter_m=series("External sheath diameters by class and rank"),
        internode_m=series("Internode lengths, zero for compressed nodes"),
        internode_diameter_m=series("Internode diameters, zero allowed for compressed nodes"),
        emergence_dd=series("Visible tip dates","degC d"),
        collar_dd=series("Visible ligule dates","degC d"),
        senescence_dd=series("Onset of senescence","degC d"),
        removal_dd=series("Blade loss dates","degC d"),
        axis_azimuth_deg=series("Culm azimuths by class","deg"),
        axis_lean_deg=series("Culm inclination from vertical by class","deg"),
        blade_plane_deg=series("Offset from emitted phyllotaxy by class","deg"),
        basal_elevation_deg=measure("Basal blade insertion above horizontal","deg";minimum=0.,maximum=90.),
        apical_elevation_deg=measure("Flag blade insertion above horizontal","deg";minimum=0.,maximum=90.),
        blade_bend_deg=measure("Basal blade deflection","deg";minimum=0.,maximum=180.),
        blade_twist_deg=measure("Maximum blade twist","deg";minimum=0.,maximum=180.),
        peduncle_m=measure("Peduncle length from final node"),
        peduncle_diameter_m=measure("Basal diameter of peduncle"),
        spike_m=measure("Length of terminal spike without awns"),
        awned_spike_m=measure("Length of terminal spike including awns"),
        spike_width_scale=ModelParameterSpec(Float64;unit="ratio",
            minimum=nextfloat(0.),default=1.,
            description="Transverse scale of the exposed spike at fixed axial length"),
        heading_delay_dd=measure("Flag ligule to first spike tip","degC d";minimum=0.),
        heading_duration_dd=measure("Spike tip to spike base emergence","degC d"),
        grain_fill_end_dd=measure("Date of dry spike colouring","degC d"),
        spikelets=ModelParameterSpec(Int;unit="count",minimum=2,maximum=128,
            description="Alternating spikelets per terminal spike"),
    )
    _profile_model!(r,"AMAPSim.TilleringCulm@1",ProfileModel{:shape,:tillering},common)
    nodding = (;common...,
        spike_bend_deg=ModelParameterSpec(Float64;unit="deg",minimum=0.,maximum=65.,default=0.,
            description="Final outward rotation of the spike from the peduncle"),
    )
    _profile_model!(r,"AMAPSim.NoddingCulm@1",ProfileModel{:shape,:nodding},nodding)
    _profile_model!(r,"AMAPSim.MixedCulm@1",ProfileModel{:shape,:mixed_culm},(;nodding...,
        axis_stop_dd=series("End of vegetative expansion by class. Zero denotes a fertile culm","degC d"),
        axis_removal_dd=series("Loss of blades and sheaths per culm. Zero denotes retention","degC d"),
    ))
    _profile_model!(r,"AMAPSim.RankedPosture@1",ProfileModel{:posture,:ranked},(
        angles=series("Rows [top rank, thermal date, elevation Q25/Q50/Q75, drop Q25/Q50/Q75]","rank, degC d, deg"),
    ))
    _profile_model!(r,"AMAPSim.DeployingPosture@1",ProfileModel{:posture,:deploying},(
        directions=series("Rows [top rank, date, base, tip, ...] of paired tangent elevations at equally spaced quantiles","rank, degC d, deg"),
        rank_offset=series("Unproduced distal ranks per class for posture lookup only","rank"),
        opening_fraction=measure("Exposed fraction at which the blade reaches the tabulated posture. Zero disables unfolding","ratio";minimum=0.,maximum=1.),
        azimuth_spread_deg=ModelParameterSpec(Float64;unit="deg",minimum=0.,maximum=90.,default=12.,
            description="Half-range of the uniform basal deviation around emitted phyllotaxy"),
        sweep_deg=ModelParameterSpec(Float64;unit="deg",minimum=0.,maximum=180.,default=18.,
            description="Half-range of the terminal azimuth change along the blade"),
        sheath_exit=ModelParameterSpec(Bool;default=true,
            description="Expose a new blade at the enclosing sheath on the same culm"),
        local_frame=ModelParameterSpec(Bool;default=true,
            description="Read elevation and azimuth in the upright frame rotated onto the culm"),
    ))
    contour = (
        widths=series("Relative widths on a uniform base-to-tip grid, one row per top rank","ratio"),
        dry_width_ratio=measure("Residual width of the dry distal portion","ratio";maximum=1.),
    )
    _profile_model!(r,"AMAPSim.ExposedOutline@1",ProfileModel{:outline,:exposed},contour)
    _profile_model!(r,"AMAPSim.SenescingOutline@1",ProfileModel{:outline,:senescing},(;contour...,
        dry_fronts=series("Ordered [class, basal rank, date, dry fraction, ...] after senescence onset, ending at 1","rank, degC d, ratio"),
    ))
    return r
end

function _check_lamina_tables(m)
    number(x) = x isa Real && !(x isa Bool) && isfinite(x)
    if haskey(m,:posture) && haskey(m.posture,:directions)
        p=m.posture
        length(p.rank_offset)==length(m.shape.lengths_m) &&
            all(x->number(x) && isinteger(x) && x>=0,p.rank_offset) ||
            throw(ArgumentError("Expected one nonnegative integer posture rank offset per class"))
        rows=p.directions
        isempty(rows) && throw(ArgumentError("Expected at least one pair of blade directions"))
        prev=(0,0.)
        for r in rows
            r isa AbstractVector && length(r)>=4 && iseven(length(r)) &&
                length(r)==length(first(rows)) && all(number,r) &&
                isinteger(r[1]) && r[1]>=1 && r[2]>=0 && (r[1],r[2])>prev &&
                all(j->-90<r[j]<90 && -180<=r[j+1]<=180,3:2:length(r)) ||
                throw(ArgumentError("Expected sorted rank/date rows of paired base (-90,90) and tip [-180,180] elevations"))
            prev=(r[1],r[2])
        end
    elseif haskey(m,:posture)
        rows = m.posture.angles
        isempty(rows) && throw(ArgumentError("Expected at least one posture observation"))
        prev = (0,0.)
        for r in rows
            r isa AbstractVector && length(r)==8 && all(number,r) &&
                isinteger(r[1]) && r[1]>=1 && r[2]>=0 && (r[1],r[2])>prev &&
                -180<=r[3]<=r[4]<=r[5]<=180 && -180<=r[6]<=r[7]<=r[8]<=180 ||
                throw(ArgumentError("Expected unique sorted top ranks and dates with ordered angle quartiles"))
            prev=(r[1],r[2])
        end
    end
    if haskey(m,:outline)
        widths=m.outline.widths
        isempty(widths) && throw(ArgumentError("Expected at least one blade outline"))
        for r in widths
            r isa AbstractVector && length(r)>=2 && all(x->number(x) && 0<=x<=1,r) &&
                maximum(r)==1 && r[end-1]>0 ||
                throw(ArgumentError("Provide widths in [0,1] with unit maximum and a positive penultimate sample"))
        end
        if haskey(m.outline,:dry_fronts)
            rows=m.outline.dry_fronts
            dates=m.shape.senescence_dd
            length(rows)==sum(length,dates) || throw(ArgumentError("Expected a drying curve for every blade"))
            k=0
            for i in eachindex(dates), j in eachindex(dates[i])
                k+=1
                row=rows[k]
                row isa AbstractVector && iseven(length(row)) && length(row)>=4 &&
                    all(number,row) && row[1]==i && row[2]==j && last(row)==1 ||
                    throw(ArgumentError("Expected class $i, rank $j and date/fraction pairs ending at 1"))
                t,p=dates[i][j],0.
                for l in 3:2:length(row)
                    row[l]>t && p<=row[l+1]<=1 ||
                        throw(ArgumentError("Drying dates must increase after onset and dry fractions cannot decrease"))
                    t,p=row[l],row[l+1]
                end
            end
        end
    end
    return
end

# Select the closest observed rank (prefer the upper one on ties), interpolate
# within that rank only and hold the first/last observation outside the grid.
function _posture_bracket(rows,rank,dd)
    i=argmin(j->abs(rows[j][1]-rank),eachindex(rows))
    k=rows[i][1]
    while i<length(rows) && rows[i+1][1]==k && rows[i+1][2]<=dd
        i+=1
    end
    a=rows[i]
    b=i<length(rows) && rows[i+1][1]==k ? rows[i+1] : a
    f=a===b ? 0. : clamp((dd-a[2])/(b[2]-a[2]),0.,1.)
    return a,b,f
end

function _posture_at(rows,rank,dd,u,v)
    a,b,f=_posture_bracket(rows,rank,dd)
    q(j)=(1-f)*a[j]+f*b[j]
    # Fixed quantile per organ. Extend each half IQR linearly to the tails.
    angle(j,z)=q(j)+abs(z)*(q(z<0 ? j-1 : j+1)-q(j))
    return clamp(angle(4,u),-180.,180.),clamp(angle(7,v),-180.,180.)
end

# Draw a single persistent coordinate along a family of paired directions.
# Interpolating two marginal distributions independently breaks curvature.
function _deploying_angles(p,rank,dd,q,expansion)
    a,b,w=_posture_bracket(p.directions,rank,dd)
    lastpair=div(length(a)-4,2)
    z=q*lastpair
    i=floor(Int,z)
    j=3+2i
    k=3+2min(i+1,lastpair)
    at(r,l)=r[j+l]+(z-i)*(r[k+l]-r[j+l])
    angle(l)=(1-w)*at(a,l)+w*at(b,l)
    opening=p.opening_fraction==0 ? 1. : DG.smooth(expansion/p.opening_fraction)
    base=angle(0)
    return 90+opening*(base-90),opening*(base-angle(1))
end

# A rigid tilt preserves the full blade, including its mesh normals and rib.
function _tilt_blade!(blade,path,origin,azimuth,lean)
    iszero(lean) && return
    axis=DG.radial(deg2rad(azimuth)+π/2)
    sn,cs=sincos(deg2rad(lean))
    function point(p)
        v=DG.V(p)-origin
        origin+cs*v+sn*LinearAlgebra.cross(axis,v)+(1-cs)*LinearAlgebra.dot(axis,v)*axis
    end
    for k in eachindex(blade.points)
        blade.points[k]=DG.Point(point(blade.points[k]))
    end
    map!(point,path,path)
    return
end

function _exposed_width(row,f,dry,ratio,t)
    x=(1-f*(1-t))*(length(row)-1)
    i=min(floor(Int,x)+1,length(row)-1)
    u=x-(i-1)
    width=(1-u)*row[i]+u*row[i+1]
    return dry>0 && t>=1-dry ? ratio*width : width
end

function _check_tillering(shape)
    s = shape.values
    n = length(s.lengths_m)
    n > 0 || throw(ArgumentError("A tillering culm needs at least one class"))
    for key in (:axis_stop_dd,:axis_removal_dd)
        haskey(s,key) || continue
        x=s[key]
        length(x)==n && all(v -> v isa Real && !(v isa Bool) && isfinite(v) && v>=0,x) ||
            throw(ArgumentError("Expected one finite non-negative $key per class"))
    end
    for (name,limit,low) in ((:axis_azimuth_deg,360.,-360.),
            (:axis_lean_deg,75.,0.),(:blade_plane_deg,360.,-360.))
        x = s[name]
        length(x)==n && all(v -> v isa Real && !(v isa Bool) && low<=v<=limit, x) ||
            throw(ArgumentError("Invalid angles in $name, expected one per class"))
    end
    for name in (:lengths_m,:widths_m,:sheath_m,:sheath_diameter_m,:internode_m,
                 :internode_diameter_m,:emergence_dd,:collar_dd,:senescence_dd,:removal_dd)
        rows = s[name]
        length(rows)==n || throw(ArgumentError("Class count mismatch in $name"))
        for (i,row) in enumerate(rows)
            row isa AbstractVector && s.lengths_m[i] isa AbstractVector &&
                !isempty(row) && length(row)==length(s.lengths_m[i]) ||
                throw(ArgumentError("Missing or unequal ranks in $name class $i"))
            if name in (:internode_m,:internode_diameter_m,:emergence_dd)
                all(v -> v isa Real && !(v isa Bool) && isfinite(v) && v>=0,row) ||
                    throw(ArgumentError("Expected finite non-negative $name values"))
            else
                _check_series(row,"$name[$i]")
            end
        end
    end
    for i in 1:n
        issorted(s.emergence_dd[i]) && issorted(s.collar_dd[i]) ||
            throw(ArgumentError("Unordered emergence or ligulation in class $i"))
        stop,loss = _culm_clocks(s,i)
        if stop>0
            stop>first(s.emergence_dd[i]) || throw(ArgumentError(
                "Expansion stops before the first tip in class $i"))
        end
        iszero(loss) || loss>max(stop,first(s.emergence_dd[i])) || throw(ArgumentError(
            "Culm removal must follow first emergence and growth arrest in class $i"))
        if iszero(stop) && get(s,:spike_bend_deg,0.)>0
            last(s.collar_dd[i])+s.heading_delay_dd+s.heading_duration_dd < s.grain_fill_end_dd ||
                throw(ArgumentError("Spike bending requires grain_fill_end_dd after heading in class $i"))
        end
        for j in eachindex(s.lengths_m[i])
            # A regressing tiller may senesce without reaching its potential collar.
            onset,collar = s.emergence_dd[i][j],s.collar_dd[i][j]
            finish = iszero(stop) ? collar : max(onset,min(stop,collar))
            onset < collar && finish <= s.senescence_dd[i][j] < s.removal_dd[i][j] ||
                throw(ArgumentError("Inconsistent dates at class $i rank $j"))
            s.internode_m[i][j]==0 || s.internode_diameter_m[i][j]>0 ||
                throw(ArgumentError("Missing internode diameter at class $i rank $j"))
        end
    end
    s.awned_spike_m>=s.spike_m || throw(ArgumentError("Awns cannot shorten the spike"))
    return
end

_culm_clocks(s,i) = haskey(s,:axis_stop_dd) ? (s.axis_stop_dd[i],s.axis_removal_dd[i]) : (0.,0.)

# For a side-on view, scaling the two transverse coordinates multiplies
# the projected area by the same factor. Preserve the longitudinal coordinate
# of every vertex, including the attachment of each awn to its floret.
function _tiller_width!(mesh,origin,d,scale)
    scale==1. && return
    for (j,p) in pairs(mesh.points)
        v = DG.V(p)-origin
        mesh.points[j] = DG.Point(DG.V(p)+(scale-1)*(v-LinearAlgebra.dot(v,d)*d))
    end
end

# The spike tip begins at the flag collar. Once fully exposed the peduncle
# continues to elongate from the final node, *inside* the last sheath.
function _tiller_spike!(stem,top,d,s,i,dd,available,detailed)
    flag = last(s.collar_dd[i])
    onset = max(available,flag+s.heading_delay_dd)
    full = onset+s.heading_duration_dd
    bend = get(s,:spike_bend_deg,0.)
    bend>0 && full>=s.grain_fill_end_dd &&
        throw(ArgumentError("Late emission leaves no time for spike bending in class $i"))
    dd>onset || return
    f = DG.smooth((dd-onset)/s.heading_duration_dd)
    g = DG.smooth((dd-onset-s.heading_duration_dd)/s.heading_duration_dd)
    len = 100s.spike_m*f
    len>1e-6 || return
    ped = 100*(last(s.sheath_m[i])*(1-g)+s.peduncle_m*g)
    base = top + ped*d
    r = 50s.peduncle_diameter_m
    straw = dd>=s.grain_fill_end_dd
    strawpart = DG.Mesh()
    DG.rod!(strawpart,top,base,r,0.65r;sides=10)
    DG.part!(stem,:Peduncle,strawpart,straw ? :dry : :twig)
    rachis = DG.Mesh()
    DG.rod!(rachis,base,base+len*d,0.78r*f,0.13r*f;sides=8)
    florets,bracts,awns = DG.Mesh(),DG.Mesh(),DG.Mesh()
    x = DG.unit(LinearAlgebra.cross(d,DG.radial(deg2rad(s.blade_plane_deg[i]))))
    y = LinearAlgebra.cross(d,x)
    awn = 100*(s.awned_spike_m-s.spike_m)*f
    for j in 1:s.spikelets
        u = (j-1)/(s.spikelets-1)
        a = j*π + 0.4u
        out,side = cos(a)*x+sin(a)*y, cos(a)*y-sin(a)*x
        p = base + len*(0.012+0.842u)*d
        fullness = (0.66+0.34sinpi(u)^0.58)*(0.85+0.15g)
        for k in (detailed ? (-1:1) : (0:0))
            b = p + len*(0.018k*side+0.005out)
            tip = p + len*((0.146-0.017abs(k))*d +
                   fullness*(0.056out+0.029k*side))
            width = (detailed ? 0.018 : 0.038)*len*fullness
            v = tip-b
            DG.tube!(florets,[b+z*v for z in (0.,0.26,0.60,0.84,1.)],
                     width .* [0.26,0.97,1.,0.55,0.04];sides=6)
            if detailed && k!=0
                shell = b + 0.22v + 0.69width*out
                DG.tube!(bracts,[b,shell,shell+0.32v,tip+0.26width*out],
                         width .* [0.5,0.87,0.70,0.025];sides=5)
            end
            awn>0 || continue
            endpt = tip + awn*(1-0.22abs(k))*(d+0.13out+0.065k*side)
            DG.rod!(awns,tip,endpt,0.0028len,0.00042len;sides=4)
        end
    end
    parts = (rachis,florets,bracts,awns)
    for mesh in parts
        _tiller_width!(mesh,base,d,s.spike_width_scale)
    end
    # Rotate the completed meshes together to preserve twist and all joins,
    # including the tube frames of individual florets and awns.
    if bend>0 && dd>full
        angle = bend*DG.smooth((dd-full)/(s.grain_fill_end_dd-full))
        axis = DG.radial(deg2rad(s.axis_azimuth_deg[i])+π/2)
        sn,cs = sincos(deg2rad(angle))
        rotate(v) = cs*v + sn*LinearAlgebra.cross(axis,v) + (1-cs)*LinearAlgebra.dot(axis,v)*axis
        for mesh in parts, (j,p) in pairs(mesh.points)
            mesh.points[j] = DG.Point(base+rotate(DG.V(p)-base))
        end
        d = rotate(d)
    end
    organ = DG.part!(stem,:Spike,rachis,straw ? :panicle : :ear)
    organ[:Expansion] = f
    organ[:VisualBase] = base
    organ[:VisualTip] = base + len*d
    organ[:AwnTip] = base + (100s.awned_spike_m*f)*d
    source = node_id(stem)
    DG.part!(organ,:Spikelet,florets,straw ? :spikelet : :ear;source)
    DG.part!(organ,:Glume,bracts,straw ? :panicle : :husk;source)
    DG.part!(organ,:Awn,awns,straw ? :silk : :midrib;source)
    return
end

# The front travels from tip to base in exposed length coordinates. Its
# thermal clock keeps running after extension stops. Loss is a separate event.
function _blade_dry_fraction(models,s,i,j,dd)
    onset=s.senescence_dd[i][j]
    if !haskey(models,:outline) || !haskey(models.outline,:dry_fronts)
        return DG.smooth((dd-onset)/(s.collar_dd[i][j]-s.emergence_dd[i][j]))
    end
    dd<=onset && return 0.
    offset=sum(k->length(s.lengths_m[k]),1:i-1;init=0)
    row=models.outline.dry_fronts[offset+j]
    t,p=onset,0.
    for k in 3:2:length(row)
        dd<=row[k] && return p+(row[k+1]-p)*(dd-t)/(row[k]-t)
        t,p=row[k],row[k+1]
    end
    return 1.
end

function _tiller_leaf!(leaf,top,d,s,i,j,dd,start,seed,detailed,growth_dd,models,tubes,axis_id)
    stop = s.collar_dd[i][j]
    f = DG.smooth((growth_dd-start)/max(eps(),stop-start))
    f>1e-6 || return
    n = length(s.lengths_m[i])
    u = (j-1)/max(1,n-1)
    dry = _blade_dry_fraction(models,s,i,j,dd)
    # Sheaths overlap, including at a compressed node. Slight taper avoids
    # coincident surfaces for sheaths of equal diameter sharing the same base.
    h = 100s.sheath_m[i][j]*f
    r = 50s.sheath_diameter_m[i][j]*sqrt(f)
    collar = top + h*d
    cylinder = DG.Mesh()
    DG.rod!(cylinder,top,collar,r*(1+0.12*(1-u)),0.96r;sides=12)
    sleeve = DG.part!(leaf,:Sheath,cylinder,dry>0.62 ? :dry : :twig)
    sleeve[:VisualBase] = top
    sleeve[:VisualTip] = collar
    deploying=haskey(models,:posture) && haskey(models.posture,:directions)
    if deploying && models.posture.sheath_exit
        # A compressed node may lie deep inside several older sheaths. Only
        # the exposed blade starts at the outlet. Its own sheath stays attached
        # to its true node. A shorter mature sheath opens out of the tube.
        axial=LinearAlgebra.dot(top,d)
        previous=get(tubes,axis_id,axial)
        tubes[axis_id]=max(previous,axial+h)
        exit=clamp(previous-axial,h,100s.sheath_m[i][j])
        leaf[:SheathTip]=collar
        leaf[:EnclosedDepth]=exit-h
        collar=top+exit*d
    end
    dd>=s.removal_dd[i][j] && return
    rng = stochastic_stream(seed,"tillering/$(node_id(leaf))")
    spread = deploying ? models.posture.azimuth_spread_deg : 12.
    azimuth = leaf[:Phyllotaxy] + deg2rad(s.blade_plane_deg[i]+spread*(2rand(rng)-1))
    if deploying
        p=models.posture
        q=rand(rng)
        rand(rng) # Preserve the sweep, twist and wave draws of RankedPosture.
        rank=n-j+1+p.rank_offset[i]
        angle,bend=_deploying_angles(p,rank,dd,q,f)
        elevation,drop=deg2rad(angle),deg2rad(bend)
        leaf[:BasalElevationDeg],leaf[:BladeDropDeg]=angle,bend
        leaf[:PostureRank]=rank
        leaf[:BladeAzimuthRad]=mod(azimuth,2π)
    elseif haskey(models,:posture)
        angle,bend=_posture_at(models.posture.angles,n-j+1,dd,4rand(rng)-2,4rand(rng)-2)
        elevation,drop=deg2rad(angle),deg2rad(bend)
        leaf[:BasalElevationDeg],leaf[:BladeDropDeg]=angle,bend
    else
        angle = (1-u)*s.basal_elevation_deg+u*s.apical_elevation_deg+8*(rand(rng)-0.5)
        elevation = deg2rad((1-f)*84+f*angle)
        drop = deg2rad(f*(s.blade_bend_deg*(1-0.44u)*(0.90+0.2rand(rng))+26dry))
    end
    roll = deg2rad(f*s.blade_twist_deg*(2rand(rng)-1))
    sweep = deg2rad(f*(deploying ? models.posture.sweep_deg : 18.)*(2rand(rng)-1))
    blade = DG.Mesh()
    len,wid = 100s.lengths_m[i][j]*f,100s.widths_m[i][j]*sqrt(f)
    steps=detailed ? 36 : 16
    if haskey(models,:outline)
        o=models.outline
        row=o.widths[min(end,n-j+1)]
        form=t->_exposed_width(row,f,dry,o.dry_width_ratio,t)
        # PlantGeom normalizes by the sampled maximum. Keep the actual width
        # of the exposed tip even if the widest part is still in the sheath.
        wid=100s.widths_m[i][j]*maximum(k->form(k/steps),0:steps)
    else
        form=:grass
    end
    path = DG.blade!(blade,collar,azimuth,elevation,len,wid;
        form,drop,roll,sweep,phase=2π*rand(rng),camber=0.25,
        wave=0.055,steps,across=detailed ? 4 : 2)
    deploying && models.posture.local_frame &&
        _tilt_blade!(blade,path,collar,s.axis_azimuth_deg[i],s.axis_lean_deg[i])
    fresh = f<0.7 ? :young : u<0.45 ? :old : :blade
    material = dry>0.32 ? :dry : fresh
    DG.attach!(leaf,blade,material)
    if haskey(models,:outline) && haskey(models.outline,:dry_fronts)
        leaf[:BladeSteps] = steps
        leaf[:GreenMaterial] = fresh
    end
    leaf[:Expansion] = f
    leaf[:Senescence] = dry
    leaf[:VisualBase] = collar
    leaf[:VisualTip] = last(path)
    leaf[:Length] = len
    leaf[:Width] = wid
    leaf[:VisibleFromDD] = start
    detailed || return
    rib = DG.Mesh()
    DG.tube!(rib,path,range(0.019wid,0.001wid;length=length(path));sides=5)
    DG.part!(leaf,:Midrib,rib,material===:dry ? :dry : :midrib)
    deploying && models.posture.sheath_exit && f<1 && return
    ring = DG.Mesh()
    DG.rod!(ring,collar-0.12r*d,collar+0.20r*d,1.08r,1.02r;sides=12)
    DG.part!(leaf,:Collar,ring,material===:dry ? :dry : :node)
    return
end

function profile_geometry(shape::_TilleringShape,plant::ProfiledPlant;
                          bending=nothing,detailed=true,kwargs...)
    isnothing(bending) && isempty(kwargs) ||
        throw(ArgumentError("Tillering culms support only the detailed keyword"))
    scene = deepcopy(plant.result.topology.scene)
    nodes = collect(traverse(scene, identity))
    stems = filter(n -> symbol(n)===:Internode && !_is_runtime_scaffold(n),nodes)
    leaves = Dict(n[:BearerInternodeID]=>n for n in nodes if symbol(n)===:Leaf)
    s = shape.values
    dd = DG.time(plant)*s.degree_days_per_unit
    # Process each bearer before its successors and laterals. Each new axis
    # starts at its actual bearing node, including compressed basal ranks.
    tips = Dict{Int,DG.V}()
    tubes = Dict{Int,Float64}()
    sort!(stems;by=node_id)
    for stem in stems
        axis = _mtg_owner_axis(stem)
        i,j = Int(stem[:PhysiologicalAge]),_axis_internode_index(stem,0)
        i in eachindex(s.lengths_m) && j in eachindex(s.lengths_m[i]) ||
            throw(ArgumentError("Missing culm class $i or rank $j"))
        stop,loss = _culm_clocks(s,i)
        growth_dd = iszero(stop) ? dd : min(dd,stop)
        base = if j>1
            tips[node_id(axis)]
        elseif !isnothing(stem[:BearerInternodeID])
            tips[Int(stem[:BearerInternodeID])]
        else
            DG.V(_axis_plant_position(axis))
        end
        d = DG.dir(deg2rad(s.axis_azimuth_deg[i]),deg2rad(90-s.axis_lean_deg[i]))
        t = stem[:EmissionTime]*s.degree_days_per_unit
        start = max(t,s.emergence_dd[i][j])
        f = DG.smooth((growth_dd-start)/max(eps(),s.collar_dd[i][j]-start))
        len = 100s.internode_m[i][j]*f
        top = base + len*d
        tips[node_id(axis)] = tips[node_id(stem)] = top
        stem[:VisualBase],stem[:VisualTip],stem[:Expansion] = base,top,f
        if len>1e-6
            r = 50s.internode_diameter_m[i][j]*sqrt(f)
            stalk = DG.Mesh()
            DG.rod!(stalk,base,top,r,0.98r;sides=10)
            DG.attach!(stem,stalk,dd>=s.senescence_dd[i][j] ? :dry : :twig)
        end
        # A regressing culm may carry fertile tillers. Keep the stalk and
        # attachment sites even when the last leaf and sheath are gone.
        loss>0 && dd>=loss && continue
        leaf = get(leaves,node_id(stem),nothing)
        if !isnothing(leaf) && organ_is_active(leaf)
            onset = max(start,leaf[:EmissionTime]*s.degree_days_per_unit)
            _tiller_leaf!(leaf,top,d,s,i,j,dd,onset,plant.result.seed,detailed,growth_dd,plant.profile.models,tubes,node_id(axis))
        end
        iszero(stop) && j==length(s.lengths_m[i]) && _tiller_spike!(stem,top,d,s,i,dd,t,detailed)
    end
    PlantGeom.bump_scene_version!(scene)
    return scene
end
