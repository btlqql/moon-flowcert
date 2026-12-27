///|
test "transport input rejects rounded numbers and nondecimal tokens" {
  for
    token in [
      "1.0000000000000000001", "1e0", "\"0x1\"", "\"0b1\"", "\"0_1\"", "\"9223372036854775808\"",
    ] {
    let rejected = try {
      ignore(
        execute_text("{\"problem\":{\"supply\":[\{token},-1],\"arcs\":[]}}"),
      )
      false
    } catch {
      InvalidModel(_) => true
      _ => false
    }
    assert_true(rejected)
  }
  let request =
    #|{"problem":{"supply":["+001","-1"],"arcs":[]}}
  let report = execute_text(request)
  assert_eq(field(report, "verified"), Json(true))
  assert_eq(field(field(report, "certificate"), "required"), Json("1"))
}

///|
test "duplicate fields inside a submitted cut never reach verification" {
  let request =
    #|{"problem":{"supply":[1,-1],"arcs":[]},
    #| "certificate":{"status":"infeasible","nodes":[0],
    #| "required":"2","requ\u0069red":"1","maximum":"0"}}
  let rejected = try {
    ignore(execute_text(request))
    false
  } catch {
    error => error.to_string().contains("required")
  }
  assert_true(rejected)
}

///|
test "a DIMACS quote can be independently replayed and a modified upper bound rejected" {
  let source = "p min 2 2\nn 1 2\nn 2 -2\na 1 2 0 3 3\na 1 2 0 2 7\n"
  let response = execute_text(
    Json::object({ "problem": Json(source), "price_arc": Json(0) }).stringify(),
  )
  let certificate = field(response, "certificate")
  let quote = price_range_from_json(field(response, "price_range"))
  assert_eq(quote.maximum, 7L)
  fn replay(range : PriceRange) -> Json raise {
    execute_text(
      Json::object({
        "problem": Json(source),
        "price_arc": Json(0),
        "certificate": certificate,
        "price_range": price_range_to_json(range),
      }).stringify(),
    )
  }
  assert_eq(field(replay(quote), "verified"), Json(true))
  assert_eq(field(replay({ ..quote, maximum: 6L, }), "verified"), Json(false))
}

///|
test "DIMACS and JSON share strict decimal parsing" {
  for token in ["0x10", "0b11", "1_2", "1.0"] {
    let rejected = try {
      ignore(parse_dimacs("p min 1 1\na 1 1 0 1 \{token}\n"))
      false
    } catch {
      InvalidModel(_) => true
      _ => false
    }
    assert_true(rejected)
  }
}
