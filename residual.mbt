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
