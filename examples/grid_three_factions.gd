extends SceneTree
## A 12 by 12 grid with three factions seeded in three corners.
##
## Run from the repository root:
##     godot --headless --path . --script res://examples/grid_three_factions.gd
##
## Prints the grid every few sweeps: "." is factionless, a faction's Strong
## hold is its upper-case letter and its Weak hold the lower-case one.

const SIDE: int = 12
const FACTIONS: int = 3
const SWEEPS: int = 30
const PRINT_EVERY: int = 5
const SEED: int = 7

# Model parameters (the research defaults, except a cooler temperature).
const THETA: float = 0.5
const TEMPERATURE: float = 0.4
const UPDATE_PROBABILITY: float = 1.0


func _init() -> void:
	var graph: TdGraph = _grid_graph(SIDE)
	var states: PackedInt32Array = _seeded_states()
	var kappa: PackedFloat64Array = PackedFloat64Array()  # 0.5 for every faction
	var relations: PackedFloat64Array = PackedFloat64Array()  # all 1: uniform repulsion
	var bias: PackedFloat64Array = PackedFloat64Array()  # none
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED

	print("territorial-dynamics %s: %d by %d grid, %d factions" % [TdModel.VERSION, SIDE, SIDE, FACTIONS])
	_print_grid(0, states)
	for sweep: int in range(1, SWEEPS + 1):
		var rolls: TdRolls = TdRolls.draw(rng, graph.get_node_count())
		states = TdModel.step(
			graph, states, FACTIONS, THETA, kappa, relations, bias, TEMPERATURE,
			UPDATE_PROBABILITY, rolls.order, rolls.update_rolls, rolls.choice_rolls,
		)
		if sweep % PRINT_EVERY == 0:
			_print_grid(sweep, states)
	quit()


# 4-neighbor grid, every edge in both directions with weight 1.
func _grid_graph(side: int) -> TdGraph:
	var sources: PackedInt32Array = PackedInt32Array()
	var targets: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat64Array = PackedFloat64Array()
	for row: int in side:
		for col: int in side:
			var i: int = row * side + col
			if col + 1 < side:
				_add_both_ways(sources, targets, weights, i, i + 1)
			if row + 1 < side:
				_add_both_ways(sources, targets, weights, i, i + side)
	return TdGraph.build(side * side, sources, targets, weights)


func _add_both_ways(
	sources: PackedInt32Array, targets: PackedInt32Array, weights: PackedFloat64Array, a: int, b: int
) -> void:
	sources.append(a)
	targets.append(b)
	weights.append(1.0)
	sources.append(b)
	targets.append(a)
	weights.append(1.0)


# Each faction holds a 3 by 3 block, Strong, in its own corner.
func _seeded_states() -> PackedInt32Array:
	var states: PackedInt32Array = PackedInt32Array()
	states.resize(SIDE * SIDE)
	states.fill(TdState.FACTIONLESS)
	var corners: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, SIDE - 3), Vector2i(SIDE - 3, 0)]
	for f: int in FACTIONS:
		var corner: Vector2i = corners[f]
		for dr: int in 3:
			for dc: int in 3:
				states[(corner.x + dr) * SIDE + corner.y + dc] = TdState.make(FACTIONS, f, true)
	return states


func _print_grid(sweep: int, states: PackedInt32Array) -> void:
	var letters: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	print("\nafter sweep %d:" % sweep)
	for row: int in SIDE:
		var line: String = ""
		for col: int in SIDE:
			var s: int = states[row * SIDE + col]
			var f: int = TdState.faction_of(FACTIONS, s)
			if f < 0:
				line += "."
			elif TdState.is_strong(FACTIONS, s):
				line += letters[f]
			else:
				line += letters[f].to_lower()
		print(line)
	var counts: PackedInt32Array = TdDiagnostics.counts(states, FACTIONS)
	print("counts (factionless, then Strong and Weak per faction): ", counts)
