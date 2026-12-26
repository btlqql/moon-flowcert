///|
/// Minimize all finite-capacity cycles, including disconnected negative cycles.
pub fn solve(
  problem : Problem,
  max_cycles~ : Int32 = 10000,
) -> Outcome raise FlowError {
  problem.validate()
  if max_cycles < 0 || max_cycles > 100000 {
    raise InvalidModel("cycle budget requires 0..100000")
  }
  let (arcs, cut) = feasible_residual(problem)
  if cut is Some(cut) {
    return Infeasible(cut)
  }
  let n = problem.supply.length()
  let edge_count = problem.arcs.length() * 2
  for cycles in 0..<=max_cycles {
    let (distance, parent, updated) = scan_residual(arcs, n, edge_count)
    if updated == -1 {
      let flow = Array::makei(problem.arcs.length(), fn(index) {
        problem.arcs[index].upper - arcs[index * 2].remaining
      })
      let mut cost = 0L
      for index, arc in problem.arcs {
        cost += arc.cost * flow[index]
      }
      return Optimal({
        flow,
        potentials: distance,
        cost,
        cancelled_cycles: cycles,
      })
    }
    if cycles == max_cycles {
      raise ResourceLimit("negative-cycle cancellation budget exhausted")
    }
    let mut node = updated
    for _ in 0..<n {
      node = arcs[parent[node]].from
    }
    let start = node
    let cycle : Array[Int32] = []
    let mut amount = 1000000L
    while true {
      let index = parent[node]
      cycle.push(index)
      if arcs[index].remaining < amount {
        amount = arcs[index].remaining
      }
      node = arcs[index].from
      if node == start {
        break
      }
    }
    for index in cycle {
      augment(arcs, index, amount)
    }
  }
  raise ResourceLimit("cycle budget exhausted")
}
