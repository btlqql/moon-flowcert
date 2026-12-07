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
    let distance = Array::make(n, 0L)
    let parent = Array::make(n, -1)
    let mut updated = -1
    for _ in 0..<n {
      updated = -1
      for index in 0..<edge_count {
        let arc = arcs[index]
        if arc.remaining > 0L &&
          distance[arc.to] > distance[arc.from] + arc.cost {
          distance[arc.to] = distance[arc.from] + arc.cost
          parent[arc.to] = index
          updated = arc.to
        }
      }
      if updated == -1 {
        break
      }
    }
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
