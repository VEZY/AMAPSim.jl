@testitem "Legacy corpus audit separates parsing, case declarations and resource inventory" begin
    using SHA
    using TOML

    include(joinpath(pkgdir(AMAPSim), "dev", "audit_legacy_fpa.jl"))
    audit = AMAPSimLegacyCorpusAudit
    fixture = read(joinpath(
        pkgdir(AMAPSim), "test", "fixtures", "reference",
        "synthetic_immediate_stage1", "input", "synthetic.fpa",
    ))
    mktempdir() do directory
        corpus = joinpath(directory, "corpus")
        mkpath(joinpath(corpus, "SYN"))
        write(joinpath(corpus, "SYN", "SYN_01.fpa"), fixture)
        write(joinpath(corpus, "SYN", "SYN_02.fpa"), fixture)
        write(joinpath(corpus, "SYN", "SYN_03.fpa"), "not an FPA\n")
        write(joinpath(corpus, "SYN", "SYN_04.fpa"), replace(
            String(copy(fixture)), "file Version 2" => "file Version 1"; count=1,
        ))
        write(joinpath(corpus, "SYN", "SYN_05.fpa"), replace(
            fixture, UInt8('D') => 0xe9; count=1,
        ))
        write(joinpath(corpus, "SYN", "SYN.cfg"), "resource inventory, not a valid CFG\n")
        write(joinpath(corpus, "SYN", "leaf.smb"), UInt8[0x00, 0xff])
        write(joinpath(corpus, "SYN", ".dta"), "legacy resource dotfile\n")
        # SVN administrative copies are not independent corpus members.
        mkpath(joinpath(corpus, ".svn"))
        write(joinpath(corpus, ".svn", "ignored.fpa"), "invalid administrative copy")
        write(joinpath(corpus, "ParamFilesList"), """
            # Same parameter file, distinct historical simulation declarations.
            SYN 01 3 0
            SYN 01 4 0
            SYN 01 3 0
            SYN 03 1 0
            SYN 04 1 0
            SYN 05 1 0
            SYN missing 1 0
            SYN malformed nope 0
            ../escape 01 1 0
            SYN 01 -1 0
            """)
        before = Dict(
            relpath(joinpath(path, name), corpus) => bytes2hex(sha256(read(joinpath(path, name))))
            for (path, _, files) in walkdir(corpus) for name in files
        )
        report = audit.audit_corpus(corpus)
        summary = report["summary"]
        @test summary["parameter_file_count"] == 5
        @test summary["parsed_file_count"] == 3
        @test summary["parse_error_file_count"] == 2
        @test summary["fallback_decoding_file_count"] == 1
        @test summary["case_count"] == 7
        @test summary["unique_case_count"] == 6
        @test summary["repeated_file_reference_count"] == 2
        @test summary["duplicate_case_count"] == 1
        @test summary["invalid_case_list_line_count"] == 3
        @test summary["resource_file_count"] == 3
        @test report["case_list"]["missing_parameter_files"] == ["SYN/SYN_missing.fpa"]
        @test report["case_list"]["unlisted_parameter_files"] == ["SYN/SYN_02.fpa"]
        @test report["case_list"]["repeated_parameter_files"] == ["SYN/SYN_01.fpa"]
        @test all(row -> row["simulation_status"] == "not_run", report["parameter_files"])
        @test all(row -> row["read_status"] == "read", report["resources"])
        @test any(row -> row["path"] == "SYN/.dta" && row["extension"] == ".dta", report["resources"])
        rows = Dict(row["path"] => row for row in report["parameter_files"])
        parsed = rows["SYN/SYN_01.fpa"]
        @test parsed["sha256"] == parsed["source_sha256"] == bytes2hex(sha256(fixture))
        @test parsed["provenance"]["source_identity_consistent"]
        @test parsed["provenance"]["record_count"] > 0
        @test rows["SYN/SYN_03.fpa"]["error_field"] == "version"
        @test rows["SYN/SYN_04.fpa"]["declared_version"] == "1"
        @test rows["SYN/SYN_04.fpa"]["error_line"] == 1
        @test startswith(rows["SYN/SYN_05.fpa"]["plant_name"], "éeterministic")
        @test report["case_list"]["cases"][end]["parse_status"] == "missing_file"
        after = Dict(
            relpath(joinpath(path, name), corpus) => bytes2hex(sha256(read(joinpath(path, name))))
            for (path, _, files) in walkdir(corpus) for name in files
        )
        @test before == after

        # Moving an identical external corpus changes neither evidence nor paths.
        relocated = joinpath(directory, "relocated")
        cp(corpus, relocated)
        @test audit.audit_corpus(relocated) == report
        first_report = joinpath(directory, "report.toml")
        second_report = joinpath(directory, "relocated-report.toml")
        audit.write_report(first_report, report)
        audit.write_report(second_report, audit.audit_corpus(relocated))
        @test read(first_report) == read(second_report)
        @test !occursin(directory, read(first_report, String))
        @test TOML.parsefile(first_report)["summary"] == summary
        @test_throws ArgumentError audit.write_report(first_report, report)
        @test read(first_report) == read(second_report)
        @test audit.write_report(first_report, report; force=true) == first_report
        @test_throws ArgumentError audit.audit_corpus(corpus; list_path="../outside")
        @test_throws ArgumentError audit.main([corpus])
        @test_throws ArgumentError audit.main([corpus, "--output", first_report])
        @test_throws ArgumentError audit.main([corpus, "--output", "--force"])
        @test_throws ArgumentError audit.main([
            corpus, "--output", joinpath(corpus, "ParamFilesList"), "--force",
        ])
        @test_throws ArgumentError audit.main([corpus, "--unknown"])
        cli_report = joinpath(directory, "cli-report.toml")
        @test audit.main([corpus, "--output", cli_report])["summary"] == summary
        # Missing destination directories remain supported outside the corpus.
        nested_report = joinpath(directory, "new", "nested", "report.toml")
        @test audit.main([corpus, "--output", nested_report])["summary"] == summary
        if !Sys.iswindows()
            source_file = joinpath(corpus, "SYN", "SYN_01.fpa")
            output_alias = joinpath(directory, "output-alias")
            symlink(joinpath(corpus, "SYN"), output_alias)
            @test_throws ArgumentError audit.main([
                corpus, "--output", joinpath(output_alias, "SYN_01.fpa"), "--force",
            ])
            @test_throws ArgumentError audit.main([
                corpus, "--output", joinpath(output_alias, "new", "report.toml"), "--force",
            ])
            @test !ispath(joinpath(corpus, "SYN", "new"))
            corpus_alias = joinpath(directory, "corpus-alias")
            symlink(corpus, corpus_alias)
            @test_throws ArgumentError audit.main([
                corpus_alias, "--output", source_file, "--force",
            ])
            @test read(source_file) == fixture

            list_alias = joinpath(corpus, "list-alias")
            symlink(corpus, list_alias)
            @test_throws ArgumentError audit.audit_corpus(
                corpus; list_path="list-alias/ParamFilesList",
            )
            file_alias = joinpath(corpus, "list-file-alias")
            symlink(joinpath(corpus, "ParamFilesList"), file_alias)
            @test_throws ArgumentError audit.audit_corpus(corpus; list_path="list-file-alias")
        end
    end
end

@testitem "Legacy corpus audit reports absent case lists and does not follow symbolic files" begin
    include(joinpath(pkgdir(AMAPSim), "dev", "audit_legacy_fpa.jl"))
    audit = AMAPSimLegacyCorpusAudit
    mktempdir() do directory
        corpus = joinpath(directory, "corpus")
        mkpath(corpus)
        report = audit.audit_corpus(corpus)
        @test !report["case_list"]["present"]
        @test isempty(report["parameter_files"])
        @test report["summary"]["case_count"] == 0
        @test_throws ArgumentError audit.audit_corpus(joinpath(directory, "missing"))
        if !Sys.iswindows()
            outside = joinpath(directory, "outside.fpa")
            write(outside, "not part of the external corpus")
            symlink(outside, joinpath(corpus, "linked.fpa"))
            report = audit.audit_corpus(corpus)
            @test report["summary"]["parameter_file_count"] == 1
            @test report["summary"]["unread_file_count"] == 1
            @test only(report["parameter_files"])["read_status"] == "symbolic_link_not_followed"
            @test !haskey(only(report["parameter_files"]), "sha256")
        end
    end
end
