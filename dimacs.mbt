///|
fn decimal(text : String) -> Int64 raise FlowError {
  @string.parse_int64(text) catch {
    _ => raise InvalidModel("invalid DIMACS integer")
  }
}

///|
pub fn parse_dimacs(source : String) -> Problem raise FlowError {
  if source.length() > 4000000 {
    raise ResourceLimit("DIMACS input exceeds four million code units")
  }
  let mut supply : Array[Int64] = []
  let mut seen : Array[Bool] = []
  let arcs : Array[Arc] = []
  let mut expected = -1
  for line in source.split("\n") {
    let words : Array[String] = line
      .to_owned()
      .replace(old="\t", new=" ")
      .split(" ")
      .map(fn(word) { word.trim().to_owned() })
      .filter(fn(word) { !word.is_empty() })
      .collect()
    if words.is_empty() || words[0] == "c" {
      continue
    }
    match words[0] {
      "p" => {
        if expected != -1 || words.length() != 4 || words[1] != "min" {
          raise InvalidModel("expected one p min NODES ARCS")
        }
        let count = decimal(words[2])
        let edges = decimal(words[3])
        if count < 1L || count > 128L || edges < 0L || edges > 4096L {
          raise InvalidModel("DIMACS model count outside limits")
        }
        supply = Array::make(count.to_int(), 0L)
        seen = Array::make(count.to_int(), false)
        expected = edges.to_int()
      }
      "n" => {
        if expected == -1 || words.length() != 3 || !arcs.is_empty() {
          raise InvalidModel("node descriptors must follow p and precede arcs")
        }
        let node = decimal(words[1])
        if node < 1L ||
          node > supply.length().to_int64() ||
          seen[node.to_int() - 1] {
          raise InvalidModel("invalid or duplicate DIMACS node")
        }
        seen[node.to_int() - 1] = true
        supply[node.to_int() - 1] = decimal(words[2])
      }
      "a" => {
        if expected == -1 || words.length() != 6 || arcs.length() >= expected {
          raise InvalidModel("invalid DIMACS arc descriptor count")
        }
        let from = decimal(words[1])
        let to = decimal(words[2])
        if from < 1L ||
          from > supply.length().to_int64() ||
          to < 1L ||
          to > supply.length().to_int64() {
          raise InvalidModel("invalid DIMACS endpoint")
        }
        arcs.push({
          from: from.to_int() - 1,
          to: to.to_int() - 1,
          lower: decimal(words[3]),
          upper: decimal(words[4]),
          cost: decimal(words[5]),
        })
      }
      _ => raise InvalidModel("unrecognized DIMACS line")
    }
  }
  if expected != arcs.length() {
    raise InvalidModel("DIMACS arc count does not match p line")
  }
  let problem = Problem::{ supply, arcs, }
  problem.validate()
  problem
}
