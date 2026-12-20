# The model

This page defines what territorial-dynamics computes. The library's tests check it against these definitions, and against the research model it comes from ([territorial-automaton](https://github.com/kylehtunis/territorial-automaton)).

## States

Each node is factionless, or held by one of F factions with a **strength** of Strong or Weak. A state is an integer in `[0, 1 + 2F)`:

- `0` is factionless.
- Faction `f` (counting from 0) is Strong at `1 + 2f` and Weak at `2 + 2f`.

This order is the **candidate order**, used wherever states are enumerated: probability vectors, counts, sampling. `TdState` builds and inspects states so you never need the integers.

The **magnitude** `m` of a state is 1 for Strong, θ for Weak, and 0 for factionless.

## Parameters

Every one is an argument to every call that uses it. None is stored between calls, so a host can change any of them at any time.

- **F >= 1**: the number of factions.
- **θ in [0, 1]**: how much a Weak hold counts. Research default 0.5.
- **κ per faction** (F numbers): the coupling of that faction's states to factionless neighbors. An empty array means 0.5 for every faction (the research default).
- **Relations R**: an F by F array, row-major, with `R[f][g]` at index `f * F + g`. An empty array means all 1. `R[f][g]` scales how a node of faction f feels a neighbor of faction g when f is not g. The diagonal is ignored (but must still be finite). It is directed: `R[f][g]` and `R[g][f]` may differ. Negative values are alliances (attraction).
- **Bias b**: one number per (node, faction), row-major, with `b[i][f]` at index `i * F + f`. Positive favors that faction at that node. An empty array means all zero.
- **Temperature T >= 0**, finite.
- **Update probability p in (0, 1]**, used only by `step`.

The functions take them in this order: `faction_count, theta, kappa, relations, bias, temperature`, then anything specific to the function.

## Graph

Directed and weighted, with an explicit node count N >= 1, so nodes with no edges at all are allowed. An edge `j -> i` with weight `w_ij >= 0` means node j influences node i's update. Weights are used as given (any normalization is the caller's). Self-loops and duplicate edges are rejected: to give two influences along one edge, add their weights. Within a node, in-edges keep the order they had in the input arrays (the **stored order**).

## Interaction energy

For a node whose candidate state is `s` and one neighbor in state `t`:

- Both factionless: 0.
- Exactly one factionless: `κ_f * m(other)`, where f is the faction of the one that is not factionless. It is the same whether the node is the claimant or the neighbor is.
- Same faction: `-m(s) * m(t)`.
- Different factions f (the node's) and g (the neighbor's): `+R[f][g] * m(s) * m(t)`.

## Local energy

The local energy of candidate `s` at node i is

```
E_i(s) = sum over in-neighbors j of  w_ij * interaction(s, state_j)  +  bias_energy(i, s)
```

where `bias_energy(i, s) = -b[i][f] * m(s)` if `s` belongs to faction f, and 0 for factionless.

### How it is evaluated

The library computes local energies in the following factored form. It is algebraically equal to the definition above, and it is what defines the floating-point results, including which states tie at T = 0. For node i, summing its in-edges in stored order:

- `S_g = sum of w_ij * m(state_j)` over in-neighbors j held by faction g, for each faction g.
- `Z = sum of w_ij` over factionless in-neighbors j.
- `A_f`, computed left to right: start from `-S_f`, add `R[f][g] * S_g` for each g other than f in increasing g, add `κ_f * Z`, subtract `b[i][f]`.
- `E_i(Strong f) = A_f`, `E_i(Weak f) = θ * A_f`, and `E_i(factionless) = sum of κ_g * S_g` in increasing g.

This costs O(in-degree + F²) per node instead of O(in-degree × (1 + 2F)).

## Update rule (heat bath)

For T > 0:

```
P_i(s) = exp(-(E_i(s) - min over s' of E_i(s')) / T)  /  (sum of the same over all candidates)
```

Subtracting the minimum before exponentiating keeps it stable.

For T = 0 exactly, `P_i` is uniform over the candidate states tied for the minimum energy, compared by exact equality of the values computed as above.

`TdModel.probabilities` returns `P_i` for one node, and `TdModel.probabilities_all` returns it for every node, each evaluated against the states as passed.

## Sweep

`TdModel.step` takes a visiting `order` (a permutation of the node indices) and two roll arrays indexed by node, `update_rolls` and `choice_rolls`, with values in [0, 1).

- Nodes are visited in `order`, and each update is applied at once, so later nodes see earlier changes.
- A visited node updates only if `update_rolls[i] < p`, so at p = 1 every node updates.
- If it updates, its new state is drawn from `P_i` (the same function `probabilities` uses) with `choice_rolls[i]`: walk the candidate order adding up the probabilities, and take the first state whose running total is strictly greater than the roll. If rounding leaves the total at or below the roll, take the last state with nonzero probability. A state of probability 0 is never picked.
- At T = 0 the tied states, in candidate order, are chosen by index `floor(choice_rolls[i] * count)`.
- The input array is never modified: `step` returns a new state array.

Both roll arrays are always required in full, even when p = 1, so a caller's random stream does not depend on p.

Because a node sees the states already updated earlier in the same sweep, `probabilities` describes a node given the states it is passed: exact for the first node visited, and for any node if you pass the states as they would stand at that point.

## Diagnostics

These do not drive the dynamics.

**Counts**: how many nodes are in each state, in candidate order.

**Total energy**:

```
sum over nodes i of [ 0.5 * sum over in-neighbors j of w_ij * interaction(state_i, state_j)  +  bias_energy(i, state_i) ]
```

The edge term is halved, so an undirected edge stored in both directions counts once; the bias term is counted once per node and is not halved. It is a true Hamiltonian (its Boltzmann distribution is stationary under the dynamics at T > 0) only when the weights are symmetric (`w_ij = w_ji`) and the relations are symmetric (`R[f][g] = R[g][f]`). Otherwise it is only a summary number.

**Order parameter** (F = 2 only): the mean over nodes of `+m(state)` for faction 0, `-m(state)` for faction 1, and 0 for factionless.

## What κ does

κ acts on both sides of a border between a faction and factionless land. A node of faction f with factionless neighbors carries `κ_f * m * Z`. A factionless node with neighbors of faction f carries `κ_f * S_f` in the factionless state.

- A positive κ penalizes contact between a faction and factionless land from both sides, so the two separate into clean regions. A faction node alone in factionless land tends to drop to factionless. A factionless node surrounded by one faction tends to join it, more so as κ grows.
- A negative κ rewards that contact, favoring mixed, interleaved borders. A faction node alone in factionless land holds on. Below κ = -1, a factionless node surrounded by one faction stays factionless rather than joining.

## Relation to the research model

With F = 2, all relations 1, κ the same for both factions, `b[.][0] = h` and `b[.][1] = -h`, and symmetric weights, this is exactly the research model: its 5 by 5 interaction matrix and its external field `-h * [1, θ, 0, -θ, -1]`, apart from the order in which states are enumerated. The research enumerates strong A, weak A, factionless, weak B, strong B, which does not extend to more factions; research faction A is faction 0 here, and B is faction 1.

The library drops three things from the research model: degree normalization (disabled in the research code), a built-in temperature schedule (temperature is a per-call input), and the global energy as the dynamics' driver. Total energy and the order parameter remain as diagnostics.

### Exactness against the research code

The factored form equals the research computation in exact arithmetic, but not bit for bit in general. There are four sources of difference:

- **Summation order.** The research adds each neighbor's contribution to every candidate in edge order. The library first groups neighbors by faction, then combines the groups. Floating-point addition is not associative.
- **Where products round.** The research multiplies each weight by a precomputed matrix entry such as `θ²` or `κθ`. The library forms `w * m`, then `θ * A_f` and `κ * Z`, rounding at different points.
- **The research's field term is float32.** Everything else in the research is float64, and the library is float64 throughout.
- **Minimum shift.** The research computes `E/T - min(E/T)`, and the library computes `(E - min E) / T`.

What this means:

- When every input is a short dyadic rational (weights, θ, κ, h and bias that are integers, halves, quarters and so on, say multiples of 1/64 of modest size), the energies agree bit for bit, so T = 0 ties are identical. Probabilities at T > 0 can still differ in the last bit.
- For T > 0 with other inputs, the differences are a few units in the last place of the energies, apart from the research's float32 field.
- For T = 0 with other inputs, a tie that is exact in real arithmetic can be broken by rounding, differently in the two codes. Neither is more correct. The library's own computed values define its ties. For dependable T = 0 ties, use dyadic weights and parameters.

The research code also samples slightly differently: it takes the first running total that is greater than or equal to the roll, and splits T = 0 ties with a search over evenly spaced edges. The two rules differ only when a roll lands exactly on a boundary. The library's rule never picks a state of probability 0.
