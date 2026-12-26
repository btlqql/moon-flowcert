///|
/// Preconditions: problem dimensions and arc bounds were validated.
fn feasible_cost(problem : Problem, flows : Array[Int64]) -> Int64? {
  if flows.length() != problem.arcs.length() {
    return None
  }
  let balance = Array::make(problem.supply.length(), 0L)
  let mut cost = 0L
  for index, arc in problem.arcs {
    let flow = flows[index]
    if flow < arc.lower || flow > arc.upper {
      return None
    }
    balance[arc.from] += flow
    balance[arc.to] -= flow
    cost += flow * arc.cost
  }
  if balance == problem.supply {
    Some(cost)
  } else {
    None
  }
}

///|
/// Validate a primal/dual witness directly, without running the optimizer.
pub fn verify_optimal(
  problem : Problem,
  solution : Solution,
) -> Bool raise FlowError {
  problem.validate()
  if solution.potentials.length() != problem.supply.length() ||
    feasible_cost(problem, solution.flow) != Some(solution.cost) {
    return false
  }
  for potential in solution.potentials {
    if potential < -1000000000000000L || potential > 1000000000000000L {
      return false
    }
  }
  for index, arc in problem.arcs {
    let flow = solution.flow[index]
    let reduced = arc.cost +
      solution.potentials[arc.from] -
      solution.potentials[arc.to]
    if (flow < arc.upper && reduced < 0L) || (flow > arc.lower && reduced > 0L) {
      return false
    }
  }
  true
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

///|
/// A fixed feasible plan's cost is affine in one unit price. Optimality at
/// both endpoints proves optimality throughout the interval. Strictly cheaper
/// neighbors exclude any extension. This checker performs no graph search.
pub fn verify_price_range(
  problem : Problem,
  solution : Solution,
  range : PriceRange,
) -> Bool raise FlowError {
  let index = range.arc_index
  if !verify_optimal(problem, solution) ||
    index < 0 ||
    index >= problem.arcs.length() {
    return false
  }
  let arc = problem.arcs[index]
  if range.minimum < -PRICE_LIMIT ||
    range.maximum > PRICE_LIMIT ||
    range.minimum > arc.cost ||
    range.maximum < arc.cost {
    return false
  }
  let arcs = problem.arcs.copy()
  let priced = Problem::{ supply: problem.supply, arcs, }
  fn original_cost(price : Int64) -> Int64 {
    solution.cost + (price - arc.cost) * solution.flow[index]
  }
  fn valid_endpoint(
    price : Int64,
    potentials : Array[Int64],
  ) -> Bool raise FlowError {
    arcs[index] = { ..arc, cost: price, }
    verify_optimal(priced, {
      ..solution,
      cost: original_cost(price),
      potentials,
    })
  }
  fn check_outside(price : Int64, alternative : Array[Int64]?) -> Bool {
    if price < -PRICE_LIMIT || price > PRICE_LIMIT {
      return alternative is None
    }
    guard alternative is Some(flow) else { return false }
    arcs[index] = { ..arc, cost: price, }
    guard feasible_cost(priced, flow) is Some(cost) else { return false }
    cost < original_cost(price)
  }
  valid_endpoint(range.minimum, range.minimum_potentials) &&
  valid_endpoint(range.maximum, range.maximum_potentials) &&
  check_outside(range.minimum - 1L, range.below_flow) &&
  check_outside(range.maximum + 1L, range.above_flow)
}
