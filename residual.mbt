///|
priv struct ResidualArc {
  from : Int32
  to : Int32
  mut remaining : Int64
  cost : Int64
}

///|
fn add_arc(
  arcs : Array[ResidualArc],
  from : Int32,
  to : Int32,
  capacity : Int64,
  cost : Int64,
) -> Unit {
  arcs.push({ from, to, remaining: capacity, cost, })
  arcs.push({ from: to, to: from, remaining: 0L, cost: -cost, })
}

///|
fn augment(arcs : Array[ResidualArc], index : Int32, amount : Int64) -> Unit {
  arcs[index].remaining -= amount
  arcs[index ^ 1].remaining += amount
}

///|
fn initial_residual(problem : Problem) -> (Array[ResidualArc], Array[Int64]) {
  let arcs : Array[ResidualArc] = []
  let required = problem.supply.copy()
  for arc in problem.arcs {
    add_arc(arcs, arc.from, arc.to, arc.upper - arc.lower, arc.cost)
    required[arc.from] -= arc.lower
    required[arc.to] += arc.lower
  }
  (arcs, required)
}

///|
/// Larger than any finite path or intermediate relaxation under the model limits.
const UNREACHED : Int64 = 1000000000000000L

///|
/// Bellman-Ford from one source, or from a zero-cost super-source over all nodes.
/// A last-pass update identifies a negative cycle. The edge limit excludes
/// auxiliary source/sink arcs from feasibility search.
fn scan_residual(
  arcs : Array[ResidualArc],
  n : Int32,
  edge_count : Int32,
  source? : Int32,
) -> (Array[Int64], Array[Int32], Int32) {
  let distance = match source {
    Some(start) => {
      let values = Array::make(n, UNREACHED)
      values[start] = 0L
      values
    }
    None => Array::make(n, 0L)
  }
  let parent = Array::make(n, -1)
  let mut updated = -1
  for _ in 0..<n {
    updated = -1
    for index in 0..<edge_count {
      let arc = arcs[index]
      if arc.remaining > 0L &&
        distance[arc.from] != UNREACHED &&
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
  (distance, parent, updated)
}
