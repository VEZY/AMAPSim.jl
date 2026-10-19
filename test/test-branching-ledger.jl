@testmodule BranchingLedgerFixtures begin
    using AMAPSim

    function ledger(count)
        return Dict(
            UInt64(index) => [AMAPSim.BranchingSiteUndefined, AMAPSim.BranchingSiteUndefined]
            for index in 1:count
        )
    end

    function preparation_allocations(base)
        return @allocated AMAPSim._BranchingSiteLedgerPatch(base)
    end

    function one_site_allocations(base)
        return @allocated begin
            patch = AMAPSim._BranchingSiteLedgerPatch(base)
            states = get!(() -> error("existing site unexpectedly absent"), patch, UInt64(1))
            states[1] = AMAPSim.BranchingSiteImmediate
        end
    end
end

@testitem "Branching ledger stages production updates and isolates abandoned events" setup=[BranchingLedgerFixtures] begin
    S = AMAPSim
    base = BranchingLedgerFixtures.ledger(3)
    snapshot = deepcopy(base)
    original = base[UInt64(1)]
    untouched = base[UInt64(3)]

    failed = S._BranchingSiteLedgerPatch(base)
    @test_throws ErrorException begin
        states = get!(() -> error("existing site unexpectedly absent"), failed, UInt64(1))
        states[1] = S.BranchingSiteTraumatic
        delete!(failed, UInt64(2))
        get!(failed, UInt64(4)) do
            [S.BranchingSiteDelayedType2, S.BranchingSiteUndefined]
        end
        error("event rejected after staging branching choices")
    end
    @test base == snapshot
    @test base[UInt64(1)] === original
    @test !haskey(base, UInt64(4))

    patch = S._BranchingSiteLedgerPatch(base)
    @test patch.base === base
    @test isempty(patch.updates) && isempty(patch.deleted)
    first_production = get!(() -> error("existing site unexpectedly absent"), patch, UInt64(1))
    @test first_production !== original
    first_production[1] = S.BranchingSiteImmediate
    second_production = get!(() -> error("site must already be staged"), patch, UInt64(1))
    @test second_production === first_production
    second_production[2] = S.BranchingSiteCycleDelayed
    new_site = get!(patch, UInt64(4)) do
        fill(S.BranchingSiteUndefined, 2)
    end
    new_site[1] = S.BranchingSiteDelayedType1
    @test length(patch.updates) == 2
    @test base == snapshot

    committed = S._commit_branching_site_states!(patch)
    @test committed === base
    @test base[UInt64(1)] == [S.BranchingSiteImmediate, S.BranchingSiteCycleDelayed]
    @test base[UInt64(4)] == [S.BranchingSiteDelayedType1, S.BranchingSiteUndefined]
    @test base[UInt64(1)] === first_production
    @test base[UInt64(3)] === untouched
    @test original == snapshot[UInt64(1)]
    @test base[UInt64(2)] == snapshot[UInt64(2)]
end

@testitem "Branching ledger tombstones prevent removed sites from returning" setup=[BranchingLedgerFixtures] begin
    S = AMAPSim
    base = BranchingLedgerFixtures.ledger(5)
    base[UInt64(4)][1] = S.BranchingSiteTraumatic
    untouched = base[UInt64(5)]
    patch = S._BranchingSiteLedgerPatch(base)

    # A staged value must be discarded when graph cleanup removes its site.
    get!(() -> error("missing existing site"), patch, UInt64(1))[1] = S.BranchingSiteImmediate
    delete!(patch, UInt64(1))
    delete!(patch, UInt64(2))
    delete!(patch, UInt64(2))
    get!(() -> error("missing existing site"), patch, UInt64(3))[1] = S.BranchingSiteDelayedType2
    delete!(base, UInt64(3)) # Existing floating cleanup also deletes the live entry.
    delete!(patch, UInt64(3))
    get!(patch, UInt64(6)) do
        [S.BranchingSiteImmediate, S.BranchingSiteUndefined]
    end
    delete!(patch, UInt64(6))

    # A later creation of the same key starts fresh, rather than copying the
    # removed site's previous traumatic state from the source dictionary.
    delete!(patch, UInt64(4))
    recreated = get!(patch, UInt64(4)) do
        fill(S.BranchingSiteUndefined, 2)
    end
    @test recreated == fill(S.BranchingSiteUndefined, 2)
    @test recreated !== base[UInt64(4)]
    recreated[2] = S.BranchingSiteCycleDelayed
    @test all(haskey(base, UInt64(key)) for key in (1, 2, 4, 5))
    @test base[UInt64(1)] == fill(S.BranchingSiteUndefined, 2)
    @test base[UInt64(4)][1] == S.BranchingSiteTraumatic

    S._commit_branching_site_states!(patch)
    @test Set(keys(base)) == Set(UInt64.((4, 5)))
    @test base[UInt64(4)] == [S.BranchingSiteUndefined, S.BranchingSiteCycleDelayed]
    @test base[UInt64(5)] === untouched
    @test !any(haskey(base, UInt64(key)) for key in (1, 2, 3, 6))
end

@testitem "Branching ledger patch matches deep-copy staging across shared mechanism states" setup=[BranchingLedgerFixtures] begin
    S = AMAPSim
    base = BranchingLedgerFixtures.ledger(6)
    base[UInt64(2)][1] = S.BranchingSiteImmediateUnbranched
    old_candidate = deepcopy(base)
    patch = S._BranchingSiteLedgerPatch(base)
    before = deepcopy(base)

    # The same site's state passes between mechanisms and productions during
    # one event; each later access must see the earlier staged modification.
    for candidate in (old_candidate, patch)
        get!(() -> error("missing site"), candidate, UInt64(1))[1] = S.BranchingSiteImmediate
        @test get!(() -> error("missing site"), candidate, UInt64(1))[1] == S.BranchingSiteImmediate
        get!(() -> error("missing site"), candidate, UInt64(1))[2] = S.BranchingSiteDelayedType1
        get!(() -> error("missing site"), candidate, UInt64(2))[1] = S.BranchingSiteCycleDelayed
        get!(() -> error("missing site"), candidate, UInt64(3))[1] = S.BranchingSiteTraumatic
        delete!(candidate, UInt64(4))
        delete!(candidate, UInt64(5))
        get!(candidate, UInt64(5)) do
            [S.BranchingSiteUnbranched, S.BranchingSiteDelayedType2]
        end
    end
    @test base == before
    @test S._commit_branching_site_states!(patch) == old_candidate
end

@testitem "Branching ledger preparation allocation does not grow with plant size" setup=[BranchingLedgerFixtures] begin
    small = BranchingLedgerFixtures.ledger(4)
    large = BranchingLedgerFixtures.ledger(10_000)
    # Warm both call paths before measuring; no timing assertion or fixed Julia
    # object-size assumption. A full-ledger copy exceeds this generous slack.
    for base in (small, large)
        BranchingLedgerFixtures.preparation_allocations(base)
        BranchingLedgerFixtures.one_site_allocations(base)
    end
    small_prepare = minimum(BranchingLedgerFixtures.preparation_allocations(small) for _ in 1:3)
    large_prepare = minimum(BranchingLedgerFixtures.preparation_allocations(large) for _ in 1:3)
    small_touch = minimum(BranchingLedgerFixtures.one_site_allocations(small) for _ in 1:3)
    large_touch = minimum(BranchingLedgerFixtures.one_site_allocations(large) for _ in 1:3)
    @test large_prepare <= small_prepare + 1024
    @test large_touch <= small_touch + 1024
    @test length(large) == 10_000
    @test all(states == fill(AMAPSim.BranchingSiteUndefined, 2) for states in values(large))
end
