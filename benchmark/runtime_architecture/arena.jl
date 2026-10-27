"""Experimental compact topology sharing MTG's attribute columns.

Only benchmark code imports the column-store internals. This is deliberately a
backend experiment, not a new supported AMAPSim storage API.
"""
module ArchitectureArenaPrototype
using AMAPSim
import MultiScaleTreeGraph as MTG
import PlantSimEngine as PSE
import PlantGeom

mutable struct ArenaStore
    parents::Vector{Int}
    first::Vector{Int}
    last::Vector{Int}
    next::Vector{Int}
    previous::Vector{Int}
    counts::Vector{Int}
    encodings::Vector{MTG.NodeMTG}
    alive::BitVector
    attributes::MTG.MTGAttributeStore
end
ArenaStore() = ArenaStore(Int[],Int[],Int[],Int[],Int[],Int[],MTG.NodeMTG[],BitVector(),MTG.MTGAttributeStore())
struct ArenaNode <: MTG.AbstractMTGNode
    store::ArenaStore
    id::Int
end
struct ArenaAttrs <: AbstractDict{Symbol,Any}
    store::ArenaStore
    id::Int
end
struct ArenaChildren <: AbstractVector{ArenaNode}
    node::ArenaNode
end
Base.:(==)(a::ArenaNode,b::ArenaNode)=getfield(a,:store)===getfield(b,:store)&&getfield(a,:id)==getfield(b,:id)
Base.isequal(a::ArenaNode,b::ArenaNode)=a==b
Base.hash(n::ArenaNode,h::UInt)=hash(getfield(n,:id),hash(objectid(getfield(n,:store)),h))
function checked(n::ArenaNode)
    s=getfield(n,:store);id=getfield(n,:id)
    1<=id<=length(s.alive)&&s.alive[id] || throw(ArgumentError("removed or unknown arena node $id"))
    return s,id
end
function bucket(a::ArenaAttrs)
    s=a.store;id=a.id
    1<=id<=length(s.alive)&&s.alive[id] || throw(ArgumentError("removed or unknown arena attribute row $id"))
    bid=s.attributes.node_bucket[id];row=s.attributes.node_row[id]
    return s.attributes.buckets[bid],row
end
MTG.node_id(n::ArenaNode)=getfield(n,:id)
MTG.node_mtg(n::ArenaNode)=begin s,id=checked(n);s.encodings[id] end
MTG.node_attributes(n::ArenaNode)=begin checked(n);ArenaAttrs(getfield(n,:store),getfield(n,:id)) end
MTG.node_mtg!(n::ArenaNode,e::MTG.NodeMTG)=begin s,id=checked(n);s.encodings[id]=e;n end
Base.parent(n::ArenaNode)=begin s,id=checked(n);p=s.parents[id];iszero(p) ? nothing : ArenaNode(s,p) end
MTG.children(n::ArenaNode)=begin checked(n);ArenaChildren(n) end
Base.size(c::ArenaChildren)=(length(c),)
Base.length(c::ArenaChildren)=begin s,id=checked(c.node);s.counts[id] end
Base.IndexStyle(::Type{ArenaChildren})=IndexLinear()
function Base.getindex(c::ArenaChildren,i::Int)
    s,id=checked(c.node);1<=i<=s.counts[id]||throw(BoundsError(c,i))
    if i<=cld(s.counts[id],2)
        child=s.first[id];for _ in 2:i;child=s.next[child];end
    else
        child=s.last[id];for _ in (i+1):s.counts[id];child=s.previous[child];end
    end
    return ArenaNode(s,child)
end
function Base.iterate(c::ArenaChildren,state=nothing)
    s,id=checked(c.node);child=state===nothing ? s.first[id] : state
    iszero(child) && return nothing
    return ArenaNode(s,child),s.next[child]
end
Base.getindex(a::ArenaAttrs,key::Symbol)=begin b,r=bucket(a);i=get(b.col_index,key,0);iszero(i)&&throw(KeyError(key));c=b.columns[i];c.present[r]||throw(KeyError(key));c.data[r] end
Base.getindex(a::ArenaAttrs,key)=a[Symbol(key)]
Base.get(a::ArenaAttrs,key::Symbol,default)=begin b,r=bucket(a);MTG._get_value(b,r,key,default) end
Base.haskey(a::ArenaAttrs,key::Symbol)=begin b,r=bucket(a);i=get(b.col_index,key,0);!iszero(i)&&MTG._row_has_value(b.columns[i],r) end
Base.setindex!(a::ArenaAttrs,value,key::Symbol)=begin b,r=bucket(a);MTG._set_value_bound!(b,r,key,value) end
Base.setindex!(a::ArenaAttrs,value,key)=setindex!(a,value,Symbol(key))
function Base.delete!(a::ArenaAttrs,key::Symbol)
    b,r=bucket(a);i=get(b.col_index,key,0);iszero(i)||MTG._mark_row_absent!(b.columns[i],r);return a
end
Base.length(a::ArenaAttrs)=begin b,r=bucket(a);sum((MTG._row_has_value(c,r) for c in b.columns);init=0) end
@inline _entry(c::MTG.Column,r,i)=c.present[r] ? (Pair{Symbol,Any}(c.name,c.data[r]),i+1) : nothing
function Base.iterate(a::ArenaAttrs,i::Int=1)
    b,r=bucket(a)
    while i<=length(b.columns)
        v=_entry(b.columns[i],r,i)::Union{Nothing,Tuple{Pair{Symbol,Any},Int}}
        v===nothing||return v;i+=1
    end
    return nothing
end
Base.keys(a::ArenaAttrs)=Symbol[k for(k,_)in a]
Base.getindex(n::ArenaNode,k::Symbol)=get(MTG.node_attributes(n),k,nothing)
Base.getindex(n::ArenaNode,k::Integer)=MTG.children(n)[k]
Base.getindex(n::ArenaNode,k)=getindex(n,Symbol(k))
Base.setindex!(n::ArenaNode,v,k::Symbol)=setindex!(MTG.node_attributes(n),v,k)
Base.setindex!(n::ArenaNode,v,k)=setindex!(MTG.node_attributes(n),v,Symbol(k))
Base.haskey(n::ArenaNode,k::Symbol)=haskey(MTG.node_attributes(n),k)
Base.hasproperty(n::ArenaNode,k::Symbol)=haskey(n,k)
Base.getproperty(n::ArenaNode,k::Symbol)=getindex(n,k)
Base.setproperty!(n::ArenaNode,k::Symbol,v)=setindex!(n,v,k)
Base.propertynames(n::ArenaNode)=keys(MTG.node_attributes(n))
MTG._node_store(n::ArenaNode)=getfield(n,:store).attributes
MTG.new_id(n::ArenaNode)=length(getfield(n,:store).alive)+1
function MTG.get_node(n::ArenaNode,id::Int)
    s,_=checked(n);1<=id<=length(s.alive)&&s.alive[id]||return nothing
    candidate=ArenaNode(s,id);p=candidate
    while p!==nothing;p==n&&return candidate;p=parent(p);end
    return nothing
end
function attach!(s,id,parent_id)
    iszero(parent_id)&&return
    old=s.last[parent_id];s.parents[id]=parent_id;s.previous[id]=old;s.next[id]=0
    iszero(old) ? (s.first[parent_id]=id) : (s.next[old]=id)
    s.last[parent_id]=id;s.counts[parent_id]+=1
end
function detach!(s,id)
    p=s.parents[id];iszero(p)&&return
    a=s.previous[id];b=s.next[id]
    iszero(a) ? (s.first[p]=b) : (s.next[a]=b)
    iszero(b) ? (s.last[p]=a) : (s.previous[b]=a)
    s.counts[p]-=1;s.parents[id]=0;s.previous[id]=0;s.next[id]=0
end
function add!(s::ArenaStore,id::Int,parent_id::Int,e::MTG.NodeMTG,attributes)
    id>0||throw(ArgumentError("positive ids required"))
    id<=length(s.alive)&&throw(ArgumentError("arena ids are never reused"))
    while length(s.alive)<id
        push!(s.parents,0);push!(s.first,0);push!(s.last,0);push!(s.next,0);push!(s.previous,0);push!(s.counts,0)
        push!(s.encodings,e);push!(s.alive,false)
    end
    attrs=Dict{Symbol,Any}(pairs(attributes))
    MTG._add_node_with_attrs!(s.attributes,id,e.symbol,attrs)
    s.encodings[id]=e;s.alive[id]=true;attach!(s,id,parent_id)
    return ArenaNode(s,id)
end
function MTG.add_node!(p::ArenaNode,id::Int,e::MTG.NodeMTG,attrs)
    s,pid=checked(p);return add!(s,id,pid,e,attrs)
end
function MTG.reparent!(n::ArenaNode,p::Union{Nothing,ArenaNode})
    s,id=checked(n);pid=0
    if p!==nothing
        ps,pid=checked(p);ps===s||throw(ArgumentError("cross-arena reparent is unsupported"))
        cur=pid
        while !iszero(cur);cur==id&&throw(ArgumentError("cycle"));cur=s.parents[cur];end
    end
    s.parents[id]==pid&&return n
    detach!(s,id);attach!(s,id,pid);return n
end
function MTG.prune!(n::ArenaNode)
    s,id=checked(n);p=parent(n);p===nothing&&throw(ArgumentError("cannot prune root"))
    victims=MTG.traverse(n,MTG.node_id;type=Int)
    detach!(s,id)
    for victim in victims;MTG._remove_node!(s.attributes,victim);s.alive[victim]=false;end
    return p
end
function MTG.delete_node!(n::ArenaNode)
    isempty(MTG.children(n))||throw(ArgumentError("prototype delete_node! only supports leaf rollback; use prune! for subtrees"))
    return MTG.prune!(n)
end
struct ArenaAttributeRef{T} <: Ref{T}
    node::ArenaNode
    key::Symbol
end
function Base.getindex(ref::ArenaAttributeRef{T}) where T
    b,r=bucket(MTG.node_attributes(ref.node));i=get(b.col_index,ref.key,0)
    iszero(i)&&throw(KeyError(ref.key));c=b.columns[i];MTG._row_has_value(c,r)||throw(KeyError(ref.key))
    if c isa MTG.Column{T};return (@inbounds c.data[r])::T
    elseif c isa MTG.Column{Union{Nothing,T}};return (@inbounds c.data[r])::T
    end
    return c.data[r]::T
end
function Base.setindex!(r::ArenaAttributeRef{T},v) where T
    r[] # Reject removed or externally retyped variables before writing.
    return setindex!(r.node,convert(T,v),r.key)
end
MTG.attribute_ref(n::ArenaNode,key,::Type{T}) where T=begin value=MTG.node_attributes(n)[Symbol(key)];value isa T||throw(ArgumentError("attribute type mismatch"));ArenaAttributeRef{T}(n,Symbol(key)) end

# PlantGeom's current Node constraint is bridged only for this owned prototype
# type. Its scientific attribute updates and scene-version logic stay unchanged.
PlantGeom._node_from(n::ArenaNode)=n
function PlantGeom._apply_growth_attrs!(n::ArenaNode,attrs::Union{NamedTuple,AbstractDict})
    for(k,v)in pairs(attrs);n[Symbol(k)]=v;end;return n
end
AMAPSim.build_model(n::ArenaNode;kwargs...)=AMAPSim._build_model(n;kwargs...)
function convert_topology(topology)
    store=ArenaStore();nodes=Dict{Int,ArenaNode}()
    sources=MTG.traverse(topology.scene,identity;type=typeof(topology.scene))
    for source in sort(sources;by=MTG.node_id)
        id=MTG.node_id(source)
        nodes[id]=add!(store,id,0,MTG.node_mtg(source),MTG.node_attributes(source))
    end
    for source in sources
        p=parent(source)
        p===nothing||attach!(store,MTG.node_id(source),MTG.node_id(p))
    end
    values=map(fieldnames(typeof(topology))) do name
        source=getfield(topology,name);source===nothing ? nothing : nodes[MTG.node_id(source)]
    end
    return AMAPSim.AMAPSimTopology(values...)
end
function materialize(root::ArenaNode)
    N=MTG.Node{MTG.NodeMTG,Dict{Symbol,Any}};nodes=Dict{Int,N}()
    for n in MTG.traverse(root,identity;type=ArenaNode)
        p=parent(n);parent_node=p===nothing ? nothing : nodes[MTG.node_id(p)]
        attrs=Dict{Symbol,Any}(pairs(MTG.node_attributes(n)))
        node=MTG.Node(MTG.node_id(n),parent_node,N[],MTG.node_mtg(n),attrs,nothing)
        parent_node===nothing||MTG.addchild!(parent_node,node);nodes[MTG.node_id(n)]=node
    end
    return nodes[MTG.node_id(root)]
end

"""Shared scalar cells for NEW source-backed objects; caller owns the graph.

All scientific attributes are included here to preserve ordinary status shape.
A separate selection experiment must explicitly declare its observed variables.
"""
function shared_status(node,adapted,initial)
    refs=Dict{Symbol,Any}()
    attrs=MTG.node_attributes(node)
    for(key,value)in pairs(attrs)
        key===:plantsimengine_status&&(value===nothing ? continue : error("reserved runtime field"))
        refs[key]=MTG.attribute_ref(node,key,value===nothing ? Any : typeof(value))
    end
    for (source,explicit) in ((adapted,false),(initial,true))
        source===nothing&&continue
        source_values=source isa PSE.Status ? NamedTuple(source) : source
        for(key,value)in pairs(source_values)
            key=Symbol(key);key===:plantsimengine_status&&(value===nothing ? continue : error("reserved runtime field"))
            # The AMAPSim adapter shallowly passes scientific attrs through.
            # Keep their source cells. A distinct mutable adapter value and
            # every explicit initial overlay retain private ownership.
            if !explicit&&key!==:node&&haskey(attrs,key)&&attrs[key]===value
                continue
            end
            refs[key]=Ref(value)
        end
    end
    refs[:node]=Ref(node)
    names=Tuple(keys(refs));cells=Tuple(Base.values(refs))
    return PSE.Status(NamedTuple{names}(cells))
end
end
