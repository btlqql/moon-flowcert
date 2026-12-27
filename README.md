# MoonFlowCert

An exact integer minimum-cost circulation library for quota allocation,
transportation and capacity planning. Each arc has a lower bound, an upper
bound and a signed unit cost. The result includes either an optimal
flow/potential certificate or a cut explaining infeasibility. The library
also certifies how far a carrier can change one quoted unit price
while the current allocation remains optimal.

## Run the transportation example

Install [MoonBit](https://www.moonbitlang.com/download/) 1.0.0-rc3 or
newer and Node.js 22.3 or newer. From a fresh checkout, run

```sh
git clone --branch v0.2.1 https://github.com/btlqql/moon-flowcert.git
cd moon-flowcert
moon version --all
moon update
moon run cmd/main --target js -- examples/transport-google.json
```

The returned cost is `"150"` and `verified` is true. The quota example costs
10, the bounded negative-cycle example costs −10, and the shortage example
returns the node set `[0]` with required flow 4 and maximum net outward
capacity 2. Run the corresponding JSON files in examples/.

## Use the library

To try the [published library](https://mooncakes.io/docs/btlqql/moon_flowcert@0.2.1)
in an empty directory, create these three files and run `moon update`
followed by `moon test --target js --deny-warn`.

`moon.mod`

```text
name = "example/flow_consumer"
version = "0.1.0"
import { "btlqql/moon_flowcert@0.2.1" }
```

`moon.pkg`

```text
import { "btlqql/moon_flowcert" @flow } for "wbtest"
```

`consumer_wbtest.mbt`

```moonbit
test "ship two units and verify the invoice" {
  let problem : @flow.Problem = {
    supply: [2L, -2L],
    arcs: [{ from: 0, to: 1, lower: 1L, upper: 3L, cost: 7L }],
  }
  guard @flow.solve(problem) is @flow.Optimal(solution) else {
    fail("expected a feasible shipment")
  }
  assert_eq(solution.cost, 14L)
  assert_true(@flow.verify_optimal(problem, solution))
}
```

`verify_optimal(problem, solution)` checks conservation, bounds, total cost,
and every residual reduced cost without invoking the solver.
`verify_infeasible(problem, cut)` recomputes the cut inequality against
the original input. Certificates are ordinary data and can be saved,
transferred and verified in a separate process.

## Review a carrier's price change

The [price review](examples/price-review.json) ships five units. The direct
carrier has a minimum quota of one, a capacity of four and an initial rate
of five. A connecting route costs three per unit and can carry three.
A backup carrier charges eight.

```sh
moon run cmd/main --target js -- examples/price-review.json
```

The current plan `[2, 3, 3, 0]` costs 19. Its exact inclusive price interval
for arc 0 is **[3, 8]**. Ties at the endpoints are allowed. At price 2 the
returned `below_flow` costs 12 against 13 for the current plan. At price 9
the `above_flow` costs 26 against 27. Both reroutes preserve every quota.
The quote applies to this plan with one rate varied and other inputs fixed.

Use `price_range(problem, solution, 0)` with an optimal certificate and
`verify_price_range(problem, solution, range)` to audit the proof. The range
contains endpoint potentials and adjacent cheaper plans. Its checker makes
linear passes over nodes and arcs without optimization or shortest paths.
See the [derivation and witness contract](SPEC.md#single-arc-price-certificate).

## Audit the same quote without solving again

The [standalone audit request](examples/audit/dimacs-quote.json) encodes
the same shipment as DIMACS text and includes both proofs. Run it from the
repository root.

```sh
moon run cmd/main --target js -- examples/audit/dimacs-quote.json
```

The audit returns `verified: true` with a cycle budget of zero. Changing
the submitted maximum from `"8"` to `"7"` makes the checker reject the
proof. Removing both proofs from the original request triggers
`resource_limit` because solving this instance needs cycle cancellation.

## JSON and DIMACS

A request contains `problem` with `supply` and ordered `arcs`. An arc has
zero-based `from`, `to`, `lower`, `upper`, and `cost` fields. A positive
supply is required net outflow. Supply totals must equal zero.
`problem` can also hold a DIMACS `p min` text string, whose endpoints
are one-based. The public `parse_dimacs` API accepts the same text.

Use signed decimal strings or plain JSON integer tokens within
±9,007,199,254,740,991. Hex prefixes, digit separators, decimal points,
exponents and duplicate object keys are rejected. The CLI accepts regular
UTF-8 files of at most 4,000,000 bytes. Use `execute_text(source)` to
apply the same JSON checks in MoonBit. `execute(request)` accepts a Json
tree that may already have discarded tokens or duplicate fields. Int64
certificate values are decimal strings. Add a saved `certificate` to
the request to check it independently. The CLI exits 0 for a valid
optimal or infeasible certificate, 1 for a rejected certificate, and
2 for invalid input or an exhausted resource budget.

An optional zero-based `price_arc` requests a quote for the corresponding
input arc, including for DIMACS requests. If the model is infeasible the
response contains the cut only. To audit a quote, submit `problem`,
`price_arc`, and the saved `certificate` and `price_range` objects together.
The CLI checks that the quoted arc is the requested one. A detached
`price_range` without both the arc and the solution is an input error.

## Validation

The optional independent checks use Python 3.11 or newer and NetworkX.

```sh
moon fmt --check
moon check --target all --deny-warn
moon build --target js --deny-warn
moon test --target js --deny-warn
moon test --target js --release --deny-warn
python -m pip install networkx==3.5
python scripts/verify.py
```

The external network-simplex reference and independent witness checker
agree on 180 seeded models, including 126 feasible and 54 infeasible
models. Exhaustive enumeration also checks 80 models. Detached certificate
and deliberately forged cost checks exercise the CLI's ordinary entry.
The same run checks quoted plans at each endpoint with network simplex,
independently intersects all feasible plans' cost inequalities on tiny
inputs, and rejects altered endpoint witnesses. The reproducible report is
`_build/verification.json`. CI pins MoonBit compiler and core to
`1.0.0-rc3+59b6157b9` and runs the 15 library tests in debug and release
mode on JS, Wasm, Wasm GC and Native. The file CLI targets JS.

## Arithmetic, limits and ecosystem

All model and certificate arithmetic uses Int64. A model accepts 1–128
nodes and at most 4,096 arcs, capacities up to 1,000,000, absolute costs up
to 1,000,000, and absolute node supplies up to 1,000,000,000. These bounds
keep aggregate arithmetic representable. The default cancellation budget
is 10,000 cycles. Exhaustion raises `ResourceLimit`, distinct from
certified infeasibility. The algorithm targets bounded problem instances,
and cancellation iteration counts are reported.

moongraph provides general graph and flow algorithms. AtCoder's MoonBit
port includes nonnegative-original-cost flow. MoonFlowCert concentrates on
an exact integer model and separately callable proof checkers for both
outcomes. [moongraph](https://mooncakes.io/docs/moonbitstack/moongraph@0.3.0) ·
[ACL port](https://mooncakes.io/docs/manabeai/ac-library-mbt@0.1.1)

[MIT license](LICENSE) · [Specification](SPEC.md) · [Sources](THIRD_PARTY.md) ·
[Submission summary](docs/proposal.md) · [Full proposal](docs/proposal-full.md)
