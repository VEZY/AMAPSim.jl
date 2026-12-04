@testset "FPA drawing symbols survive edits, templates, and project reload" begin
    ext = Base.get_extension(AMAPSim, :AMAPSimReferenceAxisExt)
    path = joinpath(pkgdir(AMAPSim), "test", "fixtures", "native_originals", "merisier.fpa")
    d = ext.AxisDraft(read(path), "example.fpa")
    @test ext._workshop_shape_library(d).leaf_ids == Set(2:4)
    edited = ext._axis_set_point(d, 115, 1, 0.75)
    new = ext._axis_from_template(edited, "Cherry trial")
    @test new.drawing === d.drawing
    reopened = ext._axis_read_project(ext._axis_project(new))
    @test ext._workshop_shape_library(reopened).leaf_ids == Set(2:4)
    @test !ext._workshop_shape_library(reopened).complete
    mktempdir() do directory
        file = joinpath(directory, "custom.fpa")
        write(file, edited.bytes)
        header = """<meshBDD><mesh Id="1" name="test"><points>0 0 0  1 0 0  0.5 0.25 0.125</points>
            <normals>0 0 1  0 0 1  0 0 1</normals><faces><face Id="0">0 1 2</face></faces></mesh></meshBDD>
            <materialBDD/><shapeBDD><shape Id="6"><name>Blade</name><meshIndex>1</meshIndex>
            <materialIndex>0</materialIndex></shape></shapeBDD>"""
        write(joinpath(directory, "custom.headeropf"), header)
        # Web uploads only carry the FPA. Sidecars are resolved for explicitly opened local files.
        @test isempty(ext._axis_open(read(file), file).drawing.meshes)
        localdraft = ext._axis_open_local(file)
        text = ext._axis_project(localdraft)
        for draft in (localdraft, ext._axis_read_project(text))
            lib = ext._workshop_shape_library(draft)
            @test lib.complete && lib.label == "custom.headeropf" && lib.leaf_ids == Set([6])
            vertices = ext.PlantGeom.GeometryBasics.coordinates(lib.meshes[6])
            @test Tuple(vertices[3]) == (0.5, 0.25, 0.125)
        end
    end
end
