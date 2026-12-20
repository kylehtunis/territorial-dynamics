# territorial-dynamics

A GDScript library that simulates territorial control on a graph: regions held by factions, holds that are firm or loose, and borders that move over time. You give it a directed weighted graph, the state of every node, a few parameters and pre-drawn random numbers. It gives back the next state, or the exact odds of each node's next state.

It is small, strictly typed, deterministic and dependency-free. It owns no random number generator, no clock and no data about what your nodes mean: what a node is, what a faction is called, how fast time passes and what pushes a border all stay in your project.

The model comes from [territorial-automaton](https://github.com/kylehtunis/territorial-automaton) by Kyle Tunis, a two-faction research model built on a heat-bath update rule from statistical physics. This library ports it to Godot and generalizes it to any number of factions, directed weights, per-faction couplings, a relations matrix and per-node bias. With two factions and the research's settings it reproduces the research model (the tests check this against fixtures generated from the research code).

## Install

Copy `addons/territorial_dynamics` into your project's `addons/` folder. There is no plugin to enable and no autoload. Open the project in the editor once (or run `godot --headless --import`) so Godot registers the class names.

Every public class starts with `Td`, so it cannot collide with your own names:

| Class | What it is |
| --- | --- |
| `TdGraph` | A directed weighted graph, built once from an edge list. |
| `TdState` | Helpers to make and inspect node states. |
| `TdModel` | The dynamics: `probabilities`, `probabilities_all` and `step`. Also holds `VERSION`. |
| `TdDiagnostics` | `counts`, `total_energy` and `order_parameter`. |
| `TdRolls` | Optional: draws a sweep's order and rolls from your `RandomNumberGenerator`. |

## Usage

```gdscript
# A path 0 - 1 - 2, every edge in both directions with weight 1.
var graph: TdGraph = TdGraph.build(3, PackedInt32Array([0, 1, 1, 2]),
	PackedInt32Array([1, 0, 2, 1]), PackedFloat64Array([1.0, 1.0, 1.0, 1.0]))
var factions: int = 2
var states: PackedInt32Array = PackedInt32Array([
	TdState.make(factions, 0, true), TdState.FACTIONLESS, TdState.make(factions, 1, true)])
var kappa: PackedFloat64Array = PackedFloat64Array()  # empty: 0.5 for every faction
var relations: PackedFloat64Array = PackedFloat64Array()  # empty: all 1, uniform repulsion
var bias: PackedFloat64Array = PackedFloat64Array()  # empty: no bias
var theta: float = 0.5
var temperature: float = 0.5

# The odds of node 1's next state, in candidate order.
var odds: PackedFloat64Array = TdModel.probabilities(
	graph, states, factions, theta, kappa, relations, bias, temperature, 1)

# One sweep, drawing its random numbers from your own seeded generator.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
rng.seed = 42
var rolls: TdRolls = TdRolls.draw(rng, graph.get_node_count())
states = TdModel.step(graph, states, factions, theta, kappa, relations, bias, temperature,
	1.0, rolls.order, rolls.update_rolls, rolls.choice_rolls)
```

A longer example, a 12 by 12 grid with three factions, is in [`examples/grid_three_factions.gd`](examples/grid_three_factions.gd). Run it with `godot --headless --path . --script res://examples/grid_three_factions.gd`.

## The model in brief

The full math is in [docs/model.md](docs/model.md).

**States.** With F factions, each node is factionless or held by one faction, Strong or Weak. A state is an integer in `[0, 1 + 2F)`: 0 is factionless, faction `f` is Strong at `1 + 2f` and Weak at `2 + 2f`. This is the candidate order every probability vector and count uses. Use `TdState` rather than the integers.

**Parameters.** Every function takes them as arguments, always in this order, and keeps nothing between calls, so you can change any of them at any time.

| Parameter | Meaning | Research default |
| --- | --- | --- |
| `faction_count` (F) | The number of factions, at least 1. | 2 |
| `theta` (θ) | How much a Weak hold counts, in [0, 1]. | 0.5 |
| `kappa` (κ) | Per faction: coupling to factionless neighbors. Empty means 0.5 each. | 0.5 |
| `relations` (R) | F by F, row-major. `R[f][g]` scales how a node of faction f feels a neighbor of faction g. Directed; negative values are alliances. Empty means all 1. | all 1 |
| `bias` (b) | Per node and faction, row-major. Positive favors that faction at that node. Empty means all 0. | 0 |
| `temperature` (T) | Noise. 0 is a defined, noise-free case. | 1 |
| `update_probability` (p) | `step` only: the chance a visited node updates, in (0, 1]. | 1 |

**Energy.** A node's candidate state has a local energy from its in-neighbors (same faction lowers it, other factions raise it by `R`, factionless contact costs κ) and from its bias. Lower energy is more likely.

**Update.** At T > 0 each candidate's probability is proportional to `exp(-energy / T)` (the heat bath). At T = 0 the node picks uniformly among the states tied for the lowest energy. `step` visits nodes in the order you give, updates each in place so later nodes see earlier changes, and returns a new array.

**What κ does.** κ is not a simple expansion knob. It acts on both sides of a border between a faction and unclaimed land:

- Positive κ makes contact between a faction and factionless land costly from both sides, so they separate into clean regions. A lone faction node in unclaimed land tends to give up its claim, and an unclaimed node surrounded by one faction tends to join it, more so as κ grows.
- Negative κ makes that contact rewarding, which favors mixed, interleaved borders. A lone faction node in unclaimed land holds on. Below κ = -1, an unclaimed node surrounded by one faction prefers to stay unclaimed.

**Energy comparisons.** `TdDiagnostics.total_energy` is a true Hamiltonian (its Boltzmann distribution is stationary under the dynamics) only when the weights and the relations are both symmetric. With asymmetric ones it is just a summary number.

## Random numbers and determinism

The library never calls a global random function. `step` takes a visiting order and two roll arrays (one roll per node each, in [0, 1)), so your seeded streams stay in your hands and a run replays exactly. Both roll arrays are always required in full, so the number of rolls you draw does not depend on the update probability. `TdRolls.draw` is a convenience that fills them from a `RandomNumberGenerator` in a documented sequence; Godot may change its generator between engine versions, so the same seed gives the same draws only on the same Godot version.

Same inputs always give the same outputs on the same platform. At T = 0, which states tie is decided by the library's own floating-point values. For dependable ties, use short dyadic weights and parameters (multiples of 1/64 of modest size, such as 0.25 or 1.5); otherwise which states tie can depend on rounding.

## Errors

Every public function validates its inputs. On bad input it calls `push_error` with a message naming the argument and returns a defined failure value: `null` from `TdGraph.build`, an empty array from the array functions, `NAN` from `total_energy` and `order_parameter`, and `-1` or `false` from the `TdState` helpers. It never continues with a partial result.

## Performance

`probabilities_all` and `step` cost O(in-degree + F²) per node. A full `step` over 2,000 nodes with 6 in-edges each and 4 factions takes about 5.5 ms in a release export and about 8 ms in the debug editor binary, on an Apple Silicon laptop. Run [`benchmarks/bench_step.gd`](benchmarks/bench_step.gd) to measure your own machine. For an odds overlay, call `probabilities_all` once rather than `probabilities` per node: each call validates its inputs in O(N).

## Development

Pinned versions:

- Godot 4.7.2 (stable)
- gdUnit4 6.2.3, vendored at `addons/gdUnit4` (tests only, never inside the library folder)

Import once after cloning, then run the tests headless:

```bash
godot --headless --path . --import
```

```bash
GODOT_BIN=$(which godot) ./addons/gdUnit4/runtest.sh --headless --ignoreHeadlessMode -a res://tests
```

The golden fixtures in `tests/fixtures/research_fixtures.json` come from the research model, pinned to commit `f28633696ec3b5d6acf2a2d39afbbc4ccd02c337`. Tests never run Python. To audit or regenerate the fixtures, use a checkout of the research repo at that commit and its dependencies (numpy, scipy, numba, tqdm):

```bash
python3 tools/generate_fixtures.py --research /path/to/territorial-automaton
```

Repository layout: the library is `addons/territorial_dynamics`; everything else (tests, fixtures, the fixture generator, docs, examples, the benchmark) is for development and is left out of release archives by `.gitattributes`.

## License

MIT. See [LICENSE](LICENSE).
