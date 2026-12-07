///|
test "lower bounds and a disconnected negative self-loop are optimized exactly" {
  let problem : Problem = {
    supply: [2L, -2L, 0L],
    arcs: [
      { from: 0, to: 1, lower: 1L, upper: 3L, cost: 7L, },
      { from: 2, to: 2, lower: 0L, upper: 4L, cost: -3L, },
    ],
  }
  guard solve(problem) is Optimal(result) else { fail("expected solution") }
  assert_eq(result.flow, [2L, 4L])
  assert_eq(result.cost, 2L)
  assert_true(verify_optimal(problem, result))
  assert_eq(problem.supply, [2L, -2L, 0L])
  assert_eq(problem.arcs[0].lower, 1L)
}

///|
test "an incoming lower bound appears in the infeasibility cut" {
  let problem : Problem = {
    supply: [0L, 0L],
    arcs: [{ from: 1, to: 0, lower: 2L, upper: 4L, cost: 0L, }],
  }
  guard solve(problem) is Infeasible(cut) else { fail("expected cut") }
  assert_eq(cut.nodes, [0])
  assert_eq(cut.required, 0L)
  assert_eq(cut.maximum, -2L)
  assert_true(verify_infeasible(problem, cut))
  assert_false(verify_infeasible(problem, { ..cut, nodes: [0, 0], }))
}

///|
test "parallel arcs retain identity and forged primal-dual proofs fail" {
  let problem : Problem = {
    supply: [1L, -1L],
    arcs: [
      { from: 0, to: 1, lower: 0L, upper: 1L, cost: 9L, },
      { from: 0, to: 1, lower: 0L, upper: 1L, cost: -1L, },
    ],
  }
  guard solve(problem) is Optimal(result) else { fail("expected solution") }
  assert_eq(result.flow, [0L, 1L])
  assert_true(verify_optimal(problem, result))
  assert_false(verify_optimal(problem, { ..result, flow: [1L, 0L], cost: 9L, }))
  assert_false(verify_optimal(problem, { ..result, cost: -2L, }))
  assert_false(
    verify_optimal(problem, {
      ..result,
      potentials: [-9223372036854775808L, 0L],
    }),
  )
}

///|
test "budget exhaustion is distinct from infeasible" {
  let problem : Problem = {
    supply: [0L],
    arcs: [{ from: 0, to: 0, lower: 0L, upper: 1L, cost: -1L, }],
  }
  let exhausted = try {
    ignore(solve(problem, max_cycles=0))
    false
  } catch {
    ResourceLimit(_) => true
    _ => false
  }
  assert_true(exhausted)
  guard solve(problem, max_cycles=1) is Optimal(result) else {
    fail("expected optimum")
  }
  assert_eq(result.cost, -1L)
}

///|
test "all integer cost arithmetic remains exact beyond a 32-bit total" {
  let problem : Problem = {
    supply: [1000000L, -1000000L],
    arcs: [{ from: 0, to: 1, lower: 0L, upper: 1000000L, cost: 1000000L, }],
  }
  guard solve(problem) is Optimal(result) else { fail("expected solution") }
  assert_eq(result.cost, 1000000000000L)
  assert_true(verify_optimal(problem, result))
}

///|
test "DIMACS rejects inconsistent descriptors and imports signed supplies" {
  let problem = parse_dimacs("c test\np min 2 1\nn 1 2\nn 2 -2\na 1 2 1 3 4\n")
  guard solve(problem) is Optimal(result) else { fail("expected solution") }
  assert_eq(result.cost, 8L)
  let invalid = try {
    ignore(parse_dimacs("p min 2 2\na 1 2 0 1 0\n"))
    false
  } catch {
    InvalidModel(_) => true
    _ => false
  }
  assert_true(invalid)
}
