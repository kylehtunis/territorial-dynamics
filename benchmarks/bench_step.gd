extends SceneTree
## Reports how long one full TdModel.step takes on 2,000 nodes with 6 in-edges
## each and 4 factions. Not a pass/fail test.
##
## Run from the repository root:
##     godot --headless --path . --script res://benchmarks/bench_step.gd
##
## The target is a few milliseconds per sweep in a release build. A debug
## editor binary (the usual `godot` on PATH) runs GDScript slower than an
## exported release build, so treat its numbers as an upper bound.

const NODE_COUNT: int = 2000
const IN_DEGREE: int = 6
const FACTIONS: int = 4
const SWEEPS: int = 50
const SEED: int = 12345


func _init() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var graph: TdGraph = _random_graph(rng)
	var states: PackedInt32Array = PackedInt32Array()
	states.resize(NODE_COUNT)
	for i: int in NODE_COUNT:
		states[i] = rng.randi_range(0, 2 * FACTIONS)
	var kappa: PackedFloat64Array = PackedFloat64Array([0.5, 0.25, 0.75, -0.25])
	var relations: PackedFloat64Array = PackedFloat64Array()
	relations.resize(FACTIONS * FACTIONS)
	for k: int in relations.size():
		relations[k] = rng.randf_range(-1.0, 2.0)
	var bias: PackedFloat64Array = PackedFloat64Array()
	bias.resize(NODE_COUNT * FACTIONS)
	for k: int in bias.size():
		bias[k] = rng.randf_range(-0.5, 0.5)

	var rolls: Array[TdRolls] = []
	for sweep: int in SWEEPS:
		rolls.append(TdRolls.draw(rng, NODE_COUNT))

	print("TdModel.step: %d nodes, %d in-edges each, %d factions, %d sweeps (%s build)" % [
		NODE_COUNT, IN_DEGREE, FACTIONS, SWEEPS, "debug" if OS.is_debug_build() else "release",
	])
	var times: PackedFloat64Array = PackedFloat64Array()
	for sweep: int in SWEEPS:
		var r: TdRolls = rolls[sweep]
		var start: int = Time.get_ticks_usec()
		states = TdModel.step(
			graph, states, FACTIONS, 0.5, kappa, relations, bias, 0.8,
			1.0, r.order, r.update_rolls, r.choice_rolls,
		)
		times.append((Time.get_ticks_usec() - start) / 1000.0)
		if (sweep + 1) % 10 == 0:
			print("  %d/%d sweeps" % [sweep + 1, SWEEPS])
	times.sort()
	print("  median %.2f ms, min %.2f ms, max %.2f ms per sweep" % [
		times[times.size() / 2], times[0], times[times.size() - 1],
	])

	var all_start: int = Time.get_ticks_usec()
	TdModel.probabilities_all(graph, states, FACTIONS, 0.5, kappa, relations, bias, 0.8)
	print("TdModel.probabilities_all: %.2f ms" % ((Time.get_ticks_usec() - all_start) / 1000.0))
	quit()


# Each node gets IN_DEGREE distinct random sources other than itself.
func _random_graph(rng: RandomNumberGenerator) -> TdGraph:
	var sources: PackedInt32Array = PackedInt32Array()
	var targets: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat64Array = PackedFloat64Array()
	for i: int in NODE_COUNT:
		var picked: Dictionary[int, bool] = {}
		while picked.size() < IN_DEGREE:
			var j: int = rng.randi_range(0, NODE_COUNT - 1)
			if j != i and not picked.has(j):
				picked[j] = true
				sources.append(j)
				targets.append(i)
				weights.append(rng.randf_range(0.1, 2.0))
	return TdGraph.build(NODE_COUNT, sources, targets, weights)
