extends GdUnitTestSuite

const Support = preload("res://tests/support/td_test_support.gd")
var _empty: PackedFloat64Array = PackedFloat64Array()


func test_counts_are_in_candidate_order() -> void:
	var states: PackedInt32Array = PackedInt32Array([0, 3, 3, 6, 1, 0, 0])
	assert_array(TdDiagnostics.counts(states, 3)).is_equal(PackedInt32Array([3, 1, 0, 2, 0, 0, 1]))
	assert_array(TdDiagnostics.counts(PackedInt32Array(), 2)).is_equal(PackedInt32Array([0, 0, 0, 0, 0]))


func test_order_parameter() -> void:
	# +1, +theta, 0, -1, -theta for factionless omitted: states 1, 2, 0, 3, 4.
	var theta: float = 0.25
	var states: PackedInt32Array = PackedInt32Array([1, 2, 0, 3, 4, 1])
	var expected: float = (1.0 + theta + 0.0 - 1.0 - theta + 1.0) / 6.0
	assert_float(TdDiagnostics.order_parameter(states, 2, theta)).is_equal_approx(expected, 1e-15)
	assert_float(TdDiagnostics.order_parameter(PackedInt32Array([1, 1]), 2, 0.5)).is_equal(1.0)
	assert_float(TdDiagnostics.order_parameter(PackedInt32Array([3, 3]), 2, 0.5)).is_equal(-1.0)


func test_total_energy_of_a_hand_checked_case() -> void:
	# Undirected edge 0 - 1 with weight 2 (stored both ways), and node 2
	# isolated. Node 0 Strong faction 0, node 1 Weak faction 1, node 2 Weak
	# faction 0. theta 0.5, kappa default, R[0][1] = 3, R[1][0] = 3, bias
	# b[0][0] = 0.5, b[2][0] = -1.
	var graph: TdGraph = Support.graph_from(3, [Vector3(0, 1, 2.0), Vector3(1, 0, 2.0)])
	var states: PackedInt32Array = PackedInt32Array([1, 4, 2])
	var relations: PackedFloat64Array = PackedFloat64Array([1.0, 3.0, 3.0, 1.0])
	var bias: PackedFloat64Array = PackedFloat64Array([0.5, 0.0, 0.0, 0.0, -1.0, 0.0])
	# Edge term: 0.5 * 2 * (3 * 1 * 0.5) counted from each side = 3.
	# Bias: node 0: -0.5 * 1; node 2: -(-1) * 0.5 = 0.5. Total 3.
	var energy: float = TdDiagnostics.total_energy(graph, states, 2, 0.5, _empty, relations, bias)
	assert_float(energy).is_equal_approx(3.0, 1e-15)


func test_total_energy_couples_factions_to_factionless_through_kappa() -> void:
	var graph: TdGraph = Support.graph_from(2, [Vector3(0, 1, 1.0), Vector3(1, 0, 1.0)])
	var states: PackedInt32Array = PackedInt32Array([0, 2])
	# kappa_0 * m(Weak) = 0.75 * 0.5, once per direction, halved.
	var energy: float = TdDiagnostics.total_energy(
		graph, states, 2, 0.5, PackedFloat64Array([0.75, 0.0]), _empty, _empty
	)
	assert_float(energy).is_equal_approx(0.375, 1e-15)


func test_counts_rejects_bad_input() -> void:
	var results: Array = []
	await assert_error(func() -> void: results.append(TdDiagnostics.counts(PackedInt32Array([0]), 0))) \
		.is_push_error("TdDiagnostics.counts: faction_count must be at least 1, got 0")
	await assert_error(func() -> void: results.append(TdDiagnostics.counts(PackedInt32Array([0, 3]), 1))) \
		.is_push_error("TdDiagnostics.counts: states[1] = 3 is outside [0, 3)")
	assert_array(results).is_equal([PackedInt32Array(), PackedInt32Array()])


func test_order_parameter_rejects_bad_input() -> void:
	var results: Array[float] = []
	await assert_error(func() -> void: results.append(
		TdDiagnostics.order_parameter(PackedInt32Array([0]), 3, 0.5)
	)).is_push_error("TdDiagnostics.order_parameter: faction_count must be 2, got 3")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.order_parameter(PackedInt32Array([0]), 2, 2.0)
	)).is_push_error("TdDiagnostics.order_parameter: theta must be in [0, 1], got 2.0")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.order_parameter(PackedInt32Array(), 2, 0.5)
	)).is_push_error("TdDiagnostics.order_parameter: states must not be empty")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.order_parameter(PackedInt32Array([7]), 2, 0.5)
	)).is_push_error("TdDiagnostics.order_parameter: states[0] = 7 is outside [0, 5)")
	assert_int(results.size()).is_equal(4)
	for value: float in results:
		assert_bool(is_nan(value)).is_true()


func test_total_energy_rejects_bad_input() -> void:
	var graph: TdGraph = Support.graph_from(2, [Vector3(0, 1, 1.0)])
	var states: PackedInt32Array = PackedInt32Array([0, 1])
	var results: Array[float] = []
	var where: String = "TdDiagnostics.total_energy: "
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(null, states, 2, 0.5, _empty, _empty, _empty)
	)).is_push_error(where + "graph must not be null")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(graph, states, 0, 0.5, _empty, _empty, _empty)
	)).is_push_error(where + "faction_count must be at least 1, got 0")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(graph, states, 2, -1.0, _empty, _empty, _empty)
	)).is_push_error(where + "theta must be in [0, 1], got -1.0")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(graph, states, 2, 0.5, PackedFloat64Array([1.0]), _empty, _empty)
	)).is_push_error(where + "kappa must be empty or 2 long, got 1")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(graph, states, 2, 0.5, _empty, PackedFloat64Array([1.0]), _empty)
	)).is_push_error(where + "relations must be empty or 4 long, got 1")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(graph, states, 2, 0.5, _empty, _empty, PackedFloat64Array([NAN, 0, 0, 0]))
	)).is_push_error(where + "bias[0] = nan is not finite")
	await assert_error(func() -> void: results.append(
		TdDiagnostics.total_energy(graph, PackedInt32Array([0]), 2, 0.5, _empty, _empty, _empty)
	)).is_push_error(where + "states must be 2 long (one per node), got 1")
	assert_int(results.size()).is_equal(7)
	for value: float in results:
		assert_bool(is_nan(value)).is_true()
