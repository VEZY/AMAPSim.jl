# With no saved selection, retain the original table that follows the curve editor.
function _visible_reference_columns(draft, selected)
    isnothing(draft.reference_columns) || return draft.reference_columns
    columns = [115, 116, 19]
    selected.kind == :curve && !(selected.index in columns) && push!(columns, selected.index)
    return columns
end

function _reference_column_controls(session, draft, rule, errors)
    edit = Observable{Any}(nothing)
    on(session, edit) do action
        _guard(errors) do
            current = _visible_reference_columns(draft[], rule[])
            index = Int(action["index"])
            columns = if action["show"]
                unique([current; index])
            else
                filter(!=(index), current)
            end
            draft[] = _axis_set_columns(draft[], columns)
        end
    end
    function chooser(specs, label, caption, show_column)
        isempty(specs) && return DOM.span()
        options = [DOM.option(rule_name(s); value=s.index) for s in specs]
        selector = DOM.select(options...; name="curve", ariaLabel=label)
        return DOM.form(_field(label, selector), DOM.button(caption; type="submit");
            class="ra-tools", onsubmit=js"""event => {
                event.preventDefault();
                const index = Number(event.currentTarget.elements.namedItem('curve').value);
                $(edit).notify({index, show: $(show_column)});
            }""")
    end
    controls = map(session, draft, rule) do d, selected
        visible = _visible_reference_columns(d, selected)
        shown = [only(s for s in RULES if s.index == index) for index in visible]
        available = sort([s for s in RULES if !(s.index in visible)]; by=rule_name)
        DOM.div(chooser(available, "Available axis curves", "Add column", true),
            chooser(shown, "Displayed axis curves", "Remove column", false))
    end
    return DOM.details(DOM.summary("Table columns"), controls)
end

function _reference_ages(draft, curves)
    ages = collect(keys(draft.labels))
    for curve in curves
        append!(ages, Int.(curve.positions .+ 1))
    end
    return sort!(unique!(ages))
end
