function _organ_status(
    adapter::MTGObjectAdapter,
    node,
    initial_status;
    use_status_adapter::Bool=true,
)
    # Keep this call before reading node attributes: a status accessor may
    # initialize attributes that must participate in the merged status.
    adapted_status = use_status_adapter ? adapter.status(node) : nothing
    data = Dict{Symbol,Any}()
    _status_data!(data, MultiScaleTreeGraph.node_attributes(node))
    _status_data!(data, adapted_status)
    data[:node] = node
    _status_data!(data, initial_status)
    data[:node] = node
    status_names = Tuple(keys(data))
    status_values = Tuple(values(data))
    return _organ_status_from_values(Val(status_names), status_values)
end
