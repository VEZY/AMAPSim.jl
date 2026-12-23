@testitem "Inspect historical AMAPsim architecture files" begin
    import MultiScaleTreeGraph as MTG
    using SHA

    # Optional U/C/Z rows are absent from this compact C++ export.
    mtg = """
    #file /legacy/test.fpa
    #age 3
    #seed 41
    CODE:\tFORM-A
    CLASSES:
    SYMBOL\tSCALE\tDECOMPOSITION\tINDEXATION\tDEFINITION
    \$\t0\tFREE\tFREE\tIMPLICIT
    P \t1 \tCONNECTED\tFREE\tEXPLICIT
    B \t2 \tLINEAR\tFREE\tEXPLICIT
    E \t3 \tLINEAR\tFREE\tEXPLICIT
    DESCRIPTION :
    LEFT\tRIGHT\tRELTYPE\tMAX
    B\tB\t+\t?
    E\tE\t+\t?
    E\tE\t<\t1
    FEATURES:
    NAME\tTYPE\t\t

    XX\tREAL
    YY\tREAL
    ZZ\tREAL
    Dia\tREAL
    STEP\tINT
    DEATH\tINT
    MTG:
    ENTITY-CODE\t\tXX\tYY\tZZ\tDia\tSTEP\tDEATH
    /P1
    ^/B1\t\t0\t0\t0\t0.4\t\t0\t#branch
    ^/E1\t\t0\t0\t4.5\t0.3
    \t+B2\t0\t0\t4.5\t0.1\t\t1\t#branch
    \t^/E1\t0\t1.5\t4.5\t0.1
    ^<E2\t\t0\t0\t7.5\t0.2
    """

    function opf(topology)
        return """
        <opf version="2.0" src="AmapSim">
          <meshBDD>
            <mesh Id="2" name="leaf">
              <points>0 0 0  1 0 0  0 1 0</points>
              <normals>0 0 1  0 0 1  0 0 1</normals>
              <faces><face Id="0">0 1 2</face></faces>
            </mesh>
          </meshBDD>
          <shapeBDD>
            <shape Id="11"><name>leaf</name><meshIndex>2</meshIndex></shape>
          </shapeBDD>
          $topology
        </opf>
        """
    end

    shape = """
    <geometry class="Mesh" index="0">
      <shapeIndex>11</shapeIndex>
      <mat>1 0 0 1.5  0 1 0 2.5  0 0 1 12</mat>
      <dUp>0.3</dUp><dDwn>0.4</dDwn>
    </geometry>
    """
    full = opf("""
    <topology class="plant" id="1" scale="1" nb_axes="1" parameter_file="test.fpa ">
      <branch class="branches " id="2" scale="2"><birthTime>0</birthTime>
        <decomp class="GU " id="3" scale="3">
          <phyAge>2</phyAge><index>0</index>
          <decomp class="leaf_11 " id="17" scale="7">
            <topoId>24</topoId><index>0</index>
            $shape
          </decomp>
        </decomp>
      </branch>
    </topology>
    """)
    old_shape = replace(shape, "index=" => "id=")
    early = opf("""
    <topology class="plant" nb_axes="1">
      <branch class="Immediats">
        <decomp index="0" class="GU">
          <decomp index="0" class="Cycle">
            <decomp index="0" class="symbol_11">$old_shape</decomp>
            <follow index="1" class="symbol_11">$(replace(old_shape, "id=\"0\"" => "id=\"1\""))</follow>
          </decomp>
        </decomp>
      </branch>
    </topology>
    """)

    mktempdir() do dir
        path = joinpath(dir, "plant.MTG")
        write(path, mtg)
        tree = read_legacy_plant(path)
        @test MTG.symbol(tree) === :P
        @test tree[:LegacyFormat] === :mtg
        @test tree[:LegacyLengthUnit] === :cm
        @test tree[:LegacySource] == "plant.MTG"
        @test tree[:LegacySHA256] == bytes2hex(sha256(mtg))
        @test tree[:LegacyParameterFile] == "/legacy/test.fpa"
        @test tree[:LegacyAge] == 3 && tree[:LegacySeed] == 41
        @test isnothing(tree[:Schema])
        nodes = MTG.traverse(tree, identity)
        @test MTG.symbol.(nodes) == [:P, :B, :E, :B, :E, :E]
        @test parent(nodes[4]) === nodes[3]
        @test parent(nodes[6]) === nodes[3]
        @test nodes[4][:DEATH] == 1
        @test nodes[6][:Dia] == 0.2 && nodes[6][:ZZ] == 7.5
        @test isnothing(nodes[6][:geometry])
        @test_throws ArgumentError read_plant(path)
        write(path, "#incomplete capture\n")
        @test_throws ArgumentError read_legacy_plant(path)

        path = joinpath(dir, "legacy.opf")
        write(path, full)
        tree = read_legacy_plant(path)
        @test read(path, String) == full
        @test MTG.symbol(tree) === :plant
        @test tree[:LegacyFormat] === :opf
        @test tree[:LegacyLengthUnit] === :cm
        @test tree[:LegacyParameterFile] == "test.fpa"
        @test tree[:LegacyAxisCount] == 1
        @test !tree[:LegacySyntheticTopology]
        nodes = MTG.traverse(tree, identity)
        @test MTG.symbol.(nodes) == [:plant, :branches, :GU, :leaf_11]
        @test nodes[3][:phyAge] == 2.0
        leaf = last(nodes)
        @test leaf[:source_topology_id] == 17 && leaf[:topoId] == 24
        @test MTG.index(leaf) == 0
        @test leaf[:LegacyShapeIndex] == 11
        @test leaf[:LegacyGeometryIndex] == 0
        @test leaf[:geometry].ref_mesh === tree[:ref_meshes][11]
        @test leaf[:geometry].dUp == 0.3 && leaf[:geometry].dDwn == 0.4
        @test collect(leaf[:geometry].transformation.translation) == [1.5, 2.5, 12.0]
        @test_throws ArgumentError read_plant(path)

        write(path, early)
        tree = read_legacy_plant(path)
        @test read(path, String) == early
        @test tree[:LegacySyntheticTopology]
        nodes = MTG.traverse(tree, identity)
        @test MTG.scale.(nodes) == [1, 2, 3, 4, 7, 7]
        @test MTG.node_id.(nodes) == collect(1:6)
        @test MTG.link(last(nodes)) === :<
        @test MTG.index(last(nodes)) == 1
        @test last(nodes)[:LegacyGeometryIndex] == 1
        @test !isnothing(last(nodes)[:geometry])

        for invalid in (
            replace(full, "class=\"GU \"" => ""),
            replace(full, shape => shape * shape),
            replace(full, "id=\"17\"" => "id=\"3\""),
            replace(full, "class=\"plant\"" => "class=\"Scene\""),
            replace(full, "version=\"2.0\"" => "version=\"1.0\""),
            replace(early, "symbol_11" => "unknown"),
            replace(early, "class=\"Immediats\"" => "class=\"Immediats\" id=\"2\""),
            replace(early, r"(?s)<meshBDD>.*?</meshBDD>" => ""),
        )
            write(path, invalid)
            @test_throws ArgumentError read_legacy_plant(path)
        end
        write(path, mtg)
        @test MTG.symbol(read_legacy_plant(path; format=:mtg)) === :P
        @test_throws ArgumentError read_legacy_plant(path; format=:ops)
    end
end
