///|
fn field(value : Json, name : String) -> Json raise FlowError {
  guard value is Object(fields) else { raise InvalidModel("expected object") }
  guard fields.get(name) is Some(item) else {
    raise InvalidModel("missing " + name)
  }
  item
}

///|
fn array(value : Json) -> Array[Json] raise FlowError {
  guard value is Array(items) else { raise InvalidModel("expected array") }
  items
}

///|
fn integer(value : Json) -> Int64 raise FlowError {
  match value {
    String(text) =>
      @string.parse_int64(text) catch {
        _ => raise InvalidModel("invalid integer string")
      }
    Number(number, ..) => {
      if !(number >= -9007199254740991.0 && number <= 9007199254740991.0) ||
        number.to_int64().to_double() != number {
        raise InvalidModel("expected exact integer")
      }
      number.to_int64()
    }
    _ => raise InvalidModel("expected integer or decimal integer string")
  }
}

///|
fn integer_array(value : Json) -> Array[Int64] raise FlowError {
  array(value).map(fn(value) raise FlowError { integer(value) })
}

///|
fn small_integer(value : Json) -> Int32 raise FlowError {
  let number = integer(value)
  if number < -1000000000L || number > 1000000000L {
    raise InvalidModel("index or count outside signed one billion")
  }
  number.to_int()
}

///|
pub fn problem_from_json(value : Json) -> Problem raise FlowError {
  let supply = integer_array(field(value, "supply"))
  let arcs = array(field(value, "arcs")).map(fn(arc) raise FlowError {
    Arc::{
      from: small_integer(field(arc, "from")),
      to: small_integer(field(arc, "to")),
      lower: integer(field(arc, "lower")),
      upper: integer(field(arc, "upper")),
      cost: integer(field(arc, "cost")),
    }
  })
  let problem = Problem::{ supply, arcs, }
  problem.validate()
  problem
}

///|
fn integers_json(values : Array[Int64]) -> Json {
  Json(values.map(fn(value) { Json::string(value.to_string()) }))
}

///|
pub fn outcome_to_json(outcome : Outcome) -> Json {
  match outcome {
    Optimal(solution) =>
      Json::object({
        "status": Json::string("optimal"),
        "flow": integers_json(solution.flow),
        "potentials": integers_json(solution.potentials),
        "cost": Json::string(solution.cost.to_string()),
        "cancelled_cycles": Json(solution.cancelled_cycles),
      })
    Infeasible(cut) =>
      Json::object({
        "status": Json::string("infeasible"),
        "nodes": Json(cut.nodes),
        "required": Json::string(cut.required.to_string()),
        "maximum": Json::string(cut.maximum.to_string()),
      })
  }
}

///|
pub fn outcome_from_json(value : Json) -> Outcome raise FlowError {
  match field(value, "status") {
    String("optimal") =>
      Optimal({
        flow: integer_array(field(value, "flow")),
        potentials: integer_array(field(value, "potentials")),
        cost: integer(field(value, "cost")),
        cancelled_cycles: 0,
      })
    String("infeasible") =>
      Infeasible({
        nodes: array(field(value, "nodes")).map(fn(value) raise FlowError {
          small_integer(value)
        }),
        required: integer(field(value, "required")),
        maximum: integer(field(value, "maximum")),
      })
    _ => raise InvalidModel("expected optimal or infeasible certificate status")
  }
}

///|
pub fn execute(request : Json) -> Json raise FlowError {
  let input = field(request, "problem")
  let problem = match input {
    String(source) => parse_dimacs(source)
    _ => problem_from_json(input)
  }
  let outcome = if request is Object(fields) &&
    fields.get("certificate") is Some(value) {
    outcome_from_json(value)
  } else {
    let max_cycles = if request is Object(fields) &&
      fields.get("max_cycles") is Some(value) {
      small_integer(value)
    } else {
      10000
    }
    solve(problem, max_cycles~)
  }
  let verified = match outcome {
    Optimal(solution) => verify_optimal(problem, solution)
    Infeasible(cut) => verify_infeasible(problem, cut)
  }
  Json::object({
    "certificate": outcome_to_json(outcome),
    "verified": Json(verified),
  })
}
