"""Fit three diameter laws to branch groups, weighted by branch count."""
module RubiGrouped

using Printf: @printf

include("diameters.jl")

const EXAMPLE = joinpath(@__DIR__, "branch_means.csv")

# The kit uses a numeric, comma-separated table with decimal points.
function read_groups(path)
    x, y, w = Float64[], Float64[], Int[]
    open(path) do io
        header = strip.(split(readline(io), ','))
        names = ["mean_area_cm2", "mean_diameter_mm", "branches"]
        sort(header) == sort(names) || throw(ArgumentError("Expected columns $(join(names, ", "))"))
        columns = indexin(names, header)
        for (i, line) in enumerate(eachline(io))
            isempty(strip(line)) && continue
            fields = strip.(split(line, ','))
            length(fields) == 3 || throw(ArgumentError("Expected three fields on line $(i+1)"))
            area, diameter, count = fields[columns]
            push!(x, parse(Float64, area))
            push!(y, parse(Float64, diameter))
            push!(w, parse(Int, count))
        end
    end
    all(>(0), w) || throw(ArgumentError("Each group must represent at least one branch"))
    all(>(0), x) && length(unique(x)) >= 2 ||
        throw(ArgumentError("Supply at least two distinct positive group areas"))
    return x, y, w
end

"""
    RubiGrouped.fit([path])

Read `branch_means.csv` or another table with the same three columns and fit
each curve. The returned errors describe group means, not individual branches.
"""
function fit(path=EXAMPLE)
    x, y, w = read_groups(path)
    function estimate(law)
        p = RubiDiameters.fit(law, x, y, w)
        prediction = RubiDiameters.predict.(law, x, Ref(p))
        rmse = sqrt(sum(w .* (prediction .- y).^2) / sum(w))
        return (coefficient=p[1], exponent=length(p) == 1 ? 1.0 : p[2], group_rmse_mm=rmse)
    end
    return (proportional=estimate(:proportional), section=estimate(:section), floor=estimate(:floor))
end

function main(args)
    length(args) <= 1 || throw(ArgumentError("Usage: julia grouped.jl [branch_means.csv]"))
    estimates = isempty(args) ? fit() : fit(only(args))
    @printf("%-16s %12s %10s %16s\n", "Model", "Coefficient", "Exponent", "Group RMSE (mm)")
    for (law, row) in pairs(estimates)
        @printf("%-16s %12.5f %10.5f %16.5f\n", law, row.coefficient, row.exponent, row.group_rmse_mm)
    end
end

end

if abspath(PROGRAM_FILE) == @__FILE__
    RubiGrouped.main(ARGS)
end
