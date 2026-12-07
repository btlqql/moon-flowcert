///|
fn feasible_residual(problem : Problem) -> (Array[ResidualArc], Cut?) {
  let n = problem.supply.length()
  let source = n
  let sink = n + 1
  let (arcs, required) = initial_residual(problem)
  let mut outstanding = 0L
  for node, demand in required {
    if demand > 0L {
      add_arc(arcs, source, node, demand, 0L)
      outstanding += demand
    } else if demand < 0L {
      add_arc(arcs, node, sink, -demand, 0L)
    }
  }
  let adjacency : Array[Array[Int32]] = Array::makei(n + 2, fn(_) { [] })
  for index, arc in arcs {
    adjacency[arc.from].push(index)
  }
  while outstanding > 0L {
    let parent = Array::make(n + 2, -1)
    let reached = Array::make(n + 2, false)
    reached[source] = true
    let queue = [source]
    let mut cursor = 0
    while cursor < queue.length() && !reached[sink] {
      let node = queue[cursor]
      cursor += 1
      for index in adjacency[node] {
        let arc = arcs[index]
        if arc.remaining > 0L && !reached[arc.to] {
          reached[arc.to] = true
          parent[arc.to] = index
          queue.push(arc.to)
        }
      }
    }
    if !reached[sink] {
      let nodes : Array[Int32] = []
      let mut required = 0L
      let mut maximum = 0L
      for node in 0..<n {
        if reached[node] {
          nodes.push(node)
          required += problem.supply[node]
        }
      }
      for arc in problem.arcs {
        if reached[arc.from] && !reached[arc.to] {
          maximum += arc.upper
        }
        if !reached[arc.from] && reached[arc.to] {
          maximum -= arc.lower
        }
      }
      return (arcs, Some({ nodes, required, maximum, }))
    }
    let mut amount = outstanding
    let mut node = sink
    while node != source {
      let index = parent[node]
      if arcs[index].remaining < amount {
        amount = arcs[index].remaining
      }
      node = arcs[index].from
    }
    node = sink
    while node != source {
      let index = parent[node]
      augment(arcs, index, amount)
      node = arcs[index].from
    }
    outstanding -= amount
  }
  (arcs, None)
}
