extends Node3D
## Ruang Pemberat (energy trial): a balance beam on a fulcrum with six slots, three per arm at distances 1, 2, 3 from the
## fulcrum (north arm slots 0..2 at 3,2,1; south arm slots 3..5 at 1,2,3). Four stone crates of 2, 3, 4 and 5 kg sit on
## distinct slots. Interacting with a crate moves it to the next FREE slot (wraps), so every position is always reachable
## and nothing can be lost or jammed. Torque of an arm = sum(weight x distance). The beam physically tilts toward the heavier
## arm and a stone board compares both torques in numbers, in two bars and in words. Equal torques open the Gerbang Beban.
## No timer, no damage, no failure state: wrong arrangements simply tilt.
##
## Module-local layout (centre at origin, entry from +z, ALL collision within +/-5.2 m so the flat pad covers it):
##   Beam along z at x=-3.5 (slot z = -3.6,-2.4,-1.2,+1.2,+2.4,+3.6). Crate stands at x=-2.4, same z as the crate's slot.
##   Board (4.7,0,0) facing west. Gerbang (0,1.5,-3.0), artifact (0,0,-4.1).
##
## Interface: setup(player, session), is_solved(), get_artifact(), get_artifact_stand() (world), get_crate_count(),
## get_crate_interactable(i), get_crate_stand(i) (world, CURRENT slot), get_crate_weights(), get_slots() (slot per crate),
## get_torques() ({north, south}), get_press_order() (crate indices, minimal, from the CURRENT slots), press_crate(i),
## get_seal_bodies(). Session key puzzle_progress[&"energy_path"], artifact id &"energy_artifact".

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const Style := preload("res://scripts/objectives/lighthouse_style.gd")

signal solved
signal crate_moved(index: int, slot: int)

const SOLVED_KEY := &"energy_path"
const SLOTS_KEY := &"lighthouse_weight_slots"
const ARTIFACT_ID := &"energy_artifact"
const WEIGHTS: Array[int] = [2, 3, 4, 5]
const SLOT_COUNT := 6
const SLOT_Z: Array[float] = [-3.6, -2.4, -1.2, 1.2, 2.4, 3.6]
const SLOT_ARM: Array[int] = [3, 2, 1, 1, 2, 3]
const START_SLOTS: Array[int] = [0, 1, 2, 3]
const BEAM_X := -3.5
const BEAM_Y := 0.95
const STAND_X := -2.4
const TILT_PER_UNIT := 1.2
const TILT_MAX := 14.0
const MAX_TORQUE := 26.0
const BAR_WIDTH := 3.0
const GATE_Z := -3.0
const ARTIFACT_POS := Vector3(0.0, 0.0, -4.1)

var _session: Node
var _built := false
var _solved := false
var _slots: Array[int] = []
var _crates: Array[Dictionary] = []
var _pivot: Node3D
var _board_text: Label3D
var _bar_north: MeshInstance3D
var _bar_south: MeshInstance3D
var _status_label: Label3D
var _gate_label: Label3D
var _door_bodies: Array[StaticBody3D] = []
var _artifact: Node3D
var _compass: Node3D
var _tilt_tween: Tween


func _ready() -> void:
	_build()
## Partial progress lives in session.puzzle_progress[SLOTS_KEY] (four distinct slot indices 0..5, a fresh copy per write).
func _store_slots() -> void:
	if _session == null:
		return
	var copy: Array = []
	copy.assign(_slots)
	_session.puzzle_progress[SLOTS_KEY] = copy
	_session.status_changed.emit()


func _restore_slots() -> void:
	if _session == null:
		return
	var saved: Variant = _session.puzzle_progress.get(SLOTS_KEY)
	if not (saved is Array) or (saved as Array).size() != WEIGHTS.size():
		return
	var restored: Array[int] = []
	for v in saved:
		if not (v is int or v is float) or int(v) != v or int(v) < 0 or int(v) >= SLOT_COUNT or restored.has(int(v)):
			return
		restored.append(int(v))
	_slots.assign(restored)
	_refresh(false)




func setup(_player: Node3D, session: Node = null) -> void:
	_build()
	_session = Kit.resolve_session(get_tree(), session)
	if _session != null and not _session.status_changed.is_connected(_refresh_compass):
		_session.status_changed.connect(_refresh_compass)
	_restore_slots()
	if Kit.is_progress(_session, SOLVED_KEY) and not _solved:
		_solved = true
		_slots.assign(_solve_from(_slots))
		_refresh(false)
		_apply_solved(false)
	_refresh_compass()


func is_solved() -> bool:
	return _solved


func get_artifact() -> Node3D:
	return _artifact


func get_artifact_stand() -> Vector3:
	return to_global(ARTIFACT_POS + Vector3(0, 0, 1.5))


func get_seal_bodies() -> Array[StaticBody3D]:
	return _door_bodies.duplicate()


func get_crate_count() -> int:
	return _crates.size()


func get_crate_interactable(index: int) -> Node3D:
	return _crates[index]["item"] as Node3D


func get_crate_stand(index: int) -> Vector3:
	return to_global(Vector3(STAND_X, 0.0, SLOT_Z[_slots[index]]))


func get_crate_weights() -> Array[int]:
	return WEIGHTS.duplicate()


func get_slots() -> Array[int]:
	return _slots.duplicate()


## {north, south}: sum of weight x distance per arm.
func get_torques() -> Dictionary:
	return torques(_slots)


## Crate indices to interact with, in order, to reach equal torques from the current slots (fewest presses).
func get_press_order() -> Array[int]:
	return _plan(_slots)["order"]


## Same effect as pressing E on the crate.
func press_crate(index: int) -> bool:
	if _solved or index < 0 or index >= _crates.size():
		return false
	_slots[index] = next_free(_slots, index)
	Kit.play(self, Kit.SFX_STONES)
	_store_slots()
	crate_moved.emit(index, _slots[index])
	_refresh(true)
	var t := torques(_slots)
	if t["north"] == t["south"]:
		_solve()
	return true

# ------------------------------------------------------------------ logic

static func torques(slots: Array) -> Dictionary:
	var north := 0
	var south := 0
	for c in slots.size():
		var value: int = WEIGHTS[c] * SLOT_ARM[int(slots[c])]
		if int(slots[c]) < 3:
			north += value
		else:
			south += value
	return {"north": north, "south": south}


static func next_free(slots: Array, crate: int) -> int:
	for k in range(1, SLOT_COUNT + 1):
		var candidate := (int(slots[crate]) + k) % SLOT_COUNT
		if not slots.has(candidate):
			return candidate
	return int(slots[crate])


static func _balanced(slots: Array) -> bool:
	var t := torques(slots)
	return t["north"] == t["south"]


## Breadth-first search over crate presses: {order, state} of the nearest balanced arrangement.
static func _plan(from: Array) -> Dictionary:
	var start: Array[int] = []
	start.assign(from)
	var parents := {_key(start): [null, -1]}
	var queue: Array = [start]
	var head := 0
	while head < queue.size():
		var state: Array = queue[head]
		head += 1
		if _balanced(state):
			var order: Array[int] = []
			var key := _key(state)
			while parents[key][0] != null:
				order.push_front(int(parents[key][1]))
				key = parents[key][0]
			var goal: Array[int] = []
			goal.assign(state)
			return {"order": order, "state": goal}
		for c in state.size():
			var nxt: Array[int] = []
			nxt.assign(state)
			nxt[c] = next_free(state, c)
			var nk := _key(nxt)
			if not parents.has(nk):
				parents[nk] = [_key(state), c]
				queue.append(nxt)
	return {"order": [] as Array[int], "state": start}


static func _key(state: Array) -> String:
	return ",".join(PackedStringArray(state.map(func(v: Variant) -> String: return str(v))))


func _solve_from(slots: Array) -> Array[int]:
	var result: Array[int] = []
	result.assign(_plan(slots)["state"])
	return result


func _solve() -> void:
	_solved = true
	Kit.mark_progress(_session, SOLVED_KEY)
	_apply_solved(true)
	solved.emit()


func _apply_solved(animate: bool) -> void:
	for body in _door_bodies:
		body.set_deferred(&"collision_layer", 0)
	_gate_label.text = "GERBANG BEBAN TERBUKA"
	_gate_label.modulate = Style.OK
	for i in _door_bodies.size():
		var target_x: float = [-1.9, 1.9][i]
		if animate:
			create_tween().tween_property(_door_bodies[i], "position:x", target_x, 1.2).set_trans(Tween.TRANS_QUAD)
		else:
			_door_bodies[i].position.x = target_x
	if animate:
		Kit.play(self, Kit.SFX_SPELL)
		Kit.play(self, Kit.SFX_LOCK)
	_say("Neraca seimbang! Gerbang Beban terbuka - ambil artefak.", Style.OK)
	_refresh(false)


func _say(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.modulate = color


func _refresh_compass() -> void:
	if _compass == null:
		return
	var collected: bool = _session != null and _session.is_collected(ARTIFACT_ID)
	_compass.set_meta(&"done", collected)
	_compass.set_meta(&"hint", "Gerbang Beban terbuka - ambil artefak" if _solved else "Susun kotak agar torsi Utara sama dengan Selatan")


func _refresh(animate: bool) -> void:
	var t := torques(_slots)
	var north: int = t["north"]
	var south: int = t["south"]
	var diff := south - north
	var tilt := clampf(diff * TILT_PER_UNIT, -TILT_MAX, TILT_MAX)
	if _tilt_tween != null and _tilt_tween.is_valid():
		_tilt_tween.kill()
	if animate and is_inside_tree():
		_tilt_tween = create_tween()
		_tilt_tween.tween_property(_pivot, "rotation_degrees:x", tilt, 0.5).set_trans(Tween.TRANS_QUAD)
	else:
		_pivot.rotation_degrees.x = tilt
	for c in _crates.size():
		var crate := _crates[c]
		(crate["holder"] as Node3D).position = Vector3(0, 0.42, SLOT_Z[_slots[c]])
		(crate["item"] as Node3D).position = Vector3(0, 0.42, SLOT_Z[_slots[c]])
	_bar_north.scale.x = maxf(0.02, north / MAX_TORQUE * BAR_WIDTH)
	_bar_south.scale.x = maxf(0.02, south / MAX_TORQUE * BAR_WIDTH)
	_bar_north.position.x = -1.5 + _bar_north.scale.x * 0.5
	_bar_south.position.x = -1.5 + _bar_south.scale.x * 0.5
	var verdict := "SEIMBANG" if diff == 0 else "Selisih %d: condong ke %s" % [absi(diff), "Selatan" if diff > 0 else "Utara"]
	_board_text.text = "NERACA MERCUSUAR\nUtara: %d\nSelatan: %d\n%s" % [north, south, verdict]
	_board_text.modulate = Style.OK if diff == 0 else Style.TEXT
	if not _solved:
		_say("Utara %d  |  Selatan %d  -  %s" % [north, south, "seimbang" if diff == 0 else ("Selatan lebih berat" if diff > 0 else "Utara lebih berat")], Style.TEXT)

# ------------------------------------------------------------------ construction

func _build() -> void:
	if _built:
		return
	_built = true
	_slots.assign(START_SLOTS)
	_build_ruins()
	_build_alcove()
	_build_balance()
	_build_board()
	_build_signs()
	_refresh(false)
	Style.trim_shadows(self)
	_compass = Style.compass(self, "CompassMarker", Vector3(0, 1.0, 0), "Ruang Pemberat", "Susun kotak agar torsi Utara sama dengan Selatan", ARTIFACT_ID)


func _build_ruins() -> void:
	Kit.tile_floor(self, -Style.PAD, Style.PAD, -Style.PAD, Style.PAD, 0.02, false)
	Kit.dungeon(self, "rubble_large", Vector3(3.8, 0, -3.8), 40.0, 0.6)
	Kit.dungeon(self, "rubble_half", Vector3(0.8, 0, 3.6), 120.0, 0.6)


func _build_alcove() -> void:
	var wall := Style.stone(true)
	Kit.box_body(self, "AlcoveWest", Vector3(-1.4, 1.6, -4.1), Vector3(0.6, 3.2, 2.0), wall)
	Kit.box_body(self, "AlcoveEast", Vector3(1.4, 1.6, -4.1), Vector3(0.6, 3.2, 2.0), wall)
	Kit.box_body(self, "AlcoveBack", Vector3(0, 1.6, -4.95), Vector3(3.4, 3.2, 0.3), wall)
	Kit.box_mesh(self, "GateLintel", Vector3(0, 3.35, GATE_Z), Vector3(3.4, 0.5, 0.5), Style.stone())
	var door_mat := Kit.material(Style.SEA_DEEP, 0.9, 0.85)
	for side in [-1.0, 1.0]:
		var door := Kit.box_body(self, "Door%s" % ("West" if side < 0 else "East"), Vector3(side * 0.55, 1.5, GATE_Z), Vector3(1.1, 3.0, 0.3), door_mat)
		Kit.box_mesh(door, "Glow", Vector3(-side * 0.45, 0, 0.17), Vector3(0.1, 2.6, 0.05), Kit.material(Style.AMBER, 2.4))
		_door_bodies.append(door)
	_gate_label = Kit.label(self, "GERBANG BEBAN TERKUNCI", Vector3(0, 4.1, GATE_Z), 40, 0.006, Style.SEA, true)
	_gate_label.name = "GateLabel"
	_artifact = Style.artifact(self, ARTIFACT_ID, "Artefak Ruang Pemberat", ARTIFACT_POS)


func _build_balance() -> void:
	var stone := Style.stone()
	var brass := Kit.material(Style.BRASS, 0.0, 1.0, 0.4)
	Kit.cylinder_body(self, "Fulcrum", Vector3(BEAM_X, 0.45, 0.0), 0.4, 0.9, Style.stone(true))
	_pivot = Node3D.new()
	_pivot.name = "BeamPivot"
	_pivot.position = Vector3(BEAM_X, BEAM_Y, 0.0)
	add_child(_pivot)
	Kit.box_mesh(_pivot, "Beam", Vector3.ZERO, Vector3(0.9, 0.16, 8.6), stone)
	Kit.box_mesh(_pivot, "BeamTrim", Vector3(0, 0.1, 0), Vector3(0.12, 0.04, 8.6), brass)
	Kit.box_mesh(_pivot, "ZeroMark", Vector3(0, 0.1, 0), Vector3(0.9, 0.05, 0.1), Kit.material(Style.AMBER, 2.0))
	for s in SLOT_COUNT:
		Kit.box_mesh(_pivot, "Slot%d" % s, Vector3(0, 0.09, SLOT_Z[s]), Vector3(0.8, 0.03, 0.8), Kit.material(Style.STONE_DARK))
		Style.tag(_pivot, "jarak %d" % SLOT_ARM[s], Vector3(-0.75, 0.2, SLOT_Z[s]), 26, Style.AMBER)
	Style.tag(_pivot, "UTARA", Vector3(0, 1.8, -4.0), 40, Style.TEXT)
	Style.tag(_pivot, "SELATAN", Vector3(0, 1.8, 4.0), 40, Style.TEXT)
	var crate_mat := Kit.material(Style.STONE.lerp(Style.SEA, 0.2), 0.0, 1.0, 0.7)
	for c in WEIGHTS.size():
		var holder := Node3D.new()
		holder.name = "Crate%d" % c
		_pivot.add_child(holder)
		var size := 0.5 + WEIGHTS[c] * 0.05
		Kit.box_mesh(holder, "Block", Vector3(0, size * 0.5 - 0.3, 0), Vector3(size, size, size), crate_mat)
		Kit.box_mesh(holder, "Band", Vector3(0, size * 0.5 - 0.3, 0), Vector3(size + 0.04, 0.1, size + 0.04), brass)
		Style.tag(holder, "%d kg" % WEIGHTS[c], Vector3(0, size + 0.15, 0), 36, Style.AMBER)
		var item := Kit.interactable(_pivot, "Crate%d_Interact" % c, Vector3.ZERO, "", 0.2)
		item.prompt_callable = _crate_prompt.bind(c)
		item.enabled_callable = _crate_enabled
		item.interact_callable = _crate_interact.bind(c)
		_crates.append({"item": item, "holder": holder})
	_status_label = Style.tag(self, "", Vector3(0, 4.7, 3.2), 38, Style.TEXT)
	_status_label.name = "StatusLabel"


func _build_board() -> void:
	var holder := Style.sign_board(self, "Board", Vector3(4.7, 0, 0.0), -90.0, Vector2(3.6, 2.6), "", 34)
	_board_text = holder.get_node(^"Text") as Label3D
	_board_text.position.y = 1.75
	_board_text.name = "BoardText"
	_bar_north = Kit.box_mesh(holder, "BarNorth", Vector3(0, 0.62, 0.15), Vector3(1.0, 0.2, 0.06), Kit.material(Style.AMBER, 2.0))
	_bar_south = Kit.box_mesh(holder, "BarSouth", Vector3(0, 0.30, 0.15), Vector3(1.0, 0.2, 0.06), Kit.material(Style.SEA, 2.0))
	Kit.label(holder, "U", Vector3(-1.65, 0.62, 0.16), 30, 0.006, Style.TEXT)
	Kit.label(holder, "S", Vector3(-1.65, 0.30, 0.16), 30, 0.006, Style.TEXT)


func _build_signs() -> void:
	Style.sign_board(self, "SignRules", Vector3(3.0, 0, 4.5), 0.0, Vector2(3.6, 2.7),
		"RUANG PEMBERAT\nTorsi = berat x jarak.\nTekan kotak: pindah ke\nslot kosong berikutnya.\nBuat torsi Utara = Selatan.", 30)
	Style.sign_board(self, "SignName", Vector3(4.8, 0, -3.4), -90.0, Vector2(3.0, 1.2),
		"RUANG PEMBERAT\nTanjung Mercusuar", 38, Style.AMBER)


func _crate_prompt(index: int) -> String:
	var slot := _slots[index]
	return "Geser Kotak %d kg (%s, jarak %d)" % [WEIGHTS[index], "Utara" if slot < 3 else "Selatan", SLOT_ARM[slot]]


func _crate_enabled(_player: Node) -> bool:
	return not _solved


func _crate_interact(_player: Node, index: int) -> bool:
	return press_crate(index)
