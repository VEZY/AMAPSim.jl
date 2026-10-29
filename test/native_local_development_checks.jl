module NativeLocalDevelopmentChecks

using Test
using AMAPSim
include(joinpath(@__DIR__,"native_growth_allocation_checks.jl"))
const Fixtures=NativeGrowthAllocationChecks
const Native=Fixtures.Native
const Engine=Fixtures.Engine

function check_reference_clock()
    @testset "Unmodified developmental clock retains exact native states" begin
        for (input,increments) in (
            (Fixtures.BRANCH46,(0.25,0.25,0.5)),
            (Fixtures.MERISIER,(0.5,0.5,1.0)),
            (Fixtures.RAUH,(0.5,0.5,1.0)),
        )
            direct=Native.NativeModel(input;seed=1)
            controlled=Native.NativeModel(input;seed=1)
            clocks=Native.LocalDevelopment(controlled)
            horizon=0.
            for increment in increments
                horizon+=increment
                Native.advance_to!(direct,horizon)
                Native.advance_development!(controlled,clocks,increment)
                @test isequal(Fixtures.native_snapshot(controlled),Fixtures.native_snapshot(direct))
                @test clocks.physical_time==horizon
                @test clocks.default_development==horizon
                @test Native.development_observation_times(clocks,controlled)===nothing
                @test all(Native.axis_development(clocks,id)==horizon
                    for id in eachindex(controlled.plant.axes))
            end
            @test !clocks.failed && !clocks.running
        end
        # A default rate need not equal one; it is an explicit conversion.
        direct=Native.NativeModel(Fixtures.BRANCH46;seed=1)
        controlled=Native.NativeModel(Fixtures.BRANCH46;seed=1)
        clocks=Native.LocalDevelopment(controlled)
        Native.advance_to!(direct,1.0)
        Native.advance_development!(controlled,clocks,2.0;default_rate=0.5)
        @test isequal(Fixtures.native_snapshot(controlled),Fixtures.native_snapshot(direct))
        @test clocks.physical_time==2.0
        @test Native.axis_development(clocks,1)==1.0
    end
end

function check_local_arrest_and_resume()
    @testset "Axis replacement rates preserve accumulated local progress" begin
        model=Native.NativeModel(Fixtures.BRANCH46;seed=1)
        clocks=Native.LocalDevelopment(model)
        Native.advance_development!(model,clocks,0.5)
        @test length(model.plant.axes)>=2
        selected=2
        axis=model.plant.axes[selected]
        before_tests=axis.state.test_count_on_axis
        before_root_tests=model.plant.axes[1].state.test_count_on_axis
        attained=Native.axis_development(clocks,selected)
        Native.advance_development!(model,clocks,0.25;
            axis_rates=Dict(selected=>0.0),geometry=false)
        @test Native.axis_development(clocks,selected)==attained
        @test axis.state.test_count_on_axis==before_tests
        @test Native.axis_development(clocks,1)==0.75
        @test model.plant.axes[1].state.test_count_on_axis>before_root_tests
        @test clocks.physical_time==0.75
        Native.advance_development!(model,clocks,0.125;geometry=false)
        @test Native.axis_development(clocks,selected)==attained+0.125
        @test Native.axis_development(clocks,1)==0.875
        @test Native.axis_development(clocks,selected)<Native.axis_development(clocks,1)
        @test isempty(clocks.overrides)
        @test !clocks.failed
        times=Native.development_observation_times(clocks,model)
        @test length(times)==length(model.plant.axes)
        @test all(isfinite,times)
        # Advancing physical time with a default zero does not synchronize a
        # locally resumed axis back to its plant's developmental coordinate.
        before=Native.axis_development(clocks,selected)
        Native.advance_development!(model,clocks,0.125;default_rate=0.0,
            axis_rates=Dict(selected=>1.0),geometry=false)
        @test Native.axis_development(clocks,selected)==before+0.125
        @test Native.axis_development(clocks,1)==0.875
        @test clocks.physical_time==1.0
    end
end

function check_birth_and_bearer_mapping()
    @testset "New axes retain their native birth phase and inherit the default rate" begin
        model=Native.NativeModel(Fixtures.BRANCH46;seed=1)
        clocks=Native.LocalDevelopment(model)
        Native.advance_development!(model,clocks,0.25;
            axis_rates=Dict(1=>0.5),geometry=false)
        Native.advance_development!(model,clocks,1.75;
            axis_rates=Dict(1=>0.5),geometry=false)
        @test length(model.plant.axes)>=2
        @test Native.axis_development(clocks,1)==1.0
        for id in 2:length(model.plant.axes)
            @test last(clocks.clocks[id].segments).rate==1.0
            @test isfinite(Native.axis_development(clocks,id))
            axis=model.plant.axes[id]
            if axis.state.growth_unit_index>0
                @test axis.state.first_dispatch_time>=axis.birth
            else
                @test axis.state.next_time>=axis.birth
            end
        end
        @test all(isfinite(event.time) for event in model.plant.events)
        @test length(unique(event.sequence for event in model.plant.events))==length(model.plant.events)
        @test !clocks.failed
    end
end

function check_natural_pruning_clock()
    @testset "Physical natural pruning requires and retains an explicit conversion" begin
        model=Native.NativeModel(Fixtures.UNBRANCHED;seed=61)
        @test_throws ArgumentError Native.LocalDevelopment(model;pruning_clock=:physical)
        @test_throws ArgumentError Native.LocalDevelopment(model;
            pruning_clock=:physical,pruning_seconds_per_stage=0.0)
        clocks=Native.LocalDevelopment(model;pruning_clock=:physical,
            pruning_seconds_per_stage=2.0)
        # Dispatch a completed axis so the original natural-pruning scheduler
        # supplies its own delay. No scientific law is replaced by a test gate.
        model.plant.axes[1].state.maximum_growth_unit_count=1
        Native.advance_development!(model,clocks,1.0;geometry=false)
        @test !isempty(clocks.pruning_deadlines)
        deadline=minimum(values(clocks.pruning_deadlines))
        @test deadline>=clocks.physical_time
        before=Fixtures.snapshot(model.plant.rng)
        Native.advance_development!(model,clocks,deadline-clocks.physical_time;
            default_rate=0.0,geometry=false)
        @test !model.plant.axes[1].active
        @test isempty(clocks.pruning_deadlines)
        @test Fixtures.snapshot(model.plant.rng)==before # total pruning has no draw
        @test !clocks.failed
    end
end

function check_preflight_and_ownership()
    @testset "Invalid local clocks fail before mutating arenas or clock state" begin
        for (duration,rate,overrides) in (
            (-1.,1.,Dict{Int,Float64}()),
            (NaN,1.,Dict{Int,Float64}()),
            (1.,-1.,Dict{Int,Float64}()),
            (1.,Inf,Dict{Int,Float64}()),
            (1.,1.,Dict(2=>0.)),
            (1.,1.,Dict(1=>NaN)),
            (2.,1.,Dict(1=>floatmax(Float64))),
        )
            model=Native.NativeModel(Fixtures.BRANCH46;seed=1)
            clocks=Native.LocalDevelopment(model)
            before=Fixtures.native_snapshot(model)
            @test_throws ArgumentError Native.advance_development!(model,clocks,duration;
                default_rate=rate,axis_rates=overrides,geometry=false)
            @test isequal(Fixtures.native_snapshot(model),before)
            @test clocks.physical_time==clocks.default_development==0.0
            @test !clocks.failed && !clocks.running
        end
        first=Native.NativeModel(Fixtures.BRANCH46;seed=1)
        second=Native.NativeModel(Fixtures.BRANCH46;seed=1)
        clocks=Native.LocalDevelopment(first)
        @test_throws ArgumentError Native.advance_development!(second,clocks,0.25)
        @test_throws ArgumentError Native.axis_development(clocks,0)
        @test_throws ArgumentError Native.axis_development(clocks,true)
    end
end

function check_physical_deadline_units()
    @testset "A developmental tolerance cannot execute future physical events" begin
        model=Native.NativeModel(Fixtures.UNBRANCHED;seed=61)
        clocks=Native.LocalDevelopment(model)
        event=only(model.plant.events)
        initial=Fixtures.native_snapshot(model;
            except=(:time,:geometry_complete))
        rate=1.0e12
        for duration in (0.0,1.0e-15)
            Native.advance_development!(model,clocks,duration;
                axis_rates=Dict(1=>rate),geometry=false)
            @test isequal(Fixtures.native_snapshot(model;
                except=(:time,:geometry_complete)),initial)
            @test isempty(model.plant.organs)
            @test clocks.last_dispatch_physical<=clocks.physical_time
            @test !clocks.failed
        end
        deadline=event.time/rate
        @test clocks.physical_time<deadline
        Native.advance_development!(model,clocks,deadline-clocks.physical_time;
            axis_rates=Dict(1=>rate),geometry=false)
        @test model.plant.processed==1
        @test length(model.plant.trace)==1
        @test only(model.plant.trace).time==event.time
        @test clocks.last_dispatch_physical<=clocks.physical_time
        @test clocks.physical_time≈deadline
        @test !clocks.failed
        # An infinite deadline denotes suspended progress, even at the largest
        # representable finite physical horizon.
        @test !Native._physical_due(Inf,floatmax(Float64))
        @test Native._physical_due(nextfloat(1.0),1.0)
        @test !Native._physical_due(nextfloat(nextfloat(1.0)),1.0)
        rounded=Native.NativeModel(Fixtures.UNBRANCHED;seed=61)
        rounded_clock=Native.LocalDevelopment(rounded)
        boundary=prevfloat(only(rounded.plant.events).time/rate)
        Native.advance_development!(rounded,rounded_clock,boundary;
            axis_rates=Dict(1=>rate),geometry=false)
        @test rounded.plant.processed==1
        @test rounded_clock.last_dispatch_physical==boundary
        @test rounded_clock.physical_time==boundary
    end
end

function run_checks()
    @testset "Native local development" begin
        check_reference_clock()
        check_local_arrest_and_resume()
        check_birth_and_bearer_mapping()
        check_natural_pruning_clock()
        check_preflight_and_ownership()
        check_physical_deadline_units()
    end
end
end
