class_name TdState
extends RefCounted
## Helpers to build and inspect node states, so host code never depends on the
## integer layout.
##
## With F factions a state is an integer in [code][0, 1 + 2F)[/code]:
## [constant FACTIONLESS] is 0, faction [code]f[/code] (counting from 0) is
## Strong at [code]1 + 2f[/code] and Weak at [code]2 + 2f[/code]. This is the
## candidate order: every probability vector and count lists states in it.
##
## Functions that return an integer return -1 on bad input, and those that
## return a bool return [code]false[/code]; both also push an error, which is
## what tells a failure apart from a factionless -1.

## The factionless state.
const FACTIONLESS: int = 0


## The state of [param faction] with the given strength.
static func make(faction_count: int, faction: int, strong: bool) -> int:
	if not _check_faction_count("make", faction_count):
		return -1
	if faction < 0 or faction >= faction_count:
		push_error("TdState.make: faction %d is outside [0, %d)" % [faction, faction_count])
		return -1
	return 1 + 2 * faction + (0 if strong else 1)


## The faction holding [param state], or -1 for the factionless state.
static func faction_of(faction_count: int, state: int) -> int:
	if not _check_state("faction_of", faction_count, state):
		return -1
	if state == FACTIONLESS:
		return -1
	@warning_ignore("integer_division")
	return (state - 1) / 2


## Whether [param state] is a Strong hold.
static func is_strong(faction_count: int, state: int) -> bool:
	if not _check_state("is_strong", faction_count, state):
		return false
	return state != FACTIONLESS and (state - 1) % 2 == 0


## Whether [param state] is a Weak hold.
static func is_weak(faction_count: int, state: int) -> bool:
	if not _check_state("is_weak", faction_count, state):
		return false
	return state != FACTIONLESS and (state - 1) % 2 == 1


## The number of candidate states, [code]1 + 2F[/code].
static func candidate_count(faction_count: int) -> int:
	if not _check_faction_count("candidate_count", faction_count):
		return -1
	return 1 + 2 * faction_count


## Every state in candidate order: [code][0, 1, ..., 2F][/code]. Empty (with an
## error) if [param faction_count] is below 1.
static func candidate_order(faction_count: int) -> PackedInt32Array:
	if not _check_faction_count("candidate_order", faction_count):
		return PackedInt32Array()
	var order: PackedInt32Array = PackedInt32Array()
	order.resize(1 + 2 * faction_count)
	for s: int in order.size():
		order[s] = s
	return order


static func _check_faction_count(function_name: String, faction_count: int) -> bool:
	if faction_count < 1:
		push_error("TdState.%s: faction_count must be at least 1, got %d" % [function_name, faction_count])
		return false
	return true


static func _check_state(function_name: String, faction_count: int, state: int) -> bool:
	if not _check_faction_count(function_name, faction_count):
		return false
	if state < 0 or state >= 1 + 2 * faction_count:
		push_error(
			"TdState.%s: state %d is outside [0, %d)" % [function_name, state, 1 + 2 * faction_count]
		)
		return false
	return true
