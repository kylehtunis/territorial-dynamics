extends GdUnitTestSuite
## Direct tests of the model's properties, without fixtures.

const Support = preload("res://tests/support/td_test_support.gd")
var _empty: PackedFloat64Array = PackedFloat64Array()


# --- Probabilities -----------------------------------------------------------


func test_probabilities_sum_to_one_and_are_non_negative() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1
	for trial: int in 60:
		var faction_count: int = rng.randi_range(1, 4)
		var node_count: int = rng.randi_range(1, 8)
		var width: int = 1 + 2 * faction_count
		var graph: TdGraph = Support.random_graph(rng, node_count, 0.4)
		var states: PackedInt32Array = Support.random_states(rng, node_count, faction_count)
		var temperature: float = 0.0 if trial % 4 == 0 else rng.randf_range(0.05, 3.0)
		var all: PackedFloat64Array = TdModel.probabilities_all(
			graph, states, faction_count, rng.randf(),
			Support.random_values(rng, faction_count, -1.5, 1.5),
			Support.random_values(rng, faction_count * faction_count, -1.0, 2.0),
			Support.random_values(rng, node_count * faction_count, -1.0, 1.0),
			temperature,
		)
		assert_int(all.size()).is_equal(node_count * width)
		for i: int in node_count:
			var total: float = 0.0
			for s: int in width:
				assert_float(all[i * width + s]).is_greater_equal(0.0)
				total += all[i * width + s]
			assert_float(total).is_equal_approx(1.0, 1e-12)


func test_probabilities_agree_with_probabilities_all() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 2
	var faction_count: int = 3
	var node_count: int = 6
	var graph: TdGraph = Support.random_graph(rng, node_count, 0.5)
	var states: PackedInt32Array = Support.random_states(rng, node_count, faction_count)
	var kappa: PackedFloat64Array = Support.random_values(rng, faction_count, -1.0, 1.0)
	var bias: PackedFloat64Array = Support.random_values(rng, node_count * faction_count, -1.0, 1.0)
	var all: PackedFloat64Array = TdModel.probabilities_all(
		graph, states, faction_count, 0.4, kappa, _empty, bias, 0.8
	)
	for i: int in node_count:
		var one: PackedFloat64Array = TdModel.probabilities(
			graph, states, faction_count, 0.4, kappa, _empty, bias, 0.8, i
		)
		assert_array(one).is_equal(all.slice(i * 7, i * 7 + 7))


func test_factored_evaluation_matches_the_definition() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	for trial: int in 40:
		var faction_count: int = 3 if trial % 2 == 0 else 4
		var node_count: int = rng.randi_range(2, 7)
		var graph: TdGraph = Support.random_graph(rng, node_count, 0.5)
		var states: PackedInt32Array = Support.random_states(rng, node_count, faction_count)
		var theta: float = rng.randf()
		var kappa: PackedFloat64Array = Support.random_values(rng, faction_count, -1.5, 1.5)
		var relations: PackedFloat64Array = Support.random_values(
			rng, faction_count * faction_count, -1.0, 2.0
		)
		relations[1] = 0.0
		relations[faction_count] = -0.75
		var bias: PackedFloat64Array = Support.random_values(rng, node_count * faction_count, -1.0, 1.0)
		var temperature: float = rng.randf_range(0.1, 3.0)
		var actual: PackedFloat64Array = TdModel.probabilities_all(
			graph, states, faction_count, theta, kappa, relations, bias, temperature
		)
		var width: int = 1 + 2 * faction_count
		for i: int in node_count:
			var expected: PackedFloat64Array = _reference_probabilities(
				graph, states, faction_count, theta, kappa, relations, bias, temperature, i
			)
			assert_float(Support.max_difference(actual.slice(i * width, (i + 1) * width), expected)) \
				.is_less_equal(1e-12)


func test_exchanging_two_factions_exchanges_probabilities() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4
	var faction_count: int = 3
	# Exchanging factions 0 and 1 maps states 1 <-> 3 and 2 <-> 4.
	var swap: PackedInt32Array = PackedInt32Array([0, 3, 4, 1, 2, 5, 6])
	for trial: int in 20:
		var node_count: int = rng.randi_range(2, 7)
		var graph: TdGraph = Support.random_graph(rng, node_count, 0.5)
		var states: PackedInt32Array = Support.random_states(rng, node_count, faction_count)
		var kappa: PackedFloat64Array = Support.random_values(rng, faction_count, -1.0, 1.0)
		var bias: PackedFloat64Array = Support.random_values(rng, node_count * faction_count, -1.0, 1.0)
		var swapped_states: PackedInt32Array = PackedInt32Array()
		for i: int in node_count:
			swapped_states.append(swap[states[i]])
		var swapped_kappa: PackedFloat64Array = PackedFloat64Array([kappa[1], kappa[0], kappa[2]])
		var swapped_bias: PackedFloat64Array = bias.duplicate()
		for i: int in node_count:
			swapped_bias[i * 3] = bias[i * 3 + 1]
			swapped_bias[i * 3 + 1] = bias[i * 3]
		var p: PackedFloat64Array = TdModel.probabilities_all(
			graph, states, faction_count, 0.6, kappa, _empty, bias, 0.9
		)
		var q: PackedFloat64Array = TdModel.probabilities_all(
			graph, swapped_states, faction_count, 0.6, swapped_kappa, _empty, swapped_bias, 0.9
		)
		for i: int in node_count:
			for s: int in 7:
				assert_float(q[i * 7 + swap[s]]).is_equal_approx(p[i * 7 + s], 1e-12)


func test_two_factions_match_the_research_interaction_matrix() -> void:
	# Research order: strong A, weak A, factionless, weak B, strong B. Library
	# state s is research state LIBRARY_TO_RESEARCH[s].
	var library_to_research: PackedInt32Array = PackedInt32Array([2, 0, 1, 4, 3])
	var graph: TdGraph = Support.graph_from(2, [Vector3(1, 0, 1.0)])
	var temperature: float = 1.0
	for setting: Vector2 in [Vector2(0.5, 0.5), Vector2(0.25, -0.75), Vector2(1.0, 1.5), Vector2(0.0, 0.25)]:
		var theta: float = setting.x
		var kappa: float = setting.y
		var research: Array[PackedFloat64Array] = [
			PackedFloat64Array([-1.0, -theta, kappa, theta, 1.0]),
			PackedFloat64Array([-theta, -theta * theta, kappa * theta, theta * theta, theta]),
			PackedFloat64Array([kappa, kappa * theta, 0.0, theta * kappa, kappa]),
			PackedFloat64Array([theta, theta * theta, kappa * theta, -theta * theta, -theta]),
			PackedFloat64Array([1.0, theta, kappa, -theta, -1.0]),
		]
		# difference[s][t] = interaction(s, t) - interaction(factionless, t).
		var difference: Array[PackedFloat64Array] = []
		for s: int in 5:
			difference.append(PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0]))
		for t: int in 5:
			var p: PackedFloat64Array = TdModel.probabilities(
				graph, PackedInt32Array([0, t]), 2, theta, PackedFloat64Array([kappa, kappa]),
				_empty, _empty, temperature, 0,
			)
			for s: int in 5:
				difference[s][t] = -temperature * log(p[s] / p[0])
		for s: int in 5:
			for t: int in 5:
				# interaction(factionless, t) = interaction(t, factionless), the
				# column where the neighbor is factionless.
				var recovered: float = difference[s][t] + difference[t][0]
				var expected: float = research[library_to_research[s]][library_to_research[t]]
				assert_float(recovered) \
					.override_failure_message("theta %s kappa %s: I(%d, %d) = %s, expected %s" % [
						theta, kappa, s, t, recovered, expected]) \
					.is_equal_approx(expected, 1e-9)


# --- Relations ---------------------------------------------------------------


func test_all_one_relations_equal_no_relations() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var graph: TdGraph = Support.random_graph(rng, 8, 0.4)
	var states: PackedInt32Array = Support.random_states(rng, 8, 3)
	var bias: PackedFloat64Array = Support.random_values(rng, 24, -1.0, 1.0)
	var given: PackedFloat64Array = TdModel.probabilities_all(
		graph, states, 3, 0.5, _empty, Support.filled(9, 1.0), bias, 0.7
	)
	var default: PackedFloat64Array = TdModel.probabilities_all(graph, states, 3, 0.5, _empty, _empty, bias, 0.7)
	assert_array(given).is_equal(default)


func test_zero_relation_makes_a_faction_indifferent() -> void:
	# Node 0's only neighbor holds faction 1 (Strong). With R[0][1] = 0 the
	# faction 0 candidates have energy 0 for both strengths.
	var graph: TdGraph = Support.graph_from(2, [Vector3(1, 0, 1.0)])
	var states: PackedInt32Array = PackedInt32Array([0, 3])
	var indifferent: PackedFloat64Array = TdModel.probabilities(
		graph, states, 2, 0.5, _empty, PackedFloat64Array([1.0, 0.0, 1.0, 1.0]), _empty, 1.0, 0
	)
	assert_float(indifferent[1]).is_equal(indifferent[2])
	var isolated: TdGraph = Support.graph_from(2, [])
	var alone: PackedFloat64Array = TdModel.probabilities(isolated, states, 2, 0.5, _empty, _empty, _empty, 1.0, 0)
	assert_float(indifferent[1] / indifferent[2]).is_equal_approx(alone[1] / alone[2], 1e-12)
	var hostile: PackedFloat64Array = TdModel.probabilities(graph, states, 2, 0.5, _empty, _empty, _empty, 1.0, 0)
	assert_float(hostile[1]).is_less(hostile[2])


func test_negative_relation_makes_factions_prefer_to_be_neighbors() -> void:
	# Node 0 leans slightly to faction 0; its neighbor holds faction 1.
	var graph: TdGraph = Support.graph_from(2, [Vector3(1, 0, 1.0), Vector3(0, 1, 1.0)])
	var states: PackedInt32Array = PackedInt32Array([0, 3])
	var bias: PackedFloat64Array = PackedFloat64Array([0.25, 0.0, 0.0, 0.0])
	var allied: PackedFloat64Array = TdModel.probabilities(
		graph, states, 2, 0.5, _empty, PackedFloat64Array([1.0, -1.0, -1.0, 1.0]), bias, 0.0, 0
	)
	assert_array(allied).is_equal(PackedFloat64Array([0.0, 1.0, 0.0, 0.0, 0.0]))
	var hostile: PackedFloat64Array = TdModel.probabilities(graph, states, 2, 0.5, _empty, _empty, bias, 0.0, 0)
	assert_array(hostile).is_equal(PackedFloat64Array([0.0, 0.0, 0.0, 1.0, 0.0]))


func test_relations_are_directed() -> void:
	var graph: TdGraph = Support.graph_from(2, [Vector3(1, 0, 1.0), Vector3(0, 1, 1.0)])
	var states: PackedInt32Array = PackedInt32Array([1, 3])
	var base: PackedFloat64Array = TdModel.probabilities_all(graph, states, 2, 0.5, _empty, _empty, _empty, 1.0)
	var wary: PackedFloat64Array = TdModel.probabilities_all(
		graph, states, 2, 0.5, _empty, PackedFloat64Array([1.0, 2.5, 1.0, 1.0]), _empty, 1.0
	)
	# Node 1 holds faction 1: R[0][1] does not touch it.
	assert_array(wary.slice(5, 10)).is_equal(base.slice(5, 10))
	# Node 0: only the faction 0 candidates' energies change.
	assert_float(wary[0] / wary[3]).is_equal_approx(base[0] / base[3], 1e-12)
	assert_float(wary[4] / wary[3]).is_equal_approx(base[4] / base[3], 1e-12)
	assert_float(wary[1] / wary[0]).is_less(base[1] / base[0])
	assert_float(wary[2] / wary[0]).is_less(base[2] / base[0])


# --- Weights and bias --------------------------------------------------------


func test_directed_weights() -> void:
	# Node 2 is pulled strongly by node 0 (faction 0) and weakly by node 1
	# (faction 1).
	var states: PackedInt32Array = PackedInt32Array([1, 3, 0])
	var toward: TdGraph = Support.graph_from(3, [Vector3(0, 2, 3.0), Vector3(1, 2, 0.5)])
	var p: PackedFloat64Array = TdModel.probabilities(toward, states, 2, 0.5, _empty, _empty, _empty, 0.5, 2)
	for s: int in [0, 2, 3, 4]:
		assert_float(p[1]).is_greater(p[s])
	# Reversed, node 2 influences the others and nothing influences it.
	var away: TdGraph = Support.graph_from(3, [Vector3(2, 0, 3.0), Vector3(2, 1, 0.5)])
	var q: PackedFloat64Array = TdModel.probabilities(away, states, 2, 0.5, _empty, _empty, _empty, 0.5, 2)
	for s: int in 5:
		assert_float(q[s]).is_equal_approx(0.2, 1e-15)


func test_bias_raises_its_faction_at_its_node_only() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 6
	var node_count: int = 5
	var graph: TdGraph = Support.random_graph(rng, node_count, 0.5)
	var states: PackedInt32Array = Support.random_states(rng, node_count, 3)
	var zero: PackedFloat64Array = Support.filled(node_count * 3, 0.0)
	var pushed: PackedFloat64Array = zero.duplicate()
	pushed[2 * 3 + 1] = 0.75  # b[2][1]
	var before: PackedFloat64Array = TdModel.probabilities_all(graph, states, 3, 0.5, _empty, _empty, zero, 0.8)
	var after: PackedFloat64Array = TdModel.probabilities_all(graph, states, 3, 0.5, _empty, _empty, pushed, 0.8)
	for i: int in node_count:
		if i != 2:
			assert_array(after.slice(i * 7, i * 7 + 7)).is_equal(before.slice(i * 7, i * 7 + 7))
	# At node 2, faction 1's candidates (states 3 and 4) gain; all others lose.
	for s: int in 7:
		if s == 3 or s == 4:
			assert_float(after[14 + s]).is_greater(before[14 + s])
		else:
			assert_float(after[14 + s]).is_less(before[14 + s])


func test_isolated_node_depends_only_on_bias() -> void:
	for faction_count: int in range(1, 5):
		var width: int = 1 + 2 * faction_count
		var graph: TdGraph = Support.graph_from(1, [])
		var p: PackedFloat64Array = TdModel.probabilities(
			graph, PackedInt32Array([0]), faction_count, 0.5, _empty, _empty, _empty, 1.3, 0
		)
		for s: int in width:
			assert_float(p[s]).is_equal_approx(1.0 / width, 1e-15)

	# Node 3 has no in-edges; the rest of the graph cannot reach it.
	var graph: TdGraph = Support.graph_from(4, [Vector3(0, 1, 1.0), Vector3(1, 2, 1.0), Vector3(3, 0, 2.0)])
	var bias: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, -0.25])
	var theta: float = 0.5
	var temperature: float = 0.7
	var energies: PackedFloat64Array = PackedFloat64Array([0.0, -0.5, -theta * 0.5, 0.25, theta * 0.25])
	var expected: PackedFloat64Array = _heat_bath(energies, temperature)
	for states: PackedInt32Array in [PackedInt32Array([1, 2, 3, 0]), PackedInt32Array([4, 4, 0, 0])]:
		var p: PackedFloat64Array = TdModel.probabilities(graph, states, 2, theta, _empty, _empty, bias, temperature, 3)
		assert_float(Support.max_difference(p, expected)).is_less_equal(1e-15)


# --- Temperature 0 -----------------------------------------------------------


func test_zero_temperature_breaks_ties_by_floor_of_roll_times_count() -> void:
	# Five isolated nodes, no bias: all five candidates tie at every node.
	var graph: TdGraph = Support.graph_from(5, [])
	var states: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0])
	var p: PackedFloat64Array = TdModel.probabilities(graph, states, 2, 0.5, _empty, _empty, _empty, 0.0, 0)
	assert_array(p).is_equal(Support.filled(5, 0.2))
	var next: PackedInt32Array = TdModel.step(
		graph, states, 2, 0.5, _empty, _empty, _empty, 0.0, 1.0, Support.identity_order(5),
		Support.filled(5, 0.0), PackedFloat64Array([0.0, 0.199, 0.2, 0.5, 0.99]),
	)
	assert_array(next).is_equal(PackedInt32Array([0, 0, 1, 2, 4]))

	# theta = 1 and a bias toward faction 0: its Strong and Weak states tie.
	var bias: PackedFloat64Array = PackedFloat64Array()
	for i: int in 3:
		bias.append_array(PackedFloat64Array([1.0, 0.0]))
	var three: TdGraph = Support.graph_from(3, [])
	var tied: PackedFloat64Array = TdModel.probabilities(
		three, PackedInt32Array([0, 0, 0]), 2, 1.0, _empty, _empty, bias, 0.0, 0
	)
	assert_array(tied).is_equal(PackedFloat64Array([0.0, 0.5, 0.5, 0.0, 0.0]))
	var chosen: PackedInt32Array = TdModel.step(
		three, PackedInt32Array([0, 0, 0]), 2, 1.0, _empty, _empty, bias, 0.0, 1.0,
		Support.identity_order(3), Support.filled(3, 0.0), PackedFloat64Array([0.3, 0.5, 0.7]),
	)
	assert_array(chosen).is_equal(PackedInt32Array([1, 2, 2]))


func test_small_temperature_approaches_zero_temperature() -> void:
	var graph: TdGraph = Support.graph_from(1, [])
	var bias: PackedFloat64Array = PackedFloat64Array([1.0, 0.0])
	for theta: float in [1.0, 0.5]:
		var cold: PackedFloat64Array = TdModel.probabilities(
			graph, PackedInt32Array([0]), 2, theta, _empty, _empty, bias, 1e-3, 0
		)
		var frozen: PackedFloat64Array = TdModel.probabilities(
			graph, PackedInt32Array([0]), 2, theta, _empty, _empty, bias, 0.0, 0
		)
		assert_float(Support.max_difference(cold, frozen)).is_less_equal(1e-9)


# --- Sweeps ------------------------------------------------------------------


func test_step_samples_from_probabilities() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for trial: int in 30:
		var faction_count: int = rng.randi_range(1, 4)
		var node_count: int = rng.randi_range(1, 9)
		var graph: TdGraph = Support.random_graph(rng, node_count, 0.4)
		var states: PackedInt32Array = Support.random_states(rng, node_count, faction_count)
		var theta: float = rng.randf()
		var kappa: PackedFloat64Array = Support.random_values(rng, faction_count, -1.0, 1.0)
		var relations: PackedFloat64Array = Support.random_values(rng, faction_count * faction_count, -1.0, 2.0)
		var bias: PackedFloat64Array = Support.random_values(rng, node_count * faction_count, -0.5, 0.5)
		var temperature: float = rng.randf_range(0.1, 2.0)
		var update_probability: float = 1.0 if trial % 2 == 0 else 0.6
		var rolls: TdRolls = TdRolls.draw(rng, node_count)

		var expected: PackedInt32Array = states.duplicate()
		for k: int in node_count:
			var i: int = rolls.order[k]
			if rolls.update_rolls[i] < update_probability:
				var p: PackedFloat64Array = TdModel.probabilities(
					graph, expected, faction_count, theta, kappa, relations, bias, temperature, i
				)
				expected[i] = _sample(p, rolls.choice_rolls[i])
		var actual: PackedInt32Array = TdModel.step(
			graph, states, faction_count, theta, kappa, relations, bias, temperature,
			update_probability, rolls.order, rolls.update_rolls, rolls.choice_rolls,
		)
		assert_array(actual).is_equal(expected)


func test_step_never_picks_a_state_of_probability_zero() -> void:
	# A strong bias: factionless and faction 1 underflow to probability 0, and
	# factionless comes first in candidate order.
	var graph: TdGraph = Support.graph_from(1, [])
	var bias: PackedFloat64Array = PackedFloat64Array([1000.0, 0.0])
	var p: PackedFloat64Array = TdModel.probabilities(graph, PackedInt32Array([0]), 2, 0.5, _empty, _empty, bias, 1.0, 0)
	assert_float(p[0]).is_equal(0.0)
	var next: PackedInt32Array = TdModel.step(
		graph, PackedInt32Array([0]), 2, 0.5, _empty, _empty, bias, 1.0, 1.0,
		PackedInt32Array([0]), PackedFloat64Array([0.0]), PackedFloat64Array([0.0]),
	)
	assert_array(next).is_equal(PackedInt32Array([1]))


func test_update_probability_one_updates_every_node() -> void:
	var node_count: int = 6
	var graph: TdGraph = Support.graph_from(node_count, [])
	var bias: PackedFloat64Array = PackedFloat64Array()
	for i: int in node_count:
		bias.append_array(PackedFloat64Array([1.0, 0.0]))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 8
	var rolls: TdRolls = TdRolls.draw(rng, node_count)
	var next: PackedInt32Array = TdModel.step(
		graph, PackedInt32Array([0, 0, 0, 0, 0, 0]), 2, 0.5, _empty, _empty, bias, 0.0, 1.0,
		rolls.order, rolls.update_rolls, rolls.choice_rolls,
	)
	assert_array(next).is_equal(PackedInt32Array([1, 1, 1, 1, 1, 1]))


func test_update_probability_below_one_skips_nodes_whose_roll_is_not_below_it() -> void:
	var node_count: int = 6
	var graph: TdGraph = Support.graph_from(node_count, [])
	var bias: PackedFloat64Array = PackedFloat64Array()
	for i: int in node_count:
		bias.append_array(PackedFloat64Array([1.0, 0.0]))
	var next: PackedInt32Array = TdModel.step(
		graph, PackedInt32Array([0, 0, 0, 0, 0, 0]), 2, 0.5, _empty, _empty, bias, 0.0, 0.4,
		PackedInt32Array([5, 3, 1, 0, 2, 4]),
		PackedFloat64Array([0.1, 0.4, 0.39, 0.9, 0.0, 0.5]), Support.filled(node_count, 0.5),
	)
	assert_array(next).is_equal(PackedInt32Array([1, 0, 1, 0, 1, 0]))


func test_short_roll_arrays_are_rejected_whatever_the_update_probability() -> void:
	var graph: TdGraph = Support.graph_from(3, [])
	var states: PackedInt32Array = PackedInt32Array([0, 0, 0])
	var order: PackedInt32Array = Support.identity_order(3)
	var results: Array = []
	for p: float in [1.0, 0.2]:
		await assert_error(func() -> void: results.append(TdModel.step(
			graph, states, 2, 0.5, _empty, _empty, _empty, 1.0, p, order, Support.filled(2, 0.5), Support.filled(3, 0.5)
		))).is_push_error("TdModel.step: update_rolls must be 3 long (one per node), got 2")
		await assert_error(func() -> void: results.append(TdModel.step(
			graph, states, 2, 0.5, _empty, _empty, _empty, 1.0, p, order, Support.filled(3, 0.5), Support.filled(2, 0.5)
		))).is_push_error("TdModel.step: choice_rolls must be 3 long (one per node), got 2")
	for result: Variant in results:
		assert_array(result).is_equal(PackedInt32Array())


func test_step_leaves_its_input_untouched() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9
	var graph: TdGraph = Support.random_graph(rng, 10, 0.4)
	var states: PackedInt32Array = Support.random_states(rng, 10, 2)
	var original: PackedInt32Array = states.duplicate()
	var rolls: TdRolls = TdRolls.draw(rng, 10)
	var next: PackedInt32Array = TdModel.step(
		graph, states, 2, 0.5, _empty, _empty, _empty, 2.0, 1.0, rolls.order, rolls.update_rolls, rolls.choice_rolls
	)
	assert_array(states).is_equal(original)
	assert_array(next).is_not_equal(original)


func test_same_inputs_give_identical_outputs() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 10
	var graph: TdGraph = Support.random_graph(rng, 12, 0.4)
	var states: PackedInt32Array = Support.random_states(rng, 12, 3)
	var kappa: PackedFloat64Array = Support.random_values(rng, 3, -1.0, 1.0)
	var relations: PackedFloat64Array = Support.random_values(rng, 9, -1.0, 2.0)
	var bias: PackedFloat64Array = Support.random_values(rng, 36, -1.0, 1.0)
	var rolls: TdRolls = TdRolls.draw(rng, 12)
	var outputs: Array[PackedInt32Array] = []
	var vectors: Array[PackedFloat64Array] = []
	for repeat: int in 2:
		outputs.append(TdModel.step(
			graph, states, 3, 0.3, kappa, relations, bias, 0.6, 0.8,
			rolls.order, rolls.update_rolls, rolls.choice_rolls,
		))
		vectors.append(TdModel.probabilities_all(graph, states, 3, 0.3, kappa, relations, bias, 0.6))
	assert_array(outputs[1]).is_equal(outputs[0])
	assert_array(vectors[1]).is_equal(vectors[0])


# --- Reference implementation ------------------------------------------------
# Computes E_i(s) straight from the Local energy definition, one in-edge and one
# candidate at a time.


static func _reference_probabilities(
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
	var sources: PackedInt32Array = graph.get_in_sources(node)
	var weights: PackedFloat64Array = graph.get_in_weights(node)
	var energies: PackedFloat64Array = PackedFloat64Array()
	for s: int in 1 + 2 * faction_count:
		var energy: float = 0.0
		for k: int in sources.size():
			energy += weights[k] * _interaction(s, states[sources[k]], faction_count, theta, kappa, relations)
		if s != 0:
			energy += -bias[node * faction_count + _faction(s)] * _magnitude(s, theta)
		energies.append(energy)
	return _heat_bath(energies, temperature)


static func _interaction(
	s: int, t: int, faction_count: int, theta: float, kappa: PackedFloat64Array, relations: PackedFloat64Array
) -> float:
	if s == 0 and t == 0:
		return 0.0
	if s == 0:
		return kappa[_faction(t)] * _magnitude(t, theta)
	if t == 0:
		return kappa[_faction(s)] * _magnitude(s, theta)
	if _faction(s) == _faction(t):
		return -_magnitude(s, theta) * _magnitude(t, theta)
	return relations[_faction(s) * faction_count + _faction(t)] * _magnitude(s, theta) * _magnitude(t, theta)


static func _faction(state: int) -> int:
	return -1 if state == 0 else (state - 1) >> 1


static func _magnitude(state: int, theta: float) -> float:
	if state == 0:
		return 0.0
	return 1.0 if ((state - 1) & 1) == 0 else theta


static func _heat_bath(energies: PackedFloat64Array, temperature: float) -> PackedFloat64Array:
	var lowest: float = INF
	for e: float in energies:
		lowest = minf(lowest, e)
	var result: PackedFloat64Array = PackedFloat64Array()
	var total: float = 0.0
	for e: float in energies:
		var term: float = exp(-(e - lowest) / temperature)
		result.append(term)
		total += term
	for s: int in result.size():
		result[s] /= total
	return result


# The documented sampling rule at temperature > 0.
static func _sample(p: PackedFloat64Array, roll: float) -> int:
	var running: float = 0.0
	var last_positive: int = 0
	for s: int in p.size():
		if p[s] > 0.0:
			last_positive = s
		running += p[s]
		if running > roll:
			return s
	return last_positive
