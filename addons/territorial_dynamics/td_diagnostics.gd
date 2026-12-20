class_name TdDiagnostics
extends RefCounted
## Summary numbers for tuning and testing. None of them drives the dynamics.
##
## Parameters come in the same order as in [TdModel]. On bad input a function
## pushes an error naming the argument and returns its failure value: an empty
## array from [method counts], [constant @GDScript.NAN] from the others.

const _Checks = preload("td_checks.gd")


## How many nodes are in each state, in candidate order: length
## [code]1 + 2F[/code].
static func counts(states: PackedInt32Array, faction_count: int) -> PackedInt32Array:
	var where: String = "TdDiagnostics.counts"
	if not _Checks.factions(where, faction_count):
		return PackedInt32Array()
	if not _Checks.states(where, states, -1, faction_count):
		return PackedInt32Array()
	var result: PackedInt32Array = PackedInt32Array()
	result.resize(1 + 2 * faction_count)
	for i: int in states.size():
		result[states[i]] += 1
	return result


## The order parameter, defined only for two factions: the mean over nodes of
## [code]+m[/code] for faction 0, [code]-m[/code] for faction 1 and 0 for
## factionless, where m is 1 for Strong and theta for Weak. It runs from 1 (all
## faction 0, Strong) to -1 (all faction 1, Strong).
static func order_parameter(states: PackedInt32Array, faction_count: int, theta: float) -> float:
	var where: String = "TdDiagnostics.order_parameter"
	if faction_count != 2:
		push_error("%s: faction_count must be 2, got %d" % [where, faction_count])
		return NAN
	if not (theta >= 0.0 and theta <= 1.0):
		push_error("%s: theta must be in [0, 1], got %s" % [where, theta])
		return NAN
	if states.is_empty():
		push_error("%s: states must not be empty" % where)
		return NAN
	if not _Checks.states(where, states, -1, faction_count):
		return NAN
	var weight: PackedFloat64Array = PackedFloat64Array([0.0, 1.0, theta, -1.0, -theta])
	var total: float = 0.0
	for i: int in states.size():
		total += weight[states[i]]
	return total / states.size()


## The total energy:
## [code]sum over nodes i of [0.5 * sum over in-neighbors j of
## w_ij * interaction(state_i, state_j) + bias_energy(i, state_i)][/code].
## [br][br]
## The edge term is halved, so an undirected edge stored in both directions
## counts once. This is a true Hamiltonian (its Boltzmann distribution is
## stationary under the dynamics) only when the weights are symmetric
## ([code]w_ij = w_ji[/code]) and the relations are symmetric
## ([code]R[f][g] = R[g][f][/code]). Otherwise it is only a summary number.
static func total_energy(
	graph: TdGraph,
	states: PackedInt32Array,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
) -> float:
	var where: String = "TdDiagnostics.total_energy"
	if not _Checks.graph(where, graph):
		return NAN
	var node_count: int = graph.get_node_count()
	if not _Checks.structure(where, node_count, faction_count, theta, kappa, relations, bias):
		return NAN
	if not _Checks.states(where, states, node_count, faction_count):
		return NAN

	var kappa_used: PackedFloat64Array = kappa
	if kappa.is_empty():
		kappa_used = PackedFloat64Array()
		kappa_used.resize(faction_count)
		kappa_used.fill(TdModel.DEFAULT_KAPPA)
	var has_relations: bool = not relations.is_empty()
	var has_bias: bool = not bias.is_empty()
	var offsets: PackedInt32Array = graph._offsets
	var sources: PackedInt32Array = graph._sources
	var weights: PackedFloat64Array = graph._weights

	var total: float = 0.0
	for i: int in node_count:
		var s: int = states[i]
		var s_faction: int = -1 if s == 0 else (s - 1) >> 1
		var s_magnitude: float = 0.0 if s == 0 else (1.0 if ((s - 1) & 1) == 0 else theta)
		var local: float = 0.0
		for e: int in range(offsets[i], offsets[i + 1]):
			var t: int = states[sources[e]]
			var t_faction: int = -1 if t == 0 else (t - 1) >> 1
			var t_magnitude: float = 0.0 if t == 0 else (1.0 if ((t - 1) & 1) == 0 else theta)
			var interaction: float = 0.0
			if s == 0 and t == 0:
				interaction = 0.0
			elif s == 0:
				interaction = kappa_used[t_faction] * t_magnitude
			elif t == 0:
				interaction = kappa_used[s_faction] * s_magnitude
			elif s_faction == t_faction:
				interaction = -s_magnitude * t_magnitude
			else:
				var relation: float = (
					relations[s_faction * faction_count + t_faction] if has_relations else 1.0
				)
				interaction = relation * s_magnitude * t_magnitude
			local += 0.5 * (weights[e] * interaction)
		if s != 0 and has_bias:
			local += -bias[i * faction_count + s_faction] * s_magnitude
		total += local
	return total
