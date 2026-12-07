# MoonFlowCert

An exact integer minimum-cost circulation library for quota allocation,
transportation and capacity planning. Each arc has a lower bound, an upper
bound and a signed unit cost. The result includes either an optimal
flow/potential certificate or a cut explaining infeasibility.

## Run the transportation example

Install MoonBit and Node.js 22.3 or newer. From this repository run

```sh
moon run cmd/main --target js -- examples/transport-google.json
```

The returned cost is `"150"` and `verified` is true. The quota example costs
10, the bounded negative-cycle example costs −10, and the shortage example
returns the node set `[0]` with required flow 4 and maximum net outward
capacity 2. Run the corresponding JSON files in examples/.

## Use the library

```sh
moon add btlqql/moon_flowcert@0.1.0
```

Import `btlqql/moon_flowcert` as `@flow`.

```moonbit
let problem : @flow.Problem = {
  supply: [2L, -2L],
  arcs: [{ from: 0, to: 1, lower: 1L, upper: 3L, cost: 7L }],
}
let result = @flow.solve(problem)
```

`verify_optimal(problem, solution)` checks conservation, bounds, total cost,
and every residual reduced cost without invoking the solver.
`verify_infeasible(problem, cut)` recomputes the cut inequality against
the original input. Certificates are ordinary data and can be saved,
transferred and verified in a separate process.

## JSON and DIMACS

A request contains `problem` with `supply` and ordered `arcs`. An arc has
zero-based `from`, `to`, `lower`, `upper`, and `cost` fields. A positive
supply is required net outflow. Supply totals must equal zero.
`problem` can also hold a DIMACS `p min` text string, whose endpoints
are one-based. The public `parse_dimacs` API accepts the same text.

Input integers can be decimal strings or exact JSON integers. Int64
certificate values are decimal strings. Add a saved `certificate` to
the request to check it independently. The CLI exits 0 for a valid
optimal or infeasible certificate, 1 for a rejected certificate, and
2 for invalid input or an exhausted resource budget.

## Validation

```sh
moon test --target js --deny-warn
python -m pip install networkx==3.5
python scripts/verify.py
```

The external network-simplex reference and independent witness checker
agree on 180 seeded models, including 126 feasible and 54 infeasible
models. Exhaustive enumeration also checks 80 models. Detached certificate
and deliberately forged cost checks exercise the CLI's ordinary entry.
The reproducible report is `_build/verification.json`.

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
[ACL port](https://mooncakes.io/docs/manabeai/ac-library-mbt@0.1.0)

[Specification](SPEC.md) · [Sources](THIRD_PARTY.md) ·
[Submission summary](docs/proposal.md) · [Full proposal](docs/proposal-full.md)
