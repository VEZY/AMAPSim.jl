"""Reproduce the individual-tree calibration and check the tutorial figures."""
module RubiReplay

using Artifacts
using JSON
using SHA
using Tar

include("diameters.jl")
include("calibration.jl")
include("leaf_history.jl")
include("field.jl")
include("coffee_harvest.jl")
include("coffee_emissions.jl")

const ROOT = normpath(joinpath(@__DIR__, "..", "..", ".."))
const FIELD_HASH = artifact_hash("rubi_s3", joinpath(@__DIR__, "Artifacts.toml"))
const REFERENCE = joinpath(ROOT, "docs", "src", "assets", "rubi", "s3.mjs")

# Hash the contents and filenames, independent of tar headers. Build inside
# a private temporary directory rather than installing field data globally.
function checked_tar(dir)
    buffer = IOBuffer()
    Tar.create(dir, buffer)
    data = take!(buffer)
    Tar.tree_hash(IOBuffer(data)) == string(FIELD_HASH) ||
        error("Unexpected Rubi S3 field tables. Check the original OPFs and extraction version.")
    return data
end

function extract_zip(source, dir)
    extract_fields(source, dir)
    return checked_tar(dir)
end

"""Create a local S3 artifact from the original OPFs, with no simulation or upload."""
function pack(source, destination; scratch=tempdir())
    ispath(destination) && throw(ArgumentError("Output already exists: $destination"))
    data = mktempdir(scratch) do dir
        extract_zip(abspath(source), dir)
    end
    write(destination, data)
    return (; path=abspath(destination), sha256=bytes2hex(sha256(data)), tree=string(FIELD_HASH))
end

function field_inputs(source, dir)
    if isnothing(source)
        artifact_exists(FIELD_HASH) ||
            error("Provide an authorized Rubi S3 .tar or original OPF .zip to RubiReplay.replay.")
        installed = artifact_path(FIELD_HASH)
        checked_tar(installed)
        return installed
    end
    if endswith(lowercase(source), ".zip")
        extract_zip(abspath(source), dir)
    else
        Tar.tree_hash(source) == string(FIELD_HASH) || error("Unexpected Rubi S3 artifact")
        Tar.extract(source, dir)
        checked_tar(dir)
    end
    return dir
end

function compare(actual, expected, path="Rubi")
    if expected isa AbstractDict
        Set(keys(actual)) == Set(keys(expected)) || error("Fields differ at $path")
        for (key, value) in expected
            compare(actual[key], value, "$path.$key")
        end
    elseif expected isa AbstractVector
        length(actual) == length(expected) || error("Lengths differ at $path")
        for i in eachindex(expected)
            compare(actual[i], expected[i], "$path[$i]")
        end
    elseif expected isa AbstractFloat
        isapprox(actual, expected; rtol=1e-5, atol=1e-6) ||
            error("$path differs: $actual vs $expected")
    else
        actual == expected || error("$path differs: $actual vs $expected")
    end
    return nothing
end

# Store only the precision used by the tutorial so inconsequential
# floating-point noise does not turn a count of 538.5 into 538.5000000000003.
_rounded(x::AbstractFloat) = round(x; digits=8)
_rounded(x::Union{NamedTuple,Tuple,AbstractArray}) = map(_rounded, x)
_rounded(x) = x

render(result) = "export default " * JSON.json(_rounded(result); pretty=2) * ";\n"

function summary(text)
    startswith(text, "export default ") && endswith(strip(text), ";") ||
        error("Expected an aggregate JavaScript data module")
    return JSON.parse(chopsuffix(chopprefix(strip(text), "export default "), ";"))
end

"""
    replay([source]; output=nothing, scratch=tempdir())

Read the ten S3 OPFs in a ZIP or the four tables in the local tar artifact.
Simulate both diameter laws, refit on each training split, and check all
summaries. Optionally save the verified module to a new file.
"""
function replay(source=nothing; output=nothing, scratch=tempdir())
    !isnothing(output) && ispath(output) && throw(ArgumentError("Output already exists: $output"))
    return mktempdir(scratch) do work
        field = field_inputs(source, joinpath(work, "field"))
        sim = CoffeeHarvest.generate(joinpath(work, "sim"))
        CoffeeEmissions.generate(sim)
        text = render(calibrate(field, sim))
        actual = summary(text)
        reference = read(REFERENCE, String)
        compare(actual, summary(reference))
        isnothing(output) || write(output, text)
        history = actual.history
        return (; trees=actual.trees, branches=actual.retained,
                emitted=last(history.cohorts).emitted, standing=last(history.cohorts).standing,
                standing_rmse_mm=history.scores.standing.power.rmse,
                historical_rmse_mm=history.scores.historical.power.rmse,
                byte_identical=text == reference)
    end
end

end
