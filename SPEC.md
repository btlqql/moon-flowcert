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
