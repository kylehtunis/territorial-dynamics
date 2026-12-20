#!/usr/bin/env python3
"""Generate the golden fixtures for territorial-dynamics from the research model.

The research model (territorial-automaton) has no function that returns a
probability vector: its compiled `_update_node` computes the local energies and
probabilities and samples inside one function. So this script:

1. Builds a research `TerritorialAutomaton` for each case and takes its
   `interaction_matrix` and `h_weights`, so the couplings come from the
   research code itself.
2. Uses `research_probabilities` below, a copy of the energy and probability
   lines of `_update_node`, which returns the probability vector in research
   order (uniform over the tied states at T = 0).
3. Proves the copy faithful: it replays a sweep with the copy and the research's
   own sampling rule, in research order, and asserts that the final states equal
   those of the research's compiled `_step` given the same inputs.
4. Only then replays the sweep for the fixture: node by node in the case's
   order, permuting each vector into the library's candidate order and sampling
   with the library's rule.

It also keeps every choice roll at least 1e-9 away from every sampling
boundary, so that last-bit differences between Python and Godot cannot change a
sampled state. If a case fails that check, change the case's seed.

This is the only Python in the repository. Tests never run it; they read the
JSON it writes. Run it from the repository root with the research model's
dependencies (numpy, scipy, numba, tqdm) installed:

    python3 tools/generate_fixtures.py --research /path/to/territorial-automaton
"""

import argparse
import json
import math
import subprocess
import sys
from pathlib import Path

import numpy as np
from scipy.sparse import csr_matrix

RESEARCH_REPO = "https://github.com/kylehtunis/territorial-automaton"
RESEARCH_COMMIT = "f28633696ec3b5d6acf2a2d39afbbc4ccd02c337"
DEFAULT_OUT = Path(__file__).resolve().parent.parent / "tests" / "fixtures" / "research_fixtures.json"

# Research states: strong A, weak A, factionless, weak B, strong B (0..4).
# Library states: factionless 0, then faction f Strong at 1 + 2f, Weak at 2 + 2f.
# Research faction A is library faction 0, research B is library faction 1.
RESEARCH_TO_LIBRARY = [1, 2, 0, 4, 3]
LIBRARY_TO_RESEARCH = [2, 0, 1, 4, 3]
N_STATES = 5
BOUNDARY_MARGIN = 1e-9
TIE_MARGIN = 1e-9

# Short dyadic rationals, so the research's float32 field is exact and the
# energies of both codes agree bit for bit.
VARIED_WEIGHTS = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
IRREGULAR_WEIGHTS = [0.3125, 0.6875, 1.1875, 0.5625, 1.4375, 0.8125]


# ---------------------------------------------------------------------------
# Graphs. Each returns a dense, symmetric weight matrix.


def grid(rows, cols):
    n = rows * cols
    w = np.zeros((n, n))
    for r in range(rows):
        for c in range(cols):
            i = r * cols + c
            if c + 1 < cols:
                w[i, i + 1] = w[i + 1, i] = 1.0
            if r + 1 < rows:
                w[i, i + cols] = w[i + cols, i] = 1.0
    return w


def ring(n):
    w = np.zeros((n, n))
    for i in range(n):
        j = (i + 1) % n
        w[i, j] = w[j, i] = 1.0
    return w


def hub(leaves):
    """A hub (node 0) joined to every leaf, plus a chain through the leaves."""
    n = leaves + 1
    w = np.zeros((n, n))
    for leaf in range(1, n):
        w[0, leaf] = w[leaf, 0] = 1.0
    for leaf in range(1, n - 1, 2):
        w[leaf, leaf + 1] = w[leaf + 1, leaf] = 1.0
    return w


def with_isolated_node(w):
    """Adds one node with no edges at all, as the last node."""
    n = w.shape[0]
    out = np.zeros((n + 1, n + 1))
    out[:n, :n] = w
    return out


def reweight(w, choices, seed):
    """Replaces every edge weight with a symmetric choice from `choices`."""
    rng = np.random.default_rng(seed)
    out = np.zeros_like(w)
    n = w.shape[0]
    for i in range(n):
        for j in range(i + 1, n):
            if w[i, j] != 0.0:
                out[i, j] = out[j, i] = float(rng.choice(choices))
    return out


# ---------------------------------------------------------------------------
# The research computation.


def research_probabilities(node, states, adj_indptr, adj_indices, adj_data, interaction_matrix, h_weights, T):
    """The energy and probability lines of the research `_update_node`, copied.

    Returns (probabilities, local_energy) in research order. At T = 0 the
    probabilities are uniform over the states tied for the minimum energy.
    """
    alpha = 0.0
    local_energy = np.zeros(N_STATES, dtype=np.float64)
    neighbors_start = adj_indptr[node]
    neighbors_end = adj_indptr[node + 1]
    sum_weights = max(np.sum(adj_data[neighbors_start:neighbors_end]), 1e-10)
    for s in range(N_STATES):
        for i in range(neighbors_start, neighbors_end):
            weight = adj_data[i]
            local_energy[s] += weight * interaction_matrix[s, states[adj_indices[i]]]
    local_energy = local_energy * (1 / sum_weights) ** alpha + h_weights
    if T == 0:
        min_energy = np.min(local_energy)
        tied = np.where(local_energy == min_energy)[0]
        probabilities = np.zeros(N_STATES, dtype=np.float64)
        probabilities[tied] = 1.0 / len(tied)
        return probabilities, local_energy
    adjusted_energy = (local_energy / T) - np.min(local_energy / T)
    boltz = np.exp(-adjusted_energy)
    return boltz / np.sum(boltz), local_energy


def research_sample(probabilities, local_energy, T, roll):
    """The research's own sampling rule, in research order."""
    if T == 0:
        min_energy = np.min(local_energy)
        tied = np.where(local_energy == min_energy)[0]
        if len(tied) == 1:
            return tied[0]
        return tied[min(np.searchsorted(np.linspace(0, 1, len(tied) + 1)[1:], roll), len(tied) - 1)]
    return min(np.searchsorted(np.cumsum(probabilities), roll), N_STATES - 1)


def library_sample(probabilities, T, roll):
    """The library's sampling rule, on a vector in library candidate order."""
    if T == 0:
        tied = [s for s, p in enumerate(probabilities) if p > 0.0]
        return tied[min(math.floor(roll * len(tied)), len(tied) - 1)]
    running = 0.0
    last_positive = 0
    for s, p in enumerate(probabilities):
        if p > 0.0:
            last_positive = s
            running += p
            if running > roll:
                return s
    return last_positive


# ---------------------------------------------------------------------------
# Cases.


def make_cases():
    """Every fixture case. All use two factions, relations all 1, p = 1."""
    grid4 = grid(4, 4)
    return [
        dict(name="grid_unit_weights", weights=grid4, theta=0.5, kappa=0.5, h=0.0, T=1.0, seed=101,
             explicit_kappa=False, explicit_bias=False),
        dict(name="grid_varied_weights", weights=reweight(grid(4, 5), VARIED_WEIGHTS, 7),
             theta=0.25, kappa=-0.25, h=0.25, T=0.7, seed=102),
        dict(name="ring_varied_weights", weights=reweight(ring(12), VARIED_WEIGHTS, 8),
             theta=0.75, kappa=1.5, h=-0.5, T=2.3, seed=103),
        dict(name="hub", weights=hub(9), theta=0.5, kappa=0.75, h=0.125, T=0.45, seed=104),
        dict(name="isolated_node", weights=with_isolated_node(reweight(ring(8), VARIED_WEIGHTS, 9)),
             theta=0.5, kappa=0.5, h=0.5, T=1.1, seed=105),
        dict(name="theta_zero", weights=grid4, theta=0.0, kappa=0.25, h=0.25, T=0.9, seed=106),
        dict(name="theta_one_negative_kappa", weights=reweight(grid4, VARIED_WEIGHTS, 10),
             theta=1.0, kappa=-1.5, h=0.0, T=0.6, seed=107),
        dict(name="hot", weights=reweight(hub(7), VARIED_WEIGHTS, 11),
             theta=0.5, kappa=0.5, h=-0.25, T=7.5, seed=108),
        dict(name="cold", weights=grid4, theta=0.5, kappa=0.5, h=0.125, T=0.05, seed=109),
        # Integer energies (theta = 1, kappa = 1, unit weights, no field): exact ties.
        dict(name="zero_temperature_ties", weights=grid4, theta=1.0, kappa=1.0, h=0.0, T=0.0, seed=110,
             expect_ties=True),
        # Irregular weights and a field: no ties within the margin at any update.
        dict(name="zero_temperature_no_ties", weights=reweight(ring(10), IRREGULAR_WEIGHTS, 12),
             theta=0.75, kappa=0.375, h=0.15625, T=0.0, seed=111, expect_ties=False),
    ]


def check_research_commit(research_path):
    head = subprocess.run(
        ["git", "-C", str(research_path), "rev-parse", "HEAD"],
        check=True, capture_output=True, text=True,
    ).stdout.strip()
    if head != RESEARCH_COMMIT:
        sys.exit(f"research repo is at {head}, expected the pinned commit {RESEARCH_COMMIT}")


def build_case(ta, case):
    name = case["name"]
    rng = np.random.default_rng(case["seed"])
    adj = csr_matrix(case["weights"])
    adj.sort_indices()
    n = case["weights"].shape[0]
    theta, kappa, h, T = case["theta"], case["kappa"], case["h"], case["T"]

    research_initial = rng.integers(0, N_STATES, size=n).astype(np.int8)
    order = rng.permutation(n).astype(np.int64)
    update_rolls = rng.integers(0, 2**32, size=n) / 2.0**32
    choice_rolls = rng.integers(0, 2**32, size=n) / 2.0**32

    params = ta.TA_Params(adj, initial_state=research_initial.copy(), T=T, h=h, theta=theta, kappa=kappa,
                          seed=case["seed"])
    model = ta.TerritorialAutomaton(params)
    interaction_matrix = model.interaction_matrix
    h_weights = model.h_weights
    indptr, indices, data = adj.indptr, adj.indices, adj.data

    # 1. Prove the copy faithful against the compiled research sweep.
    compiled = research_initial.copy()
    ta._step(order, compiled, indptr, indices, data, interaction_matrix, h_weights, T, choice_rolls)
    replayed = research_initial.copy()
    for node in order:
        p, energy = research_probabilities(node, replayed, indptr, indices, data, interaction_matrix, h_weights, T)
        replayed[node] = research_sample(p, energy, T, choice_rolls[node])
    if not np.array_equal(compiled, replayed):
        sys.exit(f"{name}: the copied update does not reproduce the research _step; change the seed")

    # 2. Replay the sweep in library order with the library's sampling rule.
    states = research_initial.copy()  # kept in research encoding for the copy
    updates = []
    saw_tie = False
    for node in order:
        p, energy = research_probabilities(node, states, indptr, indices, data, interaction_matrix, h_weights, T)
        library_p = [float(p[LIBRARY_TO_RESEARCH[s]]) for s in range(N_STATES)]
        roll = float(choice_rolls[node])
        if T == 0:
            count = sum(1 for q in library_p if q > 0.0)
            saw_tie = saw_tie or count > 1
            for k in range(count + 1):
                if abs(roll - k / count) < BOUNDARY_MARGIN:
                    sys.exit(f"{name}: choice roll of node {node} is within {BOUNDARY_MARGIN} of a tie boundary; "
                             "change the seed")
            if case.get("expect_ties") is False:
                ordered = np.sort(energy)
                if ordered[1] - ordered[0] <= TIE_MARGIN:
                    sys.exit(f"{name}: node {node} has a near tie ({ordered[0]} vs {ordered[1]}); "
                             "change the case")
        else:
            running = 0.0
            for q in library_p:
                running += q
                if abs(roll - running) < BOUNDARY_MARGIN:
                    sys.exit(f"{name}: choice roll of node {node} is within {BOUNDARY_MARGIN} of a running total; "
                             "change the seed")
        new_library_state = library_sample(library_p, T, roll)
        states[node] = LIBRARY_TO_RESEARCH[new_library_state]
        updates.append(dict(node=int(node), probabilities=library_p, new_state=int(new_library_state)))
    if case.get("expect_ties") and not saw_tie:
        sys.exit(f"{name}: expected at least one update with tied states")

    final_research = states
    total_energy = float(ta._compute_total_energy(
        np.arange(n), final_research, indptr, indices, data, interaction_matrix, h_weights))

    # The library's directed edge list: for target i, its in-edges in CSR order.
    sources, targets, weights = [], [], []
    for i in range(n):
        for k in range(indptr[i], indptr[i + 1]):
            sources.append(int(indices[k]))
            targets.append(i)
            weights.append(float(data[k]))

    initial_library = [RESEARCH_TO_LIBRARY[s] for s in research_initial]
    final_library = [RESEARCH_TO_LIBRARY[s] for s in final_research]
    counts = [0] * N_STATES
    for s in final_library:
        counts[s] += 1

    explicit_kappa = case.get("explicit_kappa", True)
    explicit_bias = case.get("explicit_bias", True)
    if not explicit_kappa and kappa != 0.5:
        sys.exit(f"{name}: an empty kappa means 0.5")
    if not explicit_bias and h != 0.0:
        sys.exit(f"{name}: an empty bias means 0")
    return dict(
        name=name,
        node_count=n,
        sources=sources,
        targets=targets,
        weights=weights,
        faction_count=2,
        theta=theta,
        kappa=[kappa, kappa] if explicit_kappa else [],
        relations=[],
        bias=[v for _ in range(n) for v in (h, -h)] if explicit_bias else [],
        temperature=T,
        update_probability=1.0,
        initial_states=initial_library,
        order=[int(i) for i in order],
        update_rolls=[float(r) for r in update_rolls],
        choice_rolls=[float(r) for r in choice_rolls],
        updates=updates,
        final_states=final_library,
        counts=counts,
        total_energy=total_energy,
    )


def main():
    parser = argparse.ArgumentParser(description=(__doc__ or "").split("\n")[0])
    parser.add_argument("--research", required=True, type=Path,
                        help="path to a checkout of territorial-automaton at the pinned commit")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="where to write the JSON fixtures")
    args = parser.parse_args()

    research_path = args.research.resolve()
    check_research_commit(research_path)
    sys.path.insert(0, str(research_path))
    import territorial_automaton as ta  # type: ignore[import-not-found]  # found through the path above

    cases = make_cases()
    built = []
    for index, case in enumerate(cases, start=1):
        print(f"[{index}/{len(cases)}] {case['name']}", file=sys.stderr)
        built.append(build_case(ta, case))

    fixtures = dict(
        description="Golden fixtures from the research model, two factions. Generated by "
                    "tools/generate_fixtures.py; do not edit by hand.",
        research_repo=RESEARCH_REPO,
        research_commit=RESEARCH_COMMIT,
        state_mapping="research strong A, weak A, factionless, weak B, strong B -> library 1, 2, 0, 4, 3",
        cases=built,
    )
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(fixtures, indent=1) + "\n")
    print(f"wrote {len(built)} cases to {args.out}", file=sys.stderr)


if __name__ == "__main__":
    main()
