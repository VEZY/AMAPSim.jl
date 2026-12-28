# Recurrent flowering on existing internodes. All times use the FPA clock.
function _register_bearing!(r)
    number(unit,label;lo=0.,hi=nothing) = ModelParameterSpec(Float64;unit,minimum=lo,maximum=hi,description=label)
    size(label) = number("cm",label;lo=nextfloat(0.))
    duration(label) = number("development_time",label;lo=nextfloat(0.))
    time(label) = number("development_time",label)
    _profile_model!(r,"AMAPSim.WoodBearing@1",ProfileModel{:bearing,:wood},(
        bearing_ages=ModelParameterSpec(AbstractVector;unit="physiological_age",description="Bearer physiological ages"),
        bearing_first_rank=ModelParameterSpec(Int;minimum=1,unit="rank",description="First eligible local rank"),
        bearing_age_min=time("Minimum age of wood at bloom"),
        bearing_age_max=duration("Maximum age of wood at bloom"),
        bloom_onset=time("First season onset"),
        bloom_period=duration("Time between seasons"),
        bloom_spread=time("Maximum delay of a site within its season"),
        bloom_duration=duration("Duration of anthesis"),
        fruit_duration=duration("Fruit growth time after anthesis"),
        ripe_duration=duration("Retention after ripening"),
        bloom_probability=number("probability","Chance of flowering at an eligible site";hi=1.),
        set_probability=number("probability","Conditional probability of set per flower";hi=1.),
        flowers_per_site=ModelParameterSpec(Int;unit="count",minimum=1,maximum=32,description="Flowers per flowering site"),
        flower_diameter_cm=size("Corolla diameter"), fruit_length_cm=size("Mature fruit length"),
        fruit_width_cm=size("Mature equatorial width"),
        fruit_mode=ModelParameterSpec(Symbol;allowed=(:berry,:ribbed),description="Berry or longitudinally ridged fruit"),
    ))
end

function _check_bearing(models)
    b = models.bearing
    !isempty(b.bearing_ages) && all(x->x isa Integer && !(x isa Bool) && x>0,b.bearing_ages) ||
        throw(ArgumentError("Supply positive physiological ages in bearing_ages"))
    b.bearing_age_max >= b.bearing_age_min || throw(ArgumentError("Empty bearing age range"))
    b.bloom_spread < b.bloom_period || throw(ArgumentError("Flowering spread must be shorter than a season"))
    b.bloom_duration+b.fruit_duration+b.ripe_duration <= b.bloom_period+1e-10 ||
        throw(ArgumentError("Cohorts on a single site cannot overlap"))
    (haskey(models,:cluster) || haskey(models,:head)) &&
        throw(ArgumentError("Use one reproductive model per profile"))
end

function _corolla!(node,center,d,u,v,width)
    petals,heart=DG.Mesh(),DG.Mesh()
    for j in 0:4
        p = cospi(2j/5)*u + sinpi(2j/5)*v
        DG.ellipsoid!(petals,center+0.235width*p,p+0.18d,0.53width,0.107width;sides=7,rings=4)
    end
    DG.ellipsoid!(heart,center+0.065width*d,d,0.20width,0.11width;sides=7,rings=4)
    flower = DG.part!(node,:Flower,petals,:petal)
    DG.part!(node,:Anthers,heart,:pollen)
    flower
end

function _fruit_body!(node,base,d,len,width,ridges,ripe)
    fruit=DG.Mesh()
    center=base+0.5len*d
    if ridges
        sides,rings=40,14
        DG.ellipsoid!(fruit,center,d,len,0.5width;sides,rings)
        for i in 1:rings-1, j in 1:sides
            k=(i-1)*sides+j
            a=base+0.5len*(1-cospi(i/rings))*d
            # Ten ribs with alternating prominence and a narrower distal end.
            taper=1.0-0.18*(i/rings)^4
            f=taper*(0.925+0.06cospi(20j/sides)+0.015cospi(10j/sides))
            fruit.points[k]=DG.Point(a+f*(DG.V(fruit.points[k])-a))
        end
    else
        DG.ellipsoid!(fruit,center,d,len,0.5width;sides=10,rings=7)
    end
    material = ripe ? (ridges ? :goldfruit : :redfruit) : :unripe
    part = DG.part!(node,:Fruit,fruit,material)
    part[:Ripe]=ripe
    part[:VisualTip]=base+len*d
    part
end

function _wood_bearing!(rows,by_id,plant)
    b=plant.profile.models.bearing
    now=DG.time(plant)
    now < b.bloom_onset && return
    for r in rows
        r.organ_symbol === :Internode && r.axis_internode_index >= b.bearing_first_rank || continue
        n=by_id[r.organ_id]
        n[:PhysiologicalAge] in b.bearing_ages || continue
        n[:EmissionTime]+b.bearing_age_min <= now || continue
        # The phase and insertion angle persist across seasons. Season-specific
        # flowering and fruit set use separate, time-independent streams.
        rng=stochastic_stream(plant.result.seed,"view/bearing/$(r.organ_id)")
        start=b.bloom_onset+b.bloom_spread*rand(rng)
        now >= start || continue
        season=floor(Int,(now-start)/b.bloom_period)
        bloom=start+season*b.bloom_period
        b.bearing_age_min <= bloom-n[:EmissionTime] <= b.bearing_age_max || continue
        elapsed=now-bloom
        elapsed < b.bloom_duration+b.fruit_duration+b.ripe_duration || continue
        phase=2π*rand(rng)
        rng=stochastic_stream(plant.result.seed,"view/bloom/$(r.organ_id)/$season")
        rand(rng)<b.bloom_probability || continue
        stem=DG.unit(n[:VisualTip]-n[:VisualBase])
        ref=abs(stem[3])<0.92 ? DG.UP : DG.EAST
        e=DG.unit(LinearAlgebra.cross(stem,ref))
        f=LinearAlgebra.cross(stem,e)
        ribbed=b.fruit_mode===:ribbed
        flower=elapsed < b.bloom_duration
        fill=clamp((elapsed-b.bloom_duration)/b.fruit_duration,0.,1.)
        for k in 1:b.flowers_per_site
            sets=rand(rng)<b.set_probability
            flower || sets || continue
            a=phase+2π*(k-1)/b.flowers_per_site
            out=cos(a)*e+sin(a)*f
            side=LinearAlgebra.cross(stem,out)
            origin=n[:VisualTip]+0.5n[:VisualDiameterCm]*out
            length=flower ? 0.62b.flower_diameter_cm : (ribbed ? 0.26 : 0.52)*b.fruit_width_cm
            base=origin+length*out
            twig=DG.Mesh()
            DG.rod!(twig,origin,base,0.08length,0.05length;sides=5)
            DG.part!(n,:Pedicel,twig,:petiole)
            if flower
                part=_corolla!(n,base,out,side,stem,b.flower_diameter_cm)
            else
                g=0.17+0.83DG.smooth(fill)
                d=DG.unit(out-(ribbed ? 1.55 : 0.47)*DG.UP)
                part=_fruit_body!(n,base,d,b.fruit_length_cm*g,b.fruit_width_cm*g,ribbed,fill>=1)
            end
            part[:BloomTime]=bloom
            part[:FlowerSlot]=k
            part[:VisualBase]=base
        end
    end
end
