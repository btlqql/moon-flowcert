///|
/// Maximal inclusive unit cost interval preserving a specific optimal flow.
/// Outside flows are strictly cheaper at the adjacent integer cost, or absent
/// when that bound is already the edge of the allowed cost domain.
pub(all) struct PriceRange {
  arc_index : Int32
  minimum : Int64
  maximum : Int64
  minimum_potentials : Array[Int64]
  maximum_potentials : Array[Int64]
  below_flow : Array[Int64]?
  above_flow : Array[Int64]?
}

///|
const PRICE_LIMIT : Int64 = 1000000L

///|
/// Keep paired residual indices aligned with the original input. While finding
/// a return path, suppress both directions of the quoted arc. Using its own
/// reverse edge would falsely constrain the price of an interior flow.
fn priced_residual(
  problem : Problem,
  solution : Solution,
  arc_index : Int32,
  price : Int64?,
) -> Array[ResidualArc] {
  let edges : Array[ResidualArc] = []
  for index, arc in problem.arcs {
    if index == arc_index && price is None {
      add_arc(edges, arc.from, arc.to, 0L, 0L)
      continue
    }
    let cost = if index == arc_index && price is Some(value) {
      value
    } else {
      arc.cost
    }
    add_arc(edges, arc.from, arc.to, arc.upper - arc.lower, cost)
    augment(edges, index * 2, solution.flow[index] - arc.lower)
  }
  edges
}

///|
/// A one-unit cycle through the priced arc gives a feasible reroute.
/// Its break-even price comes from the cheapest residual return path.
fn price_boundary(
  problem : Problem,
  solution : Solution,
  arc_index : Int32,
  residual : Array[ResidualArc],
  decreasing~ : Bool,
) -> (Int64, Array[Int64]?) {
  let arc = problem.arcs[arc_index]
  let flow = solution.flow[arc_index]
  let limit = if decreasing { -PRICE_LIMIT } else { PRICE_LIMIT }
  if (decreasing && flow == arc.upper) || (!decreasing && flow == arc.lower) {
    return (limit, None)
  }
  let (start, finish) = if decreasing {
    (arc.to, arc.from)
  } else {
    (arc.from, arc.to)
  }
  let (distances, parent, _) = scan_residual(
    residual,
    problem.supply.length(),
    residual.length(),
    source=start,
  )
  let distance = distances[finish]
  if distance == UNREACHED || distance >= PRICE_LIMIT {
    return (limit, None)
  }
  let other = solution.flow.copy()
  other[arc_index] += if decreasing { 1L } else { -1L }
  let mut node = finish
  while node != start {
    let index = parent[node]
    other[index / 2] += if index % 2 == 0 { 1L } else { -1L }
    node = residual[index].from
  }
  (if decreasing { -distance } else { distance }, Some(other))
}

///|
/// Quote one input arc while keeping all other unit costs and constraints fixed.
/// Only residual shortest paths are needed. No reoptimization or price sweep.
pub fn price_range(
  problem : Problem,
  solution : Solution,
  arc_index : Int32,
) -> PriceRange raise FlowError {
  if !verify_optimal(problem, solution) {
    raise InvalidModel("price range requires an optimal certificate")
  }
  if arc_index < 0 || arc_index >= problem.arcs.length() {
    raise InvalidModel("price arc index outside input arcs")
  }
  let residual = priced_residual(problem, solution, arc_index, None)
  let (minimum, below_flow) = price_boundary(
    problem,
    solution,
    arc_index,
    residual,
    decreasing=true,
  )
  let (maximum, above_flow) = price_boundary(
    problem,
    solution,
    arc_index,
    residual,
    decreasing=false,
  )
  fn potentials_at(price : Int64) -> Array[Int64] {
    let edges = priced_residual(problem, solution, arc_index, Some(price))
    let (distances, _, _) = scan_residual(
      edges,
      problem.supply.length(),
      edges.length(),
    )
    distances
  }
  {
    arc_index,
    minimum,
    maximum,
    below_flow,
    above_flow,
    minimum_potentials: potentials_at(minimum),
    maximum_potentials: potentials_at(maximum),
  }
}
