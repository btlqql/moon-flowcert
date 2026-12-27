# Sources and licenses

MoonFlowCert is an original MoonBit implementation of standard residual
network, augmenting path, negative-cycle cancellation and primal/dual
certificate methods. Its runtime uses MoonBit core. No external solver is
called by the library or CLI.

The transportation instance in examples/transport-google.json transcribes
the five-node supplies, capacities and costs from Google Developers,
[Minimum Cost Flows](https://developers.google.com/optimization/flow/mincostflow).
The input numbers have been rearranged into the project's JSON format.
The source article is available under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The published optimum is 150. No Google sample code is included.
The other scenarios are authored examples.

The optional Python verification uses NetworkX 3.5, licensed BSD-3-Clause.
Its network-simplex solver supplies an independent algorithm. Exhaustive
integer enumeration also checks 80 small inputs.
[NetworkX network_simplex](https://networkx.org/documentation/stable/reference/algorithms/generated/networkx.algorithms.flow.network_simplex.html)

The DIMACS text reader follows the minimum-cost problem line, node supply,
and lower/upper cost arc records. JSON and the library additionally allow
parallel arcs and self loops. All accepted counts and numeric magnitudes
are specified in SPEC.md.
[DIMACS description](https://lpsolve.sourceforge.net/5.5/DIMACS_mcf.htm)

Development used AI assistance for implementation, review, tests and
documentation. The project retains the actual source, scenarios, independent
checker, reproducible commands and validation results for review.
