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
    result = subprocess.run(
        ["node", str(BUILD / "js/debug/build/cmd/main/main.js"), str(path)],
        cwd=ROOT, capture_output=True, text=True, encoding="utf-8", check=False,
    )
    return result.returncode, json.loads(result.stdout)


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


def enumerate_flows(problem):
    optimum = None
    for flow in product(*(range(arc["lower"], arc["upper"] + 1) for arc in problem["arcs"])):
        balance = [0] * len(problem["supply"])
        for amount, arc in zip(flow, problem["arcs"], strict=True):
            balance[arc["from"]] += amount
            balance[arc["to"]] -= amount
        if balance == problem["supply"]:
            cost = sum(amount * arc["cost"] for amount, arc in zip(flow, problem["arcs"], strict=True))
            optimum = cost if optimum is None else min(optimum, cost)
    return optimum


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
    BUILD.mkdir(exist_ok=True)
    subprocess.run(
        [os.environ.get("MOON_BIN", "moon"), "build", "--target", "js", "--deny-warn"],
        cwd=ROOT, check=True,
    )
    generator = random.Random(20261207)
    optimal = infeasible = 0
    examples = {}
    with TemporaryDirectory(dir=BUILD) as temporary:
        folder = Path(temporary)
        for index in range(180):
            model = random_model(generator, tiny=index < 80)
            expected = reference(model)
            if index < 80:
                assert expected == enumerate_flows(model)
            status, report = invoke(folder, model)
            assert status == 0 and report["verified"], (model, report)
            assert check_certificate(model, report["certificate"]) == expected, (model, report, expected)
            status, detached = invoke(folder, model, certificate=report["certificate"])
            assert status == 0 and detached["verified"]
            if expected is None:
                infeasible += 1
            else:
                optimal += 1
                forged = dict(report["certificate"], cost=str(expected + 1))
                status, rejected = invoke(folder, model, certificate=forged)
                assert status == 1 and not rejected["verified"]
        for path in sorted((ROOT / "examples").glob("*.json")):
            model = json.loads(path.read_text(encoding="utf-8"))["problem"]
            status, report = invoke(folder, model)
            assert status == 0 and report["verified"]
            value = check_certificate(model, report["certificate"])
            assert value == reference(model)
            examples[path.stem] = {"cost": value, "certificate": report["certificate"]}
        assert examples["transport-google"]["cost"] == 150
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
            result = subprocess.run(
                ["node", str(BUILD / "js/debug/build/cmd/main/main.js"), str(path)],
                cwd=ROOT, capture_output=True, text=True, encoding="utf-8", check=False,
            )
            assert result.returncode == 2
            assert json.loads(result.stdout)["error"] == "invalid_model"
    report = {
        "status": "passed", "oracle": f"NetworkX {nx.__version__} network_simplex",
        "seed": 20261207, "models": 180, "exhaustively_enumerated": 80,
        "optimal": optimal, "infeasible": infeasible, "examples": examples,
        "detached_certificate_and_forgery_checks": True,
        "missing_directory_and_invalid_utf8_are_structured_errors": True,
    }
    text = json.dumps(report, indent=2)
    (BUILD / "verification.json").write_text(text + "\n", encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()
