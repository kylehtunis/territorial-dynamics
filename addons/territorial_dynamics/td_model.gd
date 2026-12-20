class_name TdModel
extends RefCounted
## The territorial dynamics: heat-bath update probabilities and the sequential
## sweep.
##
## Every function takes the model parameters as arguments, always in the same
## order ([code]faction_count, theta, kappa, relations, bias, temperature[/code]),
## and validates them on every call. Nothing is stored between calls.
## [br][br]
## Array layouts: [code]kappa[/code] is F long; [code]relations[/code] is F * F,
## row-major ([code]R[f][g][/code] at [code]f * F + g[/code]); [code]bias[/code]
## is N * F, row-major ([code]b[i][f][/code] at [code]i * F + f[/code]). Each may
## be empty, meaning its default: kappa 0.5 for every faction, relations all 1,
## bias all 0.
## [br][br]
## On bad input a function pushes an error naming the argument and returns an
## empty array.

## The library version (semantic versioning).
const VERSION: String = "0.1.0"

## The research default for kappa, used for every faction when kappa is empty.
const DEFAULT_KAPPA: float = 0.5

const _Checks = preload("td_checks.gd")


## The probability of each candidate state for [param node]'s next state,
## given [param states] as passed. Length [code]1 + 2F[/code], in candidate
## order (see [TdState]), summing to 1.
## [br][br]
## In a sweep, a node sees the states already updated earlier in the same
## sweep, so this describes a node given the states it is passed: exact for the
## first node visited, and for any node if you pass the states as they would
## stand at that point.
static func probabilities(
	graph: TdGraph,
	states: PackedInt32Array,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
	temperature: float,
	node: int,
) -> PackedFloat64Array:
	var where: String = "TdModel.probabilities"
	if not _check_common(where, graph, states, faction_count, theta, kappa, relations, bias, temperature):
		return PackedFloat64Array()
	if not _Checks.node(where, node, graph.get_node_count()):
		return PackedFloat64Array()
	var evaluator: _Evaluator = _Evaluator.new(
		graph, faction_count, theta, kappa, relations, bias, temperature
	)
	evaluator.evaluate(node, states)
	return evaluator.probs.duplicate()


## The probability vectors of every node at once, each evaluated against
## [param states] as passed (no sequential updates). Flat and row-major: length
## [code]N * (1 + 2F)[/code], with node i's vector starting at
## [code]i * (1 + 2F)[/code].
## [br][br]
## Use this rather than calling [method probabilities] per node: every call
## validates its inputs in O(N).
static func probabilities_all(
	graph: TdGraph,
	states: PackedInt32Array,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
	temperature: float,
) -> PackedFloat64Array:
	var where: String = "TdModel.probabilities_all"
	if not _check_common(where, graph, states, faction_count, theta, kappa, relations, bias, temperature):
		return PackedFloat64Array()
	var evaluator: _Evaluator = _Evaluator.new(
		graph, faction_count, theta, kappa, relations, bias, temperature
	)
	var node_count: int = graph.get_node_count()
	var width: int = evaluator.candidate_count
	var result: PackedFloat64Array = PackedFloat64Array()
	result.resize(node_count * width)
	var probs: PackedFloat64Array = evaluator.probs
	for i: int in node_count:
		evaluator.evaluate(i, states)
		var base: int = i * width
		for s: int in width:
			result[base + s] = probs[s]
	return result


## One sequential sweep. Nodes are visited in [param order] (a permutation of
## the node indices) and each update is applied at once, so later nodes see
## earlier changes. Node i updates only if
## [code]update_rolls[i] < update_probability[/code]; its new state is drawn
## from [method probabilities] with [code]choice_rolls[i][/code]. Both roll
## arrays are indexed by node, hold values in [0, 1), and are always required in
## full, so the number of rolls a caller draws does not depend on
## [param update_probability].
## [br][br]
## Sampling walks the candidate order adding up probabilities and takes the
## first state whose running total is strictly greater than the roll (never a
## state of probability 0). At temperature 0 the tied states, in candidate
## order, are chosen by index [code]floor(roll * count)[/code].
## [br][br]
## Returns a new state array; [param states] is never modified.
static func step(
	graph: TdGraph,
	states: PackedInt32Array,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
	temperature: float,
	update_probability: float,
	order: PackedInt32Array,
	update_rolls: PackedFloat64Array,
	choice_rolls: PackedFloat64Array,
) -> PackedInt32Array:
	var where: String = "TdModel.step"
	if not _check_common(where, graph, states, faction_count, theta, kappa, relations, bias, temperature):
		return PackedInt32Array()
	var node_count: int = graph.get_node_count()
	if not _Checks.update_probability(where, update_probability):
		return PackedInt32Array()
	if not _Checks.permutation(where, order, node_count):
		return PackedInt32Array()
	if not _Checks.rolls(where, "update_rolls", update_rolls, node_count):
		return PackedInt32Array()
	if not _Checks.rolls(where, "choice_rolls", choice_rolls, node_count):
		return PackedInt32Array()

	var evaluator: _Evaluator = _Evaluator.new(
		graph, faction_count, theta, kappa, relations, bias, temperature
	)
	var probs: PackedFloat64Array = evaluator.probs
	var width: int = evaluator.candidate_count
	var next: PackedInt32Array = states.duplicate()
	for k: int in node_count:
		var i: int = order[k]
		if update_rolls[i] < update_probability:
			var tie_count: int = evaluator.evaluate(i, next)
			next[i] = _sample(probs, width, tie_count, choice_rolls[i])
	return next


static func _check_common(
	where: String,
	graph: TdGraph,
	states: PackedInt32Array,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
	temperature: float,
) -> bool:
	if not _Checks.graph(where, graph):
		return false
	var node_count: int = graph.get_node_count()
	if not _Checks.params(where, node_count, faction_count, theta, kappa, relations, bias, temperature):
		return false
	return _Checks.states(where, states, node_count, faction_count)


# Draws a state from probs with one roll. tie_count > 0 marks a temperature-0
# vector, whose nonzero entries are the tied states.
static func _sample(probs: PackedFloat64Array, width: int, tie_count: int, roll: float) -> int:
	if tie_count > 0:
		var pick: int = mini(floori(roll * tie_count), tie_count - 1)
		for s: int in width:
			if probs[s] > 0.0:
				if pick == 0:
					return s
				pick -= 1
	var running: float = 0.0
	var last_positive: int = 0
	for s: int in width:
		var p: float = probs[s]
		if p > 0.0:
			last_positive = s
			running += p
			if running > roll:
				return s
	# The roll is at or above the rounded total: take the last possible state.
	return last_positive


# Computes local energies in the factored form of the model, and from them
# the heat-bath probabilities, for one node at a time. probabilities,
# probabilities_all and step all go through evaluate().
class _Evaluator:
	extends RefCounted

	var candidate_count: int = 0
	## The last evaluated probability vector, in candidate order.
	var probs: PackedFloat64Array = PackedFloat64Array()

	var _faction_count: int = 0
	var _theta: float = 0.0
	var _kappa: PackedFloat64Array = PackedFloat64Array()
	var _relations: PackedFloat64Array = PackedFloat64Array()
	var _has_relations: bool = false
	var _bias: PackedFloat64Array = PackedFloat64Array()
	var _has_bias: bool = false
	var _temperature: float = 0.0
	var _offsets: PackedInt32Array = PackedInt32Array()
	var _sources: PackedInt32Array = PackedInt32Array()
	var _weights: PackedFloat64Array = PackedFloat64Array()
	# Per state: the faction (-1 for factionless) and the magnitude m.
	var _faction_of: PackedInt32Array = PackedInt32Array()
	var _magnitude: PackedFloat64Array = PackedFloat64Array()
	# Scratch: S_g per faction, and the energy of each candidate.
	var _group: PackedFloat64Array = PackedFloat64Array()
	var _energy: PackedFloat64Array = PackedFloat64Array()

	func _init(
		graph: TdGraph,
		faction_count: int,
		theta: float,
		kappa: PackedFloat64Array,
		relations: PackedFloat64Array,
		bias: PackedFloat64Array,
		temperature: float,
	) -> void:
		_faction_count = faction_count
		candidate_count = 1 + 2 * faction_count
		_theta = theta
		if kappa.is_empty():
			_kappa.resize(faction_count)
			_kappa.fill(DEFAULT_KAPPA)
		else:
			_kappa = kappa
		_relations = relations
		_has_relations = not relations.is_empty()
		_bias = bias
		_has_bias = not bias.is_empty()
		_temperature = temperature
		_offsets = graph._offsets
		_sources = graph._sources
		_weights = graph._weights
		_faction_of.resize(candidate_count)
		_magnitude.resize(candidate_count)
		_faction_of[0] = -1
		_magnitude[0] = 0.0
		for f: int in faction_count:
			_faction_of[1 + 2 * f] = f
			_faction_of[2 + 2 * f] = f
			_magnitude[1 + 2 * f] = 1.0
			_magnitude[2 + 2 * f] = theta
		_group.resize(faction_count)
		_energy.resize(candidate_count)
		probs.resize(candidate_count)

	## Fills probs for node against states. Returns the number of tied states
	## at temperature 0, and 0 at temperature > 0.
	func evaluate(node: int, states: PackedInt32Array) -> int:
		var faction_count: int = _faction_count
		var group: PackedFloat64Array = _group
		var energy: PackedFloat64Array = _energy
		var kappa: PackedFloat64Array = _kappa
		var faction_of: PackedInt32Array = _faction_of
		var magnitude: PackedFloat64Array = _magnitude
		var sources: PackedInt32Array = _sources
		var weights: PackedFloat64Array = _weights

		# S_g and Z, summing the in-edges in stored order.
		group.fill(0.0)
		var factionless_weight: float = 0.0
		for e: int in range(_offsets[node], _offsets[node + 1]):
			var t: int = states[sources[e]]
			if t == 0:
				factionless_weight += weights[e]
			else:
				var g: int = faction_of[t]
				group[g] += weights[e] * magnitude[t]

		# A_f = -S_f + sum_{g != f} R[f][g] S_g + kappa_f Z - b[i][f], adding
		# left to right with g increasing. The lowest energy is tracked as the
		# candidates are filled in.
		var relations: PackedFloat64Array = _relations
		var has_relations: bool = _has_relations
		var bias: PackedFloat64Array = _bias
		var has_bias: bool = _has_bias
		var theta: float = _theta
		var factionless_energy: float = 0.0
		var bias_base: int = node * faction_count
		var lowest: float = INF
		for f: int in faction_count:
			var a: float = -group[f]
			if has_relations:
				var row: int = f * faction_count
				for g: int in f:
					a += relations[row + g] * group[g]
				for g: int in range(f + 1, faction_count):
					a += relations[row + g] * group[g]
			else:
				for g: int in f:
					a += group[g]
				for g: int in range(f + 1, faction_count):
					a += group[g]
			a += kappa[f] * factionless_weight
			if has_bias:
				a -= bias[bias_base + f]
			var weak: float = theta * a
			energy[1 + 2 * f] = a
			energy[2 + 2 * f] = weak
			if a < lowest:
				lowest = a
			if weak < lowest:
				lowest = weak
			factionless_energy += kappa[f] * group[f]
		energy[0] = factionless_energy
		if factionless_energy < lowest:
			lowest = factionless_energy

		var width: int = candidate_count
		var out: PackedFloat64Array = probs
		if _temperature == 0.0:
			var tie_count: int = 0
			for s: int in width:
				if energy[s] == lowest:
					tie_count += 1
			var share: float = 1.0 / tie_count
			for s: int in width:
				out[s] = share if energy[s] == lowest else 0.0
			return tie_count

		var temperature: float = _temperature
		var total: float = 0.0
		for s: int in width:
			var term: float = exp(-(energy[s] - lowest) / temperature)
			out[s] = term
			total += term
		for s: int in width:
			out[s] = out[s] / total
		return 0
