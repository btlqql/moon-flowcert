"""Compare the executable against NetworkX network simplex and exhaustive flows."""

from itertools import product
import json
import os
from pathlib import Path
import random
import subprocess
from tempfile import TemporaryDirectory

import networkx as nx

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "_build"


def invoke(folder, problem, **extra):
    path = folder / "request.json"
    path.write_text(json.dumps({"problem": problem, **extra}), encoding="utf-8")
    return invoke_file(path)


def invoke_file(path):
    result = subprocess.run(
        ["node", str(BUILD / "js/debug/build/cmd/main/main.js"), str(path)],
        cwd=ROOT, capture_output=True, text=True, encoding="utf-8", check=False, timeout=30,
    )
    return result.returncode, json.loads(result.stdout)


def check_detached_dimacs(folder, computed):
    path = ROOT / "examples/audit/dimacs-quote.json"
    request = json.loads(path.read_text(encoding="utf-8"))
    assert request["max_cycles"] == 0
    status, audited = invoke_file(path)
    assert status == 0 and audited["verified"]
    assert audited["price_range"] == computed["price_range"]
    for key in ("cost", "flow"):
        assert audited["certificate"][key] == computed["certificate"][key]
    # With no proof and the same zero budget, this instance cannot be solved.
    status, exhausted = invoke(folder, request["problem"], max_cycles=0)
    assert status == 2 and exhausted["error"] == "resource_limit"
    request["price_range"]["maximum"] = "7"
    status, rejected = invoke(folder, **request)
    assert status == 1 and not rejected["verified"]
    return {
        "max_cycles": 0, "verified": True, "without_proof": exhausted["error"],
        "altered_maximum_rejected": True,
    }


def check_wire_rejections(folder):
    # Write literal text. A JSON round trip in Python could discard the
    # duplicate key or round the number before MoonBit even sees the token.
    samples = {
        "rounded_fraction": ('{"supply":[1.0000000000000000001,-1],"arcs":[]}', "invalid_model"),
        "prefixed_string": ('{"supply":["0x1",-1],"arcs":[]}', "invalid_model"),
        "digit_separator": ('{"supply":["1_0",-10],"arcs":[]}', "invalid_model"),
        "duplicate_field": ('{"supply":[0],"supply":[1,-1],"arcs":[]}', "input_error"),
    }
    path = folder / "raw.json"
    for label, (model, expected) in samples.items():
        path.write_text('{"problem":' + model + '}', encoding="utf-8")
        status, rejected = invoke_file(path)
        assert status == 2 and rejected["error"] == expected and "certificate" not in rejected, label
    return list(samples)


def reference(problem):
    graph = nx.MultiDiGraph()
    required = list(problem["supply"])
    fixed_cost = 0
    for index, arc in enumerate(problem["arcs"]):
        required[arc["from"]] -= arc["lower"]
        required[arc["to"]] += arc["lower"]
        fixed_cost += arc["lower"] * arc["cost"]
        graph.add_edge(
            arc["from"], arc["to"], key=index,
            capacity=arc["upper"] - arc["lower"], weight=arc["cost"],
        )
    for node, value in enumerate(required):
        graph.add_node(node, demand=-value)
    try:
        cost, _ = nx.network_simplex(graph)
        return fixed_cost + cost
    except nx.NetworkXUnfeasible:
        return None


def feasible_flows(problem):
    for flow in product(*(range(arc["lower"], arc["upper"] + 1) for arc in problem["arcs"])):
        balance = [0] * len(problem["supply"])
        for amount, arc in zip(flow, problem["arcs"], strict=True):
            balance[arc["from"]] += amount
            balance[arc["to"]] -= amount
        if balance == problem["supply"]:
            cost = sum(amount * arc["cost"] for amount, arc in zip(flow, problem["arcs"], strict=True))
            yield flow, cost


def enumerate_price_range(problem, flow, original_cost, index):
    """Intersect the affine cost inequalities against every feasible plan."""
    minimum, maximum = -1_000_000, 1_000_000
    price = problem["arcs"][index]["cost"]
    for competitor, cost in feasible_flows(problem):
        delta = competitor[index] - flow[index]
        slack = cost - original_cost
        assert slack >= 0
        if delta > 0:
            minimum = max(minimum, price - slack // delta)
        elif delta < 0:
            maximum = min(maximum, price + slack // -delta)
    return minimum, maximum


def check_price_range(problem, report, index, exhaustive):
    certificate = report["certificate"]
    quote = report["price_range"]
    assert quote["arc_index"] == index
    low, high = int(quote["minimum"]), int(quote["maximum"])
    flow = list(map(int, certificate["flow"]))
    original_cost = int(certificate["cost"])
    original_price = problem["arcs"][index]["cost"]
    assert -1_000_000 <= low <= original_price <= high <= 1_000_000
    if exhaustive:
        assert enumerate_price_range(problem, flow, original_cost, index) == (low, high)
    boundary_checks = 0
    for price, dual, reroute, step in (
        (low, "minimum_potentials", "below_flow", -1),
        (high, "maximum_potentials", "above_flow", 1),
    ):
        arcs = [dict(arc) for arc in problem["arcs"]]
        priced = {"arcs": arcs, "supply": problem["supply"]}
        arcs[index]["cost"] = price
        endpoint_cost = original_cost + (price - original_price) * flow[index]
        endpoint = dict(certificate, cost=str(endpoint_cost), potentials=quote[dual])
        assert check_certificate(priced, endpoint) == reference(priced)
        if abs(price + step) > 1_000_000:
            assert quote[reroute] is None
            continue
        arcs[index]["cost"] += step
        alternate = list(map(int, quote[reroute]))
        balance = [0] * len(problem["supply"])
        alternate_cost = 0
        for amount, arc in zip(alternate, arcs, strict=True):
            assert arc["lower"] <= amount <= arc["upper"]
            balance[arc["from"]] += amount
            balance[arc["to"]] -= amount
            alternate_cost += amount * arc["cost"]
        assert balance == problem["supply"]
        assert reference(priced) <= alternate_cost < endpoint_cost + step * flow[index]
        boundary_checks += 1
    return boundary_checks


def check_certificate(problem, certificate):
    if certificate["status"] == "infeasible":
        nodes = set(certificate["nodes"])
        assert len(nodes) == len(certificate["nodes"])
        required = sum(problem["supply"][node] for node in nodes)
        maximum = sum(
            arc["upper"] * (arc["from"] in nodes and arc["to"] not in nodes)
            - arc["lower"] * (arc["from"] not in nodes and arc["to"] in nodes)
            for arc in problem["arcs"]
        )
        assert required == int(certificate["required"]) > maximum == int(certificate["maximum"])
        return None
    flows = list(map(int, certificate["flow"]))
    potentials = list(map(int, certificate["potentials"]))
    balance = [0] * len(problem["supply"])
    cost = 0
    for flow, arc in zip(flows, problem["arcs"], strict=True):
        assert arc["lower"] <= flow <= arc["upper"]
        balance[arc["from"]] += flow
        balance[arc["to"]] -= flow
        cost += flow * arc["cost"]
        reduced = arc["cost"] + potentials[arc["from"]] - potentials[arc["to"]]
        assert flow == arc["upper"] or reduced >= 0
        assert flow == arc["lower"] or reduced <= 0
    assert balance == problem["supply"] and cost == int(certificate["cost"])
    return cost


def random_model(generator, tiny):
    count = generator.randint(1, 5 if tiny else 12)
    edges = []
    for _ in range(generator.randint(0, 7 if tiny else 35)):
        lower = generator.randint(0, 1 if tiny else 15)
        edges.append({
            "from": generator.randrange(count), "to": generator.randrange(count),
            "lower": lower, "upper": lower + generator.randint(0, 2 if tiny else 60),
            "cost": generator.randint(-6, 6),
        })
    if generator.random() < 0.5:
        supply = [0] * count
        for arc in edges:
            value = generator.randint(arc["lower"], arc["upper"])
            supply[arc["from"]] += value
            supply[arc["to"]] -= value
    else:
        supply = [generator.randint(-3, 3) for _ in range(count - 1)]
        supply.append(-sum(supply))
    return {"supply": supply, "arcs": edges}


def main():
    if not __debug__:
        raise RuntimeError("verification requires Python assertions")
    BUILD.mkdir(exist_ok=True)
    subprocess.run(
        [os.environ.get("MOON_BIN", "moon"), "build", "--target", "js", "--deny-warn"],
        cwd=ROOT, check=True,
    )
    generator = random.Random(20261207)
    optimal = infeasible = 0
    quotes = enumerated_quotes = checked_reroutes = 0
    examples = {}
    with TemporaryDirectory(dir=BUILD) as temporary:
        folder = Path(temporary)
        for index in range(180):
            model = random_model(generator, tiny=index < 80)
            expected = reference(model)
            if index < 80:
                assert expected == min((cost for _, cost in feasible_flows(model)), default=None)
            quote = {"price_arc": index % len(model["arcs"])} if model["arcs"] else {}
            status, report = invoke(folder, model, **quote)
            assert status == 0 and report["verified"], (model, report)
            assert check_certificate(model, report["certificate"]) == expected, (model, report, expected)
            proof = {"certificate": report["certificate"], **quote}
            if expected is not None and quote:
                checked_reroutes += check_price_range(model, report, quote["price_arc"], index < 80)
                quotes += 1
                enumerated_quotes += int(index < 80)
                proof["price_range"] = report["price_range"]
                forged = dict(report["price_range"], minimum_potentials=[])
                status, rejected = invoke(folder, model, **dict(proof, price_range=forged))
                assert status == 1 and not rejected["verified"]
            else:
                assert "price_range" not in report
            status, detached = invoke(folder, model, **proof)
            assert status == 0 and detached["verified"]
            if expected is None:
                infeasible += 1
            else:
                optimal += 1
                forged = dict(report["certificate"], cost=str(expected + 1))
                status, rejected = invoke(folder, model, certificate=forged)
                assert status == 1 and not rejected["verified"]
        for path in sorted((ROOT / "examples").glob("*.json")):
            request = json.loads(path.read_text(encoding="utf-8"))
            model = request.pop("problem")
            status, report = invoke_file(path)
            assert status == 0 and report["verified"]
            value = check_certificate(model, report["certificate"])
            assert value == reference(model)
            examples[path.stem] = {"cost": value, "certificate": report["certificate"]}
            if "price_arc" in request:
                assert check_price_range(model, report, request["price_arc"], True) == 2
                examples[path.stem]["price_range"] = report["price_range"]
                proof = {"certificate": report["certificate"], "price_range": report["price_range"]}
                status, rejected = invoke(folder, model, price_arc=1, **proof)
                assert status == 1 and not rejected["verified"]
                status, rejected = invoke(folder, model, **proof)
                assert status == 2 and rejected["error"] == "invalid_model"
        assert examples["transport-google"]["cost"] == 150
        audit = check_detached_dimacs(folder, examples["price-review"])
        rejected_inputs = check_wire_rejections(folder)
        status, report = invoke(folder, json.loads((ROOT / "examples/negative-cycle.json").read_text())["problem"], max_cycles=0)
        assert status == 2 and report["error"] == "resource_limit"
        for invalid in [
            {"supply": [1], "arcs": []},
            {"supply": [0], "arcs": [{"from": 0, "to": 9, "lower": 0, "upper": 1, "cost": 1}]},
            {"supply": [0.5, -0.5], "arcs": []},
        ]:
            status, report = invoke(folder, invalid)
            assert status == 2 and report["error"] == "invalid_model"
        invalid_file = folder / "invalid-utf8.json"
        invalid_file.write_bytes(b"\xff")
        for path in [folder / "missing.json", folder, invalid_file]:
            status, report = invoke_file(path)
            assert status == 2 and report["error"] == "invalid_model"
    report = {
        "status": "passed", "oracle": f"NetworkX {nx.__version__} network_simplex",
        "seed": 20261207, "models": 180, "exhaustively_enumerated": 80,
        "optimal": optimal, "infeasible": infeasible, "examples": examples,
        "price_sensitivity": {
            "random_models": quotes, "exhaustive_intervals": enumerated_quotes,
            "network_simplex_endpoints": 2 * quotes, "strictly_cheaper_neighbors": checked_reroutes,
            "forged_price_proofs_rejected": quotes,
        },
        "detached_certificate_and_forgery_checks": True,
        "detached_dimacs_audit": audit,
        "wire_inputs_rejected": rejected_inputs,
        "missing_directory_and_invalid_utf8_are_structured_errors": True,
    }
    text = json.dumps(report, indent=2)
    (BUILD / "verification.json").write_text(text + "\n", encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()
