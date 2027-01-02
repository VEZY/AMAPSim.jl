using AMAPSim, Bonito, Test

@testset "Bonito plant profile transactions" begin
    file = joinpath(pkgdir(AMAPSim), "examples", "profiles", "maize.toml")
    original = read(file, String)
    editor = profile_editor(file)
    controls = editor.controls
    initial = editor_profile(editor)
    source = editor_toml(editor)
    @test editor_toml(editor; draft=true) == source
    @test occursin(initial.source_hash, source)

    # Each rank can be edited without replacing the other dimensions.
    path = "organs.Leaf.shape.lengths_m"
    row(p) = only(r for r in inspect_profile(p).parameters if r.path == path)
    lengths = copy(row(initial).value)
    controls.parameter.option_index[] = findfirst(==(path), controls.parameter.options[])
    controls.position.option_index[] = 3
    @test parse(Float64, controls.value.value[]) == lengths[3]
    controls.value.value[] = "0.124"
    controls.update.value[] = true
    changed = editor_profile(editor)
    @test isempty(editor.error[])
    @test row(changed).value == [i == 3 ? 0.124 : x for (i, x) in pairs(lengths)]
    @test row(initial).value == lengths
    @test row(changed).origin == "user"
    @test row(changed).source == "Bonito"
    @test row(changed).unit == "m"
    validated = editor_toml(editor)
    @test validated != source
    @test row(read_profile(IOBuffer(validated); source=file)).value == row(changed).value

    controls.value.value[] = "-1"
    controls.update.value[] = false
    @test !isempty(editor.error[])
    @test editor_profile(editor) === changed
    @test editor_toml(editor) == validated

    # An unvalidated draft cannot be overwritten by a guided change.
    editor.draft[] = "[broken"
    controls.validate.value[] = true
    @test !isempty(editor.error[])
    @test editor_profile(editor) === changed
    controls.value.value[] = "0.2"
    controls.update.value[] = true
    @test editor_toml(editor; draft=true) == "[broken"
    @test editor_toml(editor) == validated
    controls.restore.value[] = true
    @test isempty(editor.error[])
    @test editor_toml(editor; draft=true) == validated

    # Reject a changed source before the profile reader attempts to open it.
    other = replace(validated, "maize.fpa" => "untrusted.fpa")
    @test !load_editor_toml!(editor, other)
    @test occursin("architecture file is fixed", editor.error[])
    @test editor_profile(editor) === changed
    @test editor_toml(editor; draft=true) == other
    @test load_editor_toml!(editor, original)
    @test editor_toml(editor) == source
    @test row(editor_profile(editor)).value == lengths
    @test read(file, String) == original

    html = IOBuffer()
    Bonito.export_static(html, editor.app)
    page = String(take!(html))
    @test occursin("Effective parameters", page)
    @test occursin("Download validated TOML", page)
    @test occursin(path, page)
    @test occursin("maize.fpa", page)
end
