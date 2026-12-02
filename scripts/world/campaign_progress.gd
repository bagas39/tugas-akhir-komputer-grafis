extends RefCounted
## Campaign identity rules, kept apart from the save codec so island content can grow without touching file validation.
## An island is "implemented" only once real content ships; saves can never name an unimplemented island as active.
## Island N (N >= 2) is entered from cleared islands 1..N-1; a v4 save carries each as completed_island_sessions[str(i)].

const TUTORIAL := 0
const FIRST_ISLAND := 1
## Highest island with real content. Raise together with its content and (if the chain deepens) the save format.
const LAST_IMPLEMENTED := 3
## Island whose clear additionally requires the lit lighthouse beacon (`lighthouse_beacon_lit`).
const LIGHTHOUSE_ISLAND := 3
## Highest active island a v1-v3 save may carry (they only ever held one cleared predecessor).
const LAST_LEGACY_ISLAND := 2


static func is_implemented(island: int) -> bool:
	return island >= FIRST_ISLAND and island <= LAST_IMPLEMENTED


## Active-island values a save may carry: the tutorial (0) or an implemented island.
static func is_valid_active(active: int) -> bool:
	return active == TUTORIAL or is_implemented(active)


## True when entering `island` needs cleared predecessor sessions in the save.
static func needs_cleared_predecessor(island: int) -> bool:
	return island > FIRST_ISLAND


## Islands that must be cleared (in order) before `active` can be the active island: [1 .. active-1].
static func predecessor_islands(active: int) -> Array[int]:
	var out: Array[int] = []
	for i in range(FIRST_ISLAND, active):
		out.append(i)
	return out


## Highest island unlocked by a validated save (tutorial-only = 0). The next island counts only when implemented.
static func highest_unlocked(active: int, current_cleared: bool) -> int:
	if active == TUTORIAL:
		return TUTORIAL
	if current_cleared and is_implemented(active + 1):
		return active + 1
	return active


## Structural identity check of a save's campaign fields (session contents and the completed-session prefix are
## validated by the codec).
static func identity_valid(version: int, active: int, tutorial_step: int, at_map: bool, max_version: int) -> bool:
	if version < 1 or version > max_version or not is_valid_active(active):
		return false
	if version < 4 and active > LAST_LEGACY_ISLAND:
		return false
	if tutorial_step < 0 or tutorial_step > 2:
		return false
	if (version == 1 and active != FIRST_ISLAND) or (version < 3 and (active == TUTORIAL or at_map)):
		return false
	return not ((active == TUTORIAL and at_map) or (active != TUTORIAL and tutorial_step != 0))
