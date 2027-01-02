using Test
include(joinpath(@__DIR__, "../scripts/area_attribution.jl"))
using .CalibrationArea: area_attribution

@testset "One-sided area contributions" begin
    o = (L=4, W=2, A=6)
    @test area_attribution(o, o) == (L=0, W=0, K=0)
    @test area_attribution(o, (L=8, W=2, A=12)) == (L=6, W=0, K=0)
    @test area_attribution(o, (L=4, W=1, A=3)) == (L=0, W=-3, K=0)
    @test area_attribution(o, (L=4, W=2, A=0)) == (L=0, W=0, K=-6)
    # Independent reference, replacing each factor in each order.
    s = (L=7., W=1.5, A=7.)
    expected = zeros(3)
    for order in ((1,2,3),(1,3,2),(2,1,3),(2,3,1),(3,1,2),(3,2,1))
        x = [o.L, o.W, o.A / (o.L * o.W)]
        y = [s.L, s.W, s.A / (s.L * s.W)]
        for i in order
            before = prod(x)
            x[i] = y[i]
            expected[i] += (prod(x) - before) / 6
        end
    end
    diff = collect(values(area_attribution(o, s)))
    @test diff ≈ expected
    @test sum(diff) ≈ s.A - o.A
    @test diff ≈ -collect(values(area_attribution(s, o)))
    mm(r) = (L=10r.L, W=10r.W, A=100r.A)
    @test 100diff ≈ collect(values(area_attribution(mm(o), mm(s))))
    for bad in ((L=0, W=1, A=0), (L=2, W=0, A=0), (L=1, W=1, A=-1),
                (L=Inf, W=2, A=1), (L=4, W=NaN, A=1), (W=1, A=1),
                (L=2, W=missing, A=1), (L=true, W=1, A=1))
        @test_throws ArgumentError area_attribution(bad, o)
        @test_throws ArgumentError area_attribution(o, bad)
    end
end
