extends GdUnitTestSuite
## Every check of TdModel's inputs fails as documented: it pushes an error
## naming the function and the bad argument, and returns an empty array.

const Support = preload("res://tests/support/td_test_support.gd")

var _graph: TdGraph
var _states: PackedInt32Array


func before_test() -> void:
	# Three nodes, two factions.
	_graph = Support.graph_from(3, [Vector3(0, 1, 1.0), Vector3(1, 2, 1.0), Vector3(2, 0, 1.0)])
	_states = PackedInt32Array([0, 1, 4])


# Valid arguments for every function; each test overrides some of them.
func _args() -> Dictionary:
	return {
		"graph": _graph,
		"states": _states,
		"faction_count": 2,
		"theta": 0.5,
		"kappa": PackedFloat64Array(),
		"relations": PackedFloat64Array(),
		"bias": PackedFloat64Array(),
		"temperature": 1.0,
		"node": 0,
		"update_probability": 1.0,
		"order": PackedInt32Array([2, 0, 1]),
		"update_rolls": PackedFloat64Array([0.1, 0.2, 0.3]),
		"choice_rolls": PackedFloat64Array([0.4, 0.5, 0.6]),
	}


func test_valid_arguments_succeed() -> void:
	var args: Dictionary = _args()
	assert_array(_invoke("probabilities", args)).has_size(5)
	assert_array(_invoke("probabilities_all", args)).has_size(15)
	assert_array(_invoke("step", args)).has_size(3)


func test_rejects_null_graph() -> void:
	await _assert_all_fail({"graph": null}, "graph must not be null")


func test_rejects_faction_count_below_one() -> void:
	await _assert_all_fail({"faction_count": 0}, "faction_count must be at least 1, got 0")


func test_rejects_theta_outside_unit_interval() -> void:
	await _assert_all_fail({"theta": 1.5}, "theta must be in [0, 1], got 1.5")
	await _assert_all_fail({"theta": -0.25}, "theta must be in [0, 1], got -0.25")
	await _assert_all_fail({"theta": NAN}, "theta must be in [0, 1], got nan")


func test_rejects_bad_kappa() -> void:
	await _assert_all_fail({"kappa": PackedFloat64Array([0.5])}, "kappa must be empty or 2 long, got 1")
	await _assert_all_fail({"kappa": PackedFloat64Array([0.5, INF])}, "kappa[1] = inf is not finite")


func test_rejects_bad_relations() -> void:
	await _assert_all_fail(
		{"relations": PackedFloat64Array([1.0, 1.0, 1.0])}, "relations must be empty or 4 long, got 3"
	)
	await _assert_all_fail(
		{"relations": PackedFloat64Array([NAN, 1.0, 1.0, 1.0])}, "relations[0] = nan is not finite"
	)


func test_rejects_non_finite_relation_on_the_diagonal() -> void:
	await _assert_all_fail(
		{"relations": PackedFloat64Array([1.0, 1.0, 1.0, -INF])}, "relations[3] = -inf is not finite"
	)


func test_rejects_bad_bias() -> void:
	await _assert_all_fail({"bias": Support.filled(5, 0.0)}, "bias must be empty or 6 long, got 5")
	var bias: PackedFloat64Array = Support.filled(6, 0.0)
	bias[4] = INF
	await _assert_all_fail({"bias": bias}, "bias[4] = inf is not finite")


func test_rejects_bad_temperature() -> void:
	await _assert_all_fail({"temperature": -1.0}, "temperature must be finite and >= 0, got -1.0")
	await _assert_all_fail({"temperature": INF}, "temperature must be finite and >= 0, got inf")
	await _assert_all_fail({"temperature": NAN}, "temperature must be finite and >= 0, got nan")


func test_rejects_bad_states() -> void:
	await _assert_all_fail(
		{"states": PackedInt32Array([0, 1])}, "states must be 3 long (one per node), got 2"
	)
	await _assert_all_fail({"states": PackedInt32Array([0, 5, 1])}, "states[1] = 5 is outside [0, 5)")
	await _assert_all_fail({"states": PackedInt32Array([0, 1, -1])}, "states[2] = -1 is outside [0, 5)")


func test_probabilities_rejects_node_out_of_range() -> void:
	await _assert_fails("probabilities", {"node": 3}, "node 3 is outside [0, 3)")
	await _assert_fails("probabilities", {"node": -1}, "node -1 is outside [0, 3)")


func test_step_rejects_bad_update_probability() -> void:
	for p: float in [0.0, -0.5, 1.5]:
		await _assert_fails("step", {"update_probability": p}, "update_probability must be in (0, 1], got %s" % p)
	await _assert_fails("step", {"update_probability": NAN}, "update_probability must be in (0, 1], got nan")


func test_step_rejects_order_that_is_not_a_permutation() -> void:
	await _assert_fails(
		"step", {"order": PackedInt32Array([0, 1])}, "order must be 3 long (a permutation of the nodes), got 2"
	)
	await _assert_fails("step", {"order": PackedInt32Array([0, 3, 1])}, "order[1] = 3 is outside [0, 3)")
	await _assert_fails(
		"step", {"order": PackedInt32Array([2, 0, 2])}, "order[2] = 2 repeats a node (order must be a permutation)"
	)


func test_step_rejects_bad_rolls() -> void:
	for name: String in ["update_rolls", "choice_rolls"]:
		await _assert_fails(
			"step", {name: PackedFloat64Array([0.1, 0.2])}, "%s must be 3 long (one per node), got 2" % name
		)
		await _assert_fails(
			"step", {name: PackedFloat64Array([0.1, 1.0, 0.2])}, "%s[1] = 1.0 is outside [0, 1)" % name
		)
		await _assert_fails(
			"step", {name: PackedFloat64Array([-0.1, 0.5, 0.2])}, "%s[0] = -0.1 is outside [0, 1)" % name
		)
		await _assert_fails(
			"step", {name: PackedFloat64Array([0.1, 0.5, NAN])}, "%s[2] = nan is outside [0, 1)" % name
		)


func _assert_all_fail(overrides: Dictionary, message: String) -> void:
	for function_name: String in ["probabilities", "probabilities_all", "step"]:
		await _assert_fails(function_name, overrides, message)


func _assert_fails(function_name: String, overrides: Dictionary, message: String) -> void:
	var args: Dictionary = _args()
	args.merge(overrides, true)
	var results: Array = []
	await assert_error(func() -> void: results.append(_invoke(function_name, args))) \
		.is_push_error("TdModel.%s: %s" % [function_name, message])
	assert_int(results.size()).is_equal(1)
	assert_array(results[0]).override_failure_message(
		"TdModel.%s returned %s, expected an empty array" % [function_name, results[0]]
	).is_empty()


# Calls a TdModel function with its arguments taken from args by name, in its
# documented order.
func _invoke(function_name: String, args: Dictionary) -> Variant:
	var names: Array[String] = [
		"graph", "states", "faction_count", "theta", "kappa", "relations", "bias", "temperature"
	]
	match function_name:
		"probabilities":
			names.append("node")
		"step":
			names.append_array(["update_probability", "order", "update_rolls", "choice_rolls"])
	var values: Array = []
	for name: String in names:
		values.append(args[name])
	return Callable(TdModel, function_name).callv(values)
