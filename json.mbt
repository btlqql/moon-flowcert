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
    String(text) => decimal(text)
    Number(number, repr~) => {
      if !(number >= -9007199254740991.0 && number <= 9007199254740991.0) ||
        number.to_int64().to_double() != number {
        raise InvalidModel("expected exact integer")
      }
      let result = number.to_int64()
      // A near-integer fraction can round to an integer in binary64.
      if repr is Some(token) && decimal(token) != result {
        raise InvalidModel("integer token and value disagree")
      }
      result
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
fn optional_flow(value : Json) -> Array[Int64]? raise FlowError {
  match value {
    Null => None
    _ => Some(integer_array(value))
  }
}

///|
pub fn price_range_from_json(value : Json) -> PriceRange raise FlowError {
  {
    arc_index: small_integer(field(value, "arc_index")),
    minimum: integer(field(value, "minimum")),
    maximum: integer(field(value, "maximum")),
    minimum_potentials: integer_array(field(value, "minimum_potentials")),
    maximum_potentials: integer_array(field(value, "maximum_potentials")),
    below_flow: optional_flow(field(value, "below_flow")),
    above_flow: optional_flow(field(value, "above_flow")),
  }
}

///|
pub fn price_range_to_json(range : PriceRange) -> Json {
  fn optional(values : Array[Int64]?) -> Json {
    match values {
      Some(flow) => integers_json(flow)
      None => Json::null()
    }
  }
  Json::object({
    "arc_index": Json(range.arc_index),
    "minimum": Json::string(range.minimum.to_string()),
    "maximum": Json::string(range.maximum.to_string()),
    "minimum_potentials": integers_json(range.minimum_potentials),
    "maximum_potentials": integers_json(range.maximum_potentials),
    "below_flow": optional(range.below_flow),
    "above_flow": optional(range.above_flow),
  })
}

///|
/// Parse a complete wire request without losing duplicate fields or rounding
/// the original number tokens before integer validation.
pub fn execute_text(source : String) -> Json raise {
  let request = @json.parse(
    source,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  )
  execute(request)
}

///|
/// Use `execute_text` for unparsed input. An already decoded Json value may
/// have lost the original token or discarded duplicate keys.
pub fn execute(request : Json) -> Json raise FlowError {
  guard request is Object(fields) else { raise InvalidModel("expected object") }
  let input = field(request, "problem")
  let problem = match input {
    String(source) => parse_dimacs(source)
    _ => problem_from_json(input)
  }
  let quote = match fields.get("price_arc") {
    None => None
    Some(value) => {
      let index = small_integer(value)
      if index < 0 || index >= problem.arcs.length() {
        raise InvalidModel("price arc index outside input arcs")
      }
      Some(index)
    }
  }
  let submitted = fields.get("price_range")
  if submitted is Some(_) &&
    (quote is None || fields.get("certificate") is None) {
    raise InvalidModel(
      "a detached price_range requires price_arc and certificate",
    )
  }
  let outcome = if fields.get("certificate") is Some(value) {
    outcome_from_json(value)
  } else {
    let max_cycles = if fields.get("max_cycles") is Some(value) {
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
  if quote is Some(index) && outcome is Optimal(solution) && verified {
    let range = match submitted {
      Some(value) => price_range_from_json(value)
      None => price_range(problem, solution, index)
    }
    let valid = range.arc_index == index &&
      verify_price_range(problem, solution, range)
    return Json::object({
      "certificate": outcome_to_json(outcome),
      "price_range": price_range_to_json(range),
      "verified": Json(valid),
    })
  }
  Json::object({
    "certificate": outcome_to_json(outcome),
    "verified": Json(verified && submitted is None),
  })
}
