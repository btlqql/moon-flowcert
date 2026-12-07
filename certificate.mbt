///|
/// Validate a primal/dual witness directly, without running the optimizer.
pub fn verify_optimal(
  problem : Problem,
  solution : Solution,
) -> Bool raise FlowError {
  problem.validate()
  if solution.flow.length() != problem.arcs.length() ||
    solution.potentials.length() != problem.supply.length() {
    return false
  }
  for potential in solution.potentials {
    if potential < -1000000000000000L || potential > 1000000000000000L {
      return false
    }
  }
  let balance = Array::make(problem.supply.length(), 0L)
  let mut cost = 0L
  for index, arc in problem.arcs {
    let flow = solution.flow[index]
    if flow < arc.lower || flow > arc.upper {
      return false
    }
    balance[arc.from] += flow
    balance[arc.to] -= flow
    cost += flow * arc.cost
    let reduced = arc.cost +
      solution.potentials[arc.from] -
      solution.potentials[arc.to]
    if (flow < arc.upper && reduced < 0L) || (flow > arc.lower && reduced > 0L) {
      return false
    }
  }
  cost == solution.cost && balance == problem.supply
}

///|
/// The cut's required net outflow exceeds upper(out) minus lower(in).
pub fn verify_infeasible(problem : Problem, cut : Cut) -> Bool raise FlowError {
  problem.validate()
  let included = Array::make(problem.supply.length(), false)
  let mut required = 0L
  for node in cut.nodes {
    if node < 0 || node >= included.length() || included[node] {
      return false
    }
    included[node] = true
    required += problem.supply[node]
  }
  let mut maximum = 0L
  for arc in problem.arcs {
    if included[arc.from] && !included[arc.to] {
      maximum += arc.upper
    }
    if !included[arc.from] && included[arc.to] {
      maximum -= arc.lower
    }
  }
  required == cut.required && maximum == cut.maximum && required > maximum
}
