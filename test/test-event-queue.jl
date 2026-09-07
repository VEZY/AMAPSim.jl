@testitem "Bud events use deterministic time, priority, and insertion ordering" begin
    using AMAPSim.Modeling
    queue = BudEventQueue{Float64}()

    later = schedule_event!(queue, 1, 2.0, :growth; legacy_priority=0)
    second_tie = schedule_event!(queue, 2, 1.0, :branching; legacy_priority=2)
    first_tie = schedule_event!(queue, 3, 1.0, :growth; legacy_priority=1)
    same_tie = schedule_event!(queue, 4, 1.0, :differentiation; legacy_priority=1)

    @test length(queue) == 4
    @test haskey(queue, later)
    @test queue[later].id == later
    @test first_tie.value == UInt64(3)
    @test event_priority(peek_event(queue)) == (1.0, 1, UInt64(3))

    events = BudEvent[]
    while !isempty(queue)
        push!(events, pop_event!(queue))
    end
    @test getfield.(events, :id) == [first_tie, same_tie, second_tie, later]
    @test pop_event!(queue) === nothing
    @test peek_event(queue) === nothing
end

@testitem "Bud event cancellation and rescheduling are explicit" begin
    using AMAPSim.Modeling
    queue = BudEventQueue{Float32}()
    first_id = schedule_event!(queue, 10, 1.0f0, :growth; legacy_priority=2)
    cancelled_id = schedule_event!(queue, 11, 2.0f0, :branching; legacy_priority=1)
    tie_id = schedule_event!(queue, 12, 3.0f0, :growth; legacy_priority=0)

    cancelled = cancel_event!(queue, cancelled_id)
    @test cancelled.id == cancelled_id
    @test cancel_event!(queue, cancelled_id) === nothing
    @test !haskey(queue, cancelled_id)

    previous_sequence = queue[first_id].sequence
    moved = reschedule_event!(queue, first_id, 3.0f0; legacy_priority=0)
    @test moved.id == first_id
    @test moved.sequence > previous_sequence
    @test moved.time === 3.0f0
    @test moved.legacy_priority == 0
    @test pop_event!(queue).id == tie_id
    @test pop_event!(queue).id == first_id
    @test_throws KeyError reschedule_event!(queue, cancelled_id, 1.0f0)
end

@testitem "Bud event queues validate inputs and keep independent counters" begin
    using AMAPSim.Modeling
    first_queue = BudEventQueue{Rational{Int}}()
    second_queue = BudEventQueue{Rational{Int}}()

    first = schedule_event!(first_queue, 0, 1 // 3, :growth)
    second = schedule_event!(second_queue, 0, 1 // 3, :growth)
    @test first == second == EventID(UInt64(1))
    @test first_queue[first].time == 1 // 3

    float_queue = BudEventQueue{Float64}()
    @test_throws DomainError schedule_event!(float_queue, -1, 1.0, :growth)
    @test_throws DomainError schedule_event!(float_queue, 1, -1.0, :growth)
    @test_throws ArgumentError schedule_event!(float_queue, 1, Inf, :growth)
    @test_throws ArgumentError schedule_event!(float_queue, 1, 1.0, Symbol(""))

    float_queue.next_event_id = typemax(UInt64)
    @test_throws OverflowError schedule_event!(float_queue, 1, 1.0, :growth)
end
