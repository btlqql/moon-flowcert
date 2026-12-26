# Exact bounded circulation

Each arc has integer lower and upper capacities and a signed integer unit cost.
Node supply is outflow minus inflow, and total supply equals zero. The solver
either returns a feasible minimum-cost integer flow and node potentials, or a
set of nodes whose supply exceeds the maximum possible net outward flow.

A separate public checker validates capacities, conservation, total cost, and
nonnegative reduced cost on every residual arc. A second checker validates the
cut inequality directly against the original model.

Capacities and absolute costs are at most one million, each node supply has
absolute value at most one billion. Up to 128 nodes and 4096 arcs are accepted.
All flow, cost, balance, distance, and certificate arithmetic uses Int64.
Cycle cancellation has an explicit iteration budget. Exhaustion returns a
resource error.

## Single-arc price certificate

Given a verified optimal flow, `price_range` finds the largest integer
interval in [−1,000,000, 1,000,000] for which this same flow remains
optimal. It varies one original arc's unit cost while fixing supply,
all capacities, and all other prices. The input arc's zero-based position
distinguishes parallel routes. Tied optima count as optimal.

Remove both residual directions of the selected arc u→v. If the original
flow has spare capacity, a one-unit increase needs a return path v→u.
The cheapest path's cost d imposes the lower bound −d, because the cycle
cost at price p is p+d. If flow exceeds its lower bound, a decrease uses
the reverse arc and the cheapest u→v path, giving the upper bound d from
the cycle cost d−p. Missing paths impose no restriction. For a self-loop
the return path is empty and has cost zero. A route cannot serve as its
own reverse detour.

Any feasible change decomposes into residual cycles. A simple cycle
avoiding the quoted route retains its original nonnegative cost. Each
cycle using it imposes one of the two conditions above. Bellman–Ford
finds both paths and recomputes feasible node potentials for the two
endpoint prices. At most four scans use O(VE) time and O(V+E) space
after an optimal certificate is available. No optimization budget is
consumed by the quote.

The independent checker first validates the original plan. At both
endpoints it recalculates the plan's cost and checks the supplied potentials
against every residual direction. The difference in cost to each feasible
competitor is affine in a single price, so endpoint checks cover the whole
interval. One price unit beyond each endpoint a feasible, strictly cheaper
flow proves maximality. At a domain edge that witness must be null.
Cheaper alternatives need not be globally optimal at the new price.

The JSON object contains `arc_index`, inclusive `minimum` and `maximum`,
`minimum_potentials`, `maximum_potentials`, and the optional witnesses
`below_flow` and `above_flow`. Both witness keys are required even when
null. All amounts and prices are serialized as decimal strings.
