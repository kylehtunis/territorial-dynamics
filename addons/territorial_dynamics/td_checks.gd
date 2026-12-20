extends RefCounted
## Internal: input validation shared by the public classes. Not part of the API.
##
## Each check pushes one error naming the function and the bad argument and
## returns false, or returns true when the input is valid.


static func graph(where: String, graph_value: TdGraph) -> bool:
	if graph_value == null:
		push_error("%s: graph must not be null" % where)
		return false
	return true


## Validates F, theta, kappa, relations, bias and temperature. Pass
## [param node_count] for the bias length check.
static func params(
	where: String,
	node_count: int,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
	temperature: float,
) -> bool:
	if not structure(where, node_count, faction_count, theta, kappa, relations, bias):
		return false
	if not is_finite(temperature) or temperature < 0.0:
		push_error("%s: temperature must be finite and >= 0, got %s" % [where, temperature])
		return false
	return true


## Validates every parameter but temperature.
static func structure(
	where: String,
	node_count: int,
	faction_count: int,
	theta: float,
	kappa: PackedFloat64Array,
	relations: PackedFloat64Array,
	bias: PackedFloat64Array,
) -> bool:
	if not factions(where, faction_count):
		return false
	if not (theta >= 0.0 and theta <= 1.0):
		push_error("%s: theta must be in [0, 1], got %s" % [where, theta])
		return false
	if not finite_array(where, "kappa", kappa, faction_count):
		return false
	if not finite_array(where, "relations", relations, faction_count * faction_count):
		return false
	if not finite_array(where, "bias", bias, node_count * faction_count):
		return false
	return true


static func factions(where: String, faction_count: int) -> bool:
	if faction_count < 1:
		push_error("%s: faction_count must be at least 1, got %d" % [where, faction_count])
		return false
	return true


## An array that is either empty (meaning its default) or [param length] long,
## with every value finite.
static func finite_array(
	where: String, name: String, values: PackedFloat64Array, length: int
) -> bool:
	if values.is_empty():
		return true
	if values.size() != length:
		push_error(
			"%s: %s must be empty or %d long, got %d" % [where, name, length, values.size()]
		)
		return false
	for k: int in values.size():
		if not is_finite(values[k]):
			push_error("%s: %s[%d] = %s is not finite" % [where, name, k, values[k]])
			return false
	return true


## Every state in [code][0, 1 + 2F)[/code]. Pass [param node_count] -1 to skip
## the length check.
static func states(
	where: String, values: PackedInt32Array, node_count: int, faction_count: int
) -> bool:
	if node_count >= 0 and values.size() != node_count:
		push_error(
			"%s: states must be %d long (one per node), got %d" % [where, node_count, values.size()]
		)
		return false
	var limit: int = 1 + 2 * faction_count
	for i: int in values.size():
		var s: int = values[i]
		if s < 0 or s >= limit:
			push_error("%s: states[%d] = %d is outside [0, %d)" % [where, i, s, limit])
			return false
	return true


static func node(where: String, node_value: int, node_count: int) -> bool:
	if node_value < 0 or node_value >= node_count:
		push_error("%s: node %d is outside [0, %d)" % [where, node_value, node_count])
		return false
	return true


static func update_probability(where: String, p: float) -> bool:
	if not (p > 0.0 and p <= 1.0):
		push_error("%s: update_probability must be in (0, 1], got %s" % [where, p])
		return false
	return true


static func permutation(where: String, order: PackedInt32Array, node_count: int) -> bool:
	if order.size() != node_count:
		push_error(
			"%s: order must be %d long (a permutation of the nodes), got %d"
			% [where, node_count, order.size()]
		)
		return false
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(node_count)
	for k: int in node_count:
		var i: int = order[k]
		if i < 0 or i >= node_count:
			push_error("%s: order[%d] = %d is outside [0, %d)" % [where, k, i, node_count])
			return false
		if seen[i] != 0:
			push_error("%s: order[%d] = %d repeats a node (order must be a permutation)" % [where, k, i])
			return false
		seen[i] = 1
	return true


static func rolls(where: String, name: String, values: PackedFloat64Array, node_count: int) -> bool:
	if values.size() != node_count:
		push_error("%s: %s must be %d long (one per node), got %d" % [where, name, node_count, values.size()])
		return false
	for k: int in node_count:
		var r: float = values[k]
		if not (r >= 0.0 and r < 1.0):
			push_error("%s: %s[%d] = %s is outside [0, 1)" % [where, name, k, r])
			return false
	return true
