///|
fn quote_example() -> Problem {
  {
    supply: [5L, 0L, -5L],
    arcs: [
      { from: 0, to: 2, lower: 1L, upper: 4L, cost: 5L, },
      { from: 0, to: 1, lower: 0L, upper: 3L, cost: 1L, },
      { from: 1, to: 2, lower: 0L, upper: 3L, cost: 2L, },
      { from: 0, to: 2, lower: 0L, upper: 5L, cost: 8L, },
    ],
  }
}

///|
test "price bounds are inclusive, one-step reroutes respect the signed flow directions" {
  let problem = quote_example()
  guard solve(problem) is Optimal(solution) else { fail("expected optimum") }
  let range = price_range(problem, solution, 0)
  assert_eq(solution.cost, 19L)
  assert_eq(range.minimum, 3L)
  assert_eq(range.maximum, 8L)
  assert_eq(range.below_flow, Some([3L, 2L, 2L, 0L]))
  assert_eq(range.above_flow, Some([1L, 3L, 3L, 1L]))
  assert_true(verify_price_range(problem, solution, range))
  let saved = price_range_from_json(price_range_to_json(range))
  assert_true(verify_price_range(problem, solution, saved))
  assert_eq(problem.arcs[0].cost, 5L)
  assert_eq(solution.flow, [2L, 3L, 3L, 0L])
}

///|
test "an arc cannot provide its own return path when proving price limits" {
  let problem : Problem = {
    supply: [2L, -2L, 0L],
    arcs: [
      { from: 0, to: 1, lower: 0L, upper: 4L, cost: 7L, },
      { from: 2, to: 2, lower: 5L, upper: 5L, cost: 8L, },
    ],
  }
  guard solve(problem) is Optimal(solution) else { fail("expected optimum") }
  for index in 0..<2 {
    let range = price_range(problem, solution, index)
    assert_eq(range.minimum, -1000000L)
    assert_eq(range.maximum, 1000000L)
    assert_true(range.below_flow is None && range.above_flow is None)
    assert_true(verify_price_range(problem, solution, range))
    assert_false(
      verify_price_range(problem, solution, {
        ..range,
        above_flow: Some(solution.flow),
      }),
    )
  }
}

///|
test "negative self loops and tied alternatives preserve the specified optimal plan" {
  let problem : Problem = {
    supply: [2L, -2L],
    arcs: [
      { from: 0, to: 1, lower: 0L, upper: 2L, cost: 4L, },
      { from: 0, to: 1, lower: 0L, upper: 2L, cost: 4L, },
      { from: 1, to: 1, lower: 1L, upper: 3L, cost: -5L, },
    ],
  }
  // Supply an interior optimum to prove both bounds can coincide at a tie.
  let solution : Solution = {
    flow: [1L, 1L, 3L],
    potentials: [-4L, 0L],
    cost: -7L,
    cancelled_cycles: 0,
  }
  let parallel = price_range(problem, solution, 0)
  assert_eq(parallel.minimum, 4L)
  assert_eq(parallel.maximum, 4L)
  assert_true(verify_price_range(problem, solution, parallel))
  let rebate = price_range(problem, solution, 2)
  assert_eq(rebate.minimum, -1000000L)
  assert_eq(rebate.maximum, 0L)
  assert_eq(rebate.above_flow, Some([1L, 1L, 2L]))
  assert_true(verify_price_range(problem, solution, rebate))
}

///|
test "the price domain clips a longer return route and keeps large costs exact" {
  let problem : Problem = {
    supply: [1000000L, 0L, -1000000L],
    arcs: [
      { from: 0, to: 2, lower: 0L, upper: 1000000L, cost: 1000000L, },
      { from: 0, to: 1, lower: 0L, upper: 1000000L, cost: 800000L, },
      { from: 1, to: 2, lower: 0L, upper: 1000000L, cost: 700000L, },
    ],
  }
  guard solve(problem) is Optimal(solution) else { fail("expected optimum") }
  let range = price_range(problem, solution, 0)
  assert_eq(range.maximum, 1000000L)
  assert_true(range.above_flow is None)
  assert_true(verify_price_range(problem, solution, range))
}

///|
test "a detached price proof rejects altered bounds, duals, costs, and reroutes" {
  let problem = quote_example()
  guard solve(problem) is Optimal(solution) else { fail("expected optimum") }
  let range = price_range(problem, solution, 0)
  for
    forged in [
      { ..range, minimum: 4L, },
      { ..range, maximum: 9L, },
      { ..range, maximum: 9223372036854775807L, },
      { ..range, arc_index: -1, },
      { ..range, below_flow: None, },
      { ..range, above_flow: Some([0L, 3L, 3L, 2L]), },
      { ..range, above_flow: Some(solution.flow), },
      { ..range, below_flow: Some([9223372036854775807L]), },
      { ..range, maximum_potentials: [0L, 0L, 0L], },
      { ..range, minimum_potentials: [0L], },
    ] {
    assert_false(verify_price_range(problem, solution, forged))
  }
  assert_false(verify_price_range(problem, { ..solution, cost: 18L, }, range))
}
