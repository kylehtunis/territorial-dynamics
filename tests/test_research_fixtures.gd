extends GdUnitTestSuite
## Golden fixtures from the research model (two factions), written by
## tools/generate_fixtures.py. For each case: every recorded probability vector
## matches TdModel.probabilities to 1e-9, step reproduces the final states
## exactly, and the energy diagnostic matches to 1e-9.

const Support = preload("res://tests/support/td_test_support.gd")
const FIXTURES_PATH: String = "res://tests/fixtures/research_fixtures.json"
const TOLERANCE: float = 1e-9

var _cases: Array[Dictionary] = []


func before() -> void:
	var text: String = FileAccess.get_file_as_string(FIXTURES_PATH)
	var parsed: Variant = JSON.parse_string(text)
	var root: Dictionary = parsed
	var cases: Array = root["cases"]
	for item: Variant in cases:
		var case: Dictionary = item
		_cases.append(case)


func test_fixtures_are_pinned_to_the_research_commit() -> void:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES_PATH))
	assert_str(root["research_commit"]).is_equal("f28633696ec3b5d6acf2a2d39afbbc4ccd02c337")
	assert_int(_cases.size()).is_greater_equal(10)


func test_probabilities_match_every_recorded_update() -> void:
	for case: Dictionary in _cases:
		var graph: TdGraph = _graph(case)
		var states: PackedInt32Array = _ints(case["initial_states"])
		var updates: Array = case["updates"]
		for item: Variant in updates:
			var update: Dictionary = item
			var node: int = _int(update["node"])
			var expected: PackedFloat64Array = _floats(update["probabilities"])
			var actual: PackedFloat64Array = TdModel.probabilities(
				graph, states, 2, _float(case["theta"]), _floats(case["kappa"]),
				_floats(case["relations"]), _floats(case["bias"]), _float(case["temperature"]), node,
			)
			assert_float(Support.max_difference(actual, expected)) \
				.override_failure_message("%s, node %d: %s vs %s" % [case["name"], node, actual, expected]) \
				.is_less_equal(TOLERANCE)
			states[node] = _int(update["new_state"])
		assert_array(states).override_failure_message("%s: replayed final states" % case["name"]) \
			.is_equal(_ints(case["final_states"]))


func test_step_reproduces_the_final_states() -> void:
	for case: Dictionary in _cases:
		var initial: PackedInt32Array = _ints(case["initial_states"])
		var result: PackedInt32Array = TdModel.step(
			_graph(case), initial, 2, _float(case["theta"]), _floats(case["kappa"]),
			_floats(case["relations"]), _floats(case["bias"]), _float(case["temperature"]),
			_float(case["update_probability"]), _ints(case["order"]),
			_floats(case["update_rolls"]), _floats(case["choice_rolls"]),
		)
		assert_array(result).override_failure_message("%s: final states" % case["name"]) \
			.is_equal(_ints(case["final_states"]))


func test_diagnostics_match() -> void:
	for case: Dictionary in _cases:
		var final_states: PackedInt32Array = _ints(case["final_states"])
		assert_array(TdDiagnostics.counts(final_states, 2)).is_equal(_ints(case["counts"]))
		var energy: float = TdDiagnostics.total_energy(
			_graph(case), final_states, 2, _float(case["theta"]), _floats(case["kappa"]),
			_floats(case["relations"]), _floats(case["bias"]),
		)
		assert_float(energy).override_failure_message("%s: total energy %s" % [case["name"], energy]) \
			.is_equal_approx(_float(case["total_energy"]), TOLERANCE)


func _graph(case: Dictionary) -> TdGraph:
	return TdGraph.build(
		_int(case["node_count"]), _ints(case["sources"]), _ints(case["targets"]), _floats(case["weights"])
	)


static func _int(value: Variant) -> int:
	var number: float = value
	return roundi(number)


static func _float(value: Variant) -> float:
	var number: float = value
	return number


static func _ints(value: Variant) -> PackedInt32Array:
	var items: Array = value
	var result: PackedInt32Array = PackedInt32Array()
	for item: Variant in items:
		result.append(_int(item))
	return result


static func _floats(value: Variant) -> PackedFloat64Array:
	var items: Array = value
	var result: PackedFloat64Array = PackedFloat64Array()
	for item: Variant in items:
		result.append(_float(item))
	return result
