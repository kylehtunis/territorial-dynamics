class_name TdRolls
extends RefCounted
## Optional helper that draws everything one [method TdModel.step] needs from a
## caller's [RandomNumberGenerator]. The core never requires it.
##
## [method draw] always draws in this sequence:
## [br]1. The visiting order, by Fisher-Yates: start from
## [code][0, 1, ..., N - 1][/code], then for i from N - 1 down to 1, swap index i
## with index [code]rng.randi_range(0, i)[/code].
## [br]2. All update rolls, in node-index order.
## [br]3. All choice rolls, in node-index order.
## [br][br]
## Each roll is [code]rng.randi() / 4294967296.0[/code], which lies in [0, 1).
## Godot may change its generator between engine versions, so the same seed
## gives the same draws only on the same Godot version.

## A permutation of the node indices.
var order: PackedInt32Array = PackedInt32Array()
## One roll per node, in [0, 1).
var update_rolls: PackedFloat64Array = PackedFloat64Array()
## One roll per node, in [0, 1).
var choice_rolls: PackedFloat64Array = PackedFloat64Array()


## Draws the order and both roll arrays for [param node_count] nodes from
## [param rng]. On bad input pushes an error and returns a result whose arrays
## are empty.
static func draw(rng: RandomNumberGenerator, node_count: int) -> TdRolls:
	var result: TdRolls = TdRolls.new()
	if rng == null:
		push_error("TdRolls.draw: rng must not be null")
		return result
	if node_count < 1:
		push_error("TdRolls.draw: node_count must be at least 1, got %d" % node_count)
		return result

	var order: PackedInt32Array = PackedInt32Array()
	order.resize(node_count)
	for i: int in node_count:
		order[i] = i
	for i: int in range(node_count - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swap: int = order[i]
		order[i] = order[j]
		order[j] = swap

	result.order = order
	result.update_rolls = _draw_rolls(rng, node_count)
	result.choice_rolls = _draw_rolls(rng, node_count)
	return result


static func _draw_rolls(rng: RandomNumberGenerator, node_count: int) -> PackedFloat64Array:
	var rolls: PackedFloat64Array = PackedFloat64Array()
	rolls.resize(node_count)
	for i: int in node_count:
		rolls[i] = rng.randi() / 4294967296.0
	return rolls
