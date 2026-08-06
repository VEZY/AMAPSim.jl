function local_reference_path(html_path::AbstractString, reference::AbstractString)
    startswith(reference, "//") && return nothing
    occursin(r"^[A-Za-z][A-Za-z0-9+.-]*:", reference) && return nothing
    startswith(reference, "#") && return nothing

    path = first(split(first(split(reference, '#')), '?'))
    isempty(path) && return nothing
    startswith(path, "/") && error("Root-relative documentation asset is not portable: $reference")
    return normpath(joinpath(dirname(html_path), path))
end

function check_static_export(build_dir=joinpath(@__DIR__, "build"))
    isdir(build_dir) || error("Documentation build directory does not exist: $build_dir")

    html_files = sort!(filter(
        path -> endswith(path, ".html"),
        [joinpath(root, file) for (root, _, files) in walkdir(build_dir) for file in files],
    ))
    isempty(html_files) && error("Static export contains no HTML pages")

    binary_references = String[]
    for html_path in html_files
        html = read(html_path, String)
        occursin(r"Bonito\.init_session\([^;]*,\s*false\);"s, html) || error(
            "Bonito page is not initialized as a static session: $html_path",
        )

        for matched in eachmatch(r"(?:href|src)=[\"']([^\"']+)[\"']", html)
            target = local_reference_path(html_path, matched.captures[1])
            isnothing(target) || ispath(target) || error(
                "Missing local static asset $(matched.captures[1]) referenced by $html_path",
            )
        end

        for matched in eachmatch(r"Bonito\.fetch_binary\([\"']([^\"']+)[\"']\)", html)
            target = local_reference_path(html_path, matched.captures[1])
            isnothing(target) && error("Bonito binary reference must be local in $html_path")
            isfile(target) || error("Missing Bonito binary state $target")
            push!(binary_references, target)
        end
    end

    isempty(binary_references) && error("Static export contains no serialized Bonito state")
    println(
        "Validated $(length(html_files)) static HTML pages and " *
        "$(length(unique(binary_references))) Bonito state files in $build_dir",
    )
    return nothing
end

abspath(PROGRAM_FILE) == abspath(@__FILE__) && check_static_export()
