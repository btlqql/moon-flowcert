///|
pub(all) suberror FlowError {
  InvalidModel(String)
  ResourceLimit(String)
}

///|
/// Both DIMACS tokens and JSON strings use decimal notation. The generic
/// integer parser also accepts base prefixes and separators by default.
fn decimal(text : String) -> Int64 raise FlowError {
  if text.contains("_") {
    raise InvalidModel("integer separators are not allowed")
  }
  @string.parse_int64(text, radix=10) catch {
    _ => raise InvalidModel("expected a signed decimal Int64")
  }
}

///|
pub(all) struct Arc {
  from : Int32
  to : Int32
  lower : Int64
  upper : Int64
  cost : Int64
}

///|
pub(all) struct Problem {
  supply : Array[Int64]
  arcs : Array[Arc]
}

///|
pub(all) struct Solution {
  flow : Array[Int64]
  potentials : Array[Int64]
  cost : Int64
  cancelled_cycles : Int32
}

///|
pub(all) struct Cut {
  nodes : Array[Int32]
  required : Int64
  maximum : Int64
}

///|
pub(all) enum Outcome {
  Optimal(Solution)
  Infeasible(Cut)
}

///|
pub fn Problem::validate(self : Problem) -> Unit raise FlowError {
  if self.supply.is_empty() || self.supply.length() > 128 {
    raise InvalidModel("expected 1..128 nodes")
  }
  if self.arcs.length() > 4096 {
    raise InvalidModel("at most 4096 arcs")
  }
  let mut total = 0L
  for value in self.supply {
    if value < -1000000000L || value > 1000000000L {
      raise InvalidModel("node supply outside signed one billion")
    }
    total += value
  }
  if total != 0L {
    raise InvalidModel("node supplies must sum to zero")
  }
  for arc in self.arcs {
    if arc.from < 0 ||
      arc.to < 0 ||
      arc.from >= self.supply.length() ||
      arc.to >= self.supply.length() {
      raise InvalidModel("arc endpoint outside nodes")
    }
    if arc.lower < 0L || arc.lower > arc.upper || arc.upper > 1000000L {
      raise InvalidModel("capacities require 0 <= lower <= upper <= 1000000")
    }
    if arc.cost < -1000000L || arc.cost > 1000000L {
      raise InvalidModel("absolute cost exceeds 1000000")
    }
  }
}
