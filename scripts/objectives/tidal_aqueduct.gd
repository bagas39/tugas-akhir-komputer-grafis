extends Node3D
## Akuaduk (summit trial): a physical parkour climb along an aqueduct. East ramp (15 deg) -> platform P1 -> four short
## jumps (each gap <= 2.0 m, rise <= 0.7 m; player jump = 1.33 m high) across P2, P3, P4 + a 1.2 m wide beam -> summit block
## with the artifact 4.5 m above the ground (out of reach from the floor). A valve at the summit lowers a persistent 21 deg
## return ramp (shortcut) back to the ground.
##
## Module-local layout (centre at origin, entry from +z, all collision within +/-10.5 m; the ground lane x -1.5..1.5 only
## has platform P4 overhead at y>=3.4):
##   Start (8,0,9.5). R1 ramp (8,0,9.5)->(8,1.8,3). P1 x[6.5,9.5] z[-1.5,3] top 1.8. P2 x[6.5,9.5] z[-6,-3.5] top 2.5.
##   P3 x[2.2,4.7] top 3.2. P4 x[-2.1,0.4] top 3.9. Beam x[-5,-2.1] z[-5.35,-4.15] top 3.9. Summit x[-10,-6.6] z[-8.5,-1.5] top 4.5.
##   Return ramp (-8.6,4.5,-1.5)->(-8.6,0,10), width 2.6, closed until the valve at (-7.2,4.5,-2.6) is turned.
##
## Interface: setup(player, session), is_solved() (artifact collected), get_artifact(), get_artifact_stand() (world),
## get_route_waypoints() (LOCAL, in order), get_jump_segments() (LOCAL {from,to}), get_shortcut_waypoints() (LOCAL),
## get_shortcut_lever(), is_shortcut_open(), open_shortcut(), get_shortcut_body(), get_exit_point() (world),
## get_platforms(), validate_route(). Session keys puzzle_progress[&"summit_shortcut"], artifact id &"summit_artifact".

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const Style := preload("res://scripts/objectives/tidal_style.gd")

signal shortcut_opened

const SHORTCUT_KEY := &"summit_shortcut"
const ARTIFACT_ID := &"summit_artifact"
const MAX_GAP := 2.4
const MAX_RISE := 0.9
const MAX_SLOPE_DEG := 22.5
const SLAB := 0.5

const RAMP_BOTTOM := Vector3(8.0, 0.0, 9.5)
const RAMP_TOP := Vector3(8.0, 1.8, 3.0)
const RAMP_WIDTH := 3.0
const RETURN_TOP := Vector3(-8.6, 4.5, -1.5)
const RETURN_BOTTOM := Vector3(-8.6, 0.0, 10.0)
const RETURN_WIDTH := 2.6
const ARTIFACT_POS := Vector3(-8.7, 4.5, -6.2)
const ARTIFACT_STAND := Vector3(-7.7, 4.5, -5.2)
const LEVER_POS := Vector3(-7.2, 4.5, -2.6)
const LEVER_STAND := Vector3(-8.0, 4.5, -3.4)
const EXIT_POINT := Vector3(0.0, 0.0, -12.0)

## Walkable top surfaces reached by jumping (id, rect, top height).
const PLATFORMS: Array[Dictionary] = [
	{"id": "P1", "x0": 6.5, "x1": 9.5, "z0": -1.5, "z1": 3.0, "top": 1.8},
	{"id": "P2", "x0": 6.5, "x1": 9.5, "z0": -6.0, "z1": -3.5, "top": 2.5},
	{"id": "P3", "x0": 2.2, "x1": 4.7, "z0": -6.0, "z1": -3.5, "top": 3.2},
	{"id": "P4", "x0": -2.1, "x1": 0.4, "z0": -6.0, "z1": -3.5, "top": 3.9},
	{"id": "Beam", "x0": -5.0, "x1": -2.1, "z0": -5.35, "z1": -4.15, "top": 3.9},
	{"id": "Summit", "x0": -10.0, "x1": -6.6, "z0": -8.5, "z1": -1.5, "top": 4.5},
]
const WAYPOINTS: Array[Vector3] = [
	Vector3(8.0, 0.0, 9.5), Vector3(8.0, 1.8, 3.0), Vector3(8.0, 1.8, -1.2),
	Vector3(8.0, 2.5, -3.8), Vector3(6.7, 2.5, -4.75),
	Vector3(4.5, 3.2, -4.75), Vector3(2.4, 3.2, -4.75),
	Vector3(0.2, 3.9, -4.75), Vector3(-4.8, 3.9, -4.75),
	Vector3(-6.8, 4.5, -4.75), Vector3(-7.7, 4.5, -5.2),
]
## Indices into WAYPOINTS: [takeoff, landing] pairs that need a jump.
const JUMP_PAIRS: Array[Vector2i] = [Vector2i(2, 3), Vector2i(4, 5), Vector2i(6, 7), Vector2i(8, 9)]

var _session: Node
var _built := false
var _open := false
var _artifact: Node3D
var _lever: Node3D
var _lever_handle: Node3D
var _lever_label: Label3D
var _return_ramp: StaticBody3D
var _foot_label: Label3D
var _status_label: Label3D
var _compass: Node3D
var _return_mat: StandardMaterial3D
var _return_pad_mat: StandardMaterial3D


func _ready() -> void:
	_build()


func setup(_player: Node3D, session: Node = null) -> void:
	_build()
	_session = Kit.resolve_session(get_tree(), session)
	if _session != null and not _session.status_changed.is_connected(_refresh_compass):
		_session.status_changed.connect(_refresh_compass)
	if Kit.is_progress(_session, SHORTCUT_KEY) and not _open:
		_set_open(false)
	_refresh_compass()


## True once the artifact was collected.
func is_solved() -> bool:
	return _session != null and _session.is_collected(ARTIFACT_ID)


func get_artifact() -> Node3D:
	return _artifact


func get_artifact_stand() -> Vector3:
	return to_global(ARTIFACT_STAND)


func get_route_waypoints() -> Array[Vector3]:
	return WAYPOINTS.duplicate()


func get_jump_segments() -> Array[Dictionary]:
	var segments: Array[Dictionary] = []
	for pair in JUMP_PAIRS:
		segments.append({"from": WAYPOINTS[pair.x], "to": WAYPOINTS[pair.y]})
	return segments


## Return route on the opened ramp: summit edge, then ground.
func get_shortcut_waypoints() -> Array[Vector3]:
	return [LEVER_STAND, RETURN_TOP + Vector3(0, 0, 0.5), RETURN_BOTTOM + Vector3(0, 0, -0.5)]


func get_shortcut_lever() -> Node3D:
	return _lever


func get_shortcut_stand() -> Vector3:
	return to_global(LEVER_STAND)


func get_shortcut_body() -> StaticBody3D:
	return _return_ramp


func is_shortcut_open() -> bool:
	return _open


## Ground point leaving the module toward the boss.
func get_exit_point() -> Vector3:
	return to_global(EXIT_POINT)


func get_platforms() -> Array[Dictionary]:
	return PLATFORMS.duplicate(true)


func open_shortcut() -> bool:
	if _open:
		return false
	Kit.mark_progress(_session, SHORTCUT_KEY)
	_set_open(true)
	shortcut_opened.emit()
	return true


## Checks gap/rise/slope limits of every jump and ramp. {ok, max_gap, max_rise, max_slope_deg, issues}.
func validate_route() -> Dictionary:
	var issues: Array[String] = []
	var max_gap := 0.0
	var max_rise := 0.0
	for i in PLATFORMS.size() - 1:
		var a := PLATFORMS[i]
		var b := PLATFORMS[i + 1]
		var dx := maxf(0.0, maxf(float(a["x0"]) - float(b["x1"]), float(b["x0"]) - float(a["x1"])))
		var dz := maxf(0.0, maxf(float(a["z0"]) - float(b["z1"]), float(b["z0"]) - float(a["z1"])))
		var gap := sqrt(dx * dx + dz * dz)
		var rise := float(b["top"]) - float(a["top"])
		max_gap = maxf(max_gap, gap)
		max_rise = maxf(max_rise, rise)
		if gap > MAX_GAP:
			issues.append("gap %s->%s %.2f" % [a["id"], b["id"], gap])
		if rise > MAX_RISE:
			issues.append("rise %s->%s %.2f" % [a["id"], b["id"], rise])
	var slope := maxf(_slope_deg(RAMP_BOTTOM, RAMP_TOP), _slope_deg(RETURN_BOTTOM, RETURN_TOP))
	if slope > MAX_SLOPE_DEG:
		issues.append("slope %.1f" % slope)
	return {"ok": issues.is_empty(), "max_gap": max_gap, "max_rise": max_rise, "max_slope_deg": slope, "issues": issues}


func _slope_deg(bottom: Vector3, top: Vector3) -> float:
	var run := Vector2(top.x - bottom.x, top.z - bottom.z).length()
	return rad_to_deg(atan2(top.y - bottom.y, run))

# ------------------------------------------------------------------ logic

func _set_open(animate: bool) -> void:
	_open = true
	_return_ramp.visible = true
	_return_ramp.collision_layer = Kit.WORLD_LAYER
	_lever_handle.rotation_degrees.z = -55.0
	_lever_label.text = "KATUP TERBUKA"
	Kit.set_glow(_return_mat, Style.TEAL, 2.4)
	Kit.set_glow(_return_pad_mat, Style.TEAL, 0.7)
	_lever_label.modulate = Color(0.6, 1.0, 0.7)
	_foot_label.text = "JALAN PULANG TERBUKA"
	_foot_label.modulate = Color(0.6, 1.0, 0.7)
	if animate:
		Kit.play(self, Kit.SFX_LOCK)
		Kit.play(self, Kit.SFX_SPELL)
		_say("Katup terbuka! Tanjakan pulang turun ke tanah.", Color(0.6, 1.0, 0.7))
	_refresh_compass()


func _say(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.modulate = color


func _refresh_compass() -> void:
	if _compass == null:
		return
	var collected := is_solved()
	_compass.set_meta(&"done", collected)
	_compass.set_meta(&"hint", "Artefak diambil" if collected else "Panjat akuaduk lewat tanjakan timur dan lompati celah")

# ------------------------------------------------------------------ construction

func _build() -> void:
	if _built:
		return
	_built = true
	_build_decor()
	_build_route()
	_build_summit()
	_build_return_ramp()
	_build_signs()
	Style.trim_shadows(self)
	_compass = Style.compass(self, "CompassMarker", Vector3(0, 1.0, 0), "Akuaduk", "Panjat akuaduk lewat tanjakan timur dan lompati celah", ARTIFACT_ID)


func _build_decor() -> void:
	Kit.tile_floor(self, -10.0, 10.0, -10.0, 10.0, 0.0, false)
	Kit.dungeon(self, "rubble_large", Vector3(-4.5, 0, 6.5), 70.0, 0.8)
	Kit.dungeon(self, "rubble_half", Vector3(4.5, 0, 7.5), 10.0)
	Kit.dungeon(self, "barrel_large", Vector3(5.2, 0, 3.0))
	Kit.cylinder_body(self, "BarrelCollision", Vector3(5.2, 0.6, 3.0), 0.5, 1.2)
	# Aqueduct channel: stone pipe on pillars behind the route, with a glowing water line.
	var stone := Style.stone()
	var stone_dark := Style.stone(true)
	Style.pipe(self, "Channel", Vector3(9.8, 5.0, -7.6), Vector3(-6.6, 5.0, -7.6), 0.62, stone)
	Style.pipe(self, "ChannelWater", Vector3(9.8, 5.55, -7.6), Vector3(-6.6, 5.55, -7.6), 0.14, Kit.material(Style.TEAL, 2.4))
	for x in [8.2, 3.5, -2.4]:
		Kit.cylinder_body(self, "ChannelPillar", Vector3(x, 2.2, -7.6), 0.45, 4.4, stone_dark)
		Kit.box_mesh(self, "PillarCap", Vector3(x, 4.5, -7.6), Vector3(1.4, 0.3, 1.4), stone)
	# Two corner pillars flank the start.
	Style.corner_pillar(self, Vector3(10.0, 0, 9.5))
	Style.corner_pillar(self, Vector3(-10.0, 0, 9.5))


func _build_route() -> void:
	var stone := Style.stone()
	var stone_dark := Style.stone(true)
	Kit.ramp(self, "RampStart", RAMP_BOTTOM, RAMP_TOP, RAMP_WIDTH, 0.5, stone)
	Kit.box_mesh(self, "RampGlowL", Vector3(8.0 - 1.45, 0.9, 6.25), Vector3(0.08, 0.03, 6.8), Kit.material(Style.TEAL, 2.0), 0.0).rotation_degrees.x = rad_to_deg(atan2(1.8, 6.5))
	Kit.box_mesh(self, "RampGlowR", Vector3(8.0 + 1.45, 0.9, 6.25), Vector3(0.08, 0.03, 6.8), Kit.material(Style.TEAL, 2.0), 0.0).rotation_degrees.x = rad_to_deg(atan2(1.8, 6.5))
	for plat in PLATFORMS:
		if plat["id"] == "Summit":
			continue
		var w: float = float(plat["x1"]) - float(plat["x0"])
		var d: float = float(plat["z1"]) - float(plat["z0"])
		var cx: float = (float(plat["x0"]) + float(plat["x1"])) * 0.5
		var cz: float = (float(plat["z0"]) + float(plat["z1"])) * 0.5
		var top: float = plat["top"]
		Kit.box_body(self, "Platform%s" % plat["id"], Vector3(cx, top - SLAB * 0.5, cz), Vector3(w, SLAB, d), stone)
		var glow := Kit.material(Style.GOLD if plat["id"] == "Beam" else Style.TEAL, 2.2)
		Kit.box_mesh(self, "Edge%sA" % plat["id"], Vector3(cx, top + 0.015, float(plat["z0"]) + 0.07), Vector3(w, 0.03, 0.1), glow)
		Kit.box_mesh(self, "Edge%sB" % plat["id"], Vector3(cx, top + 0.015, float(plat["z1"]) - 0.07), Vector3(w, 0.03, 0.1), glow)
	# Jump lips: gold marks where to take off, teal where to land (the long-side strips above only outline the slab).
	for lip in [["P2", "x0", true], ["P3", "x1", false], ["P3", "x0", true], ["P4", "x1", false], ["Beam", "x0", true]]:
		for plat in PLATFORMS:
			if plat["id"] != lip[0]:
				continue
			var lip_x: float = float(plat[lip[1]]) + (0.07 if lip[1] == "x0" else -0.07)
			var lip_d: float = float(plat["z1"]) - float(plat["z0"])
			var lip_mat := Kit.material(Style.GOLD if lip[2] else Style.TEAL, 2.4)
			Kit.box_mesh(self, "Lip%s%s" % [lip[0], lip[1]], Vector3(lip_x, float(plat["top"]) + 0.02, (float(plat["z0"]) + float(plat["z1"])) * 0.5), Vector3(0.1, 0.03, lip_d), lip_mat)
	# Piers hold the platforms up (kept off the ground lane x -1.5..1.5).
	for spec in [[7.2, -0.9, 1.8], [8.8, -0.9, 1.8], [8.0, -4.75, 2.5], [3.45, -4.75, 3.2], [-1.95, -4.75, 3.9], [-3.6, -4.75, 3.9]]:
		var top: float = spec[2]
		Kit.cylinder_body(self, "Pier", Vector3(spec[0], (top - SLAB) * 0.5, spec[1]), 0.4, top - SLAB, stone_dark)


func _build_summit() -> void:
	var stone := Style.stone()
	var top := 4.5
	Kit.box_body(self, "SummitBlock", Vector3(-8.3, top * 0.5, -5.0), Vector3(3.4, top, 7.0), stone)
	Kit.tile_floor(self, -10.0, -6.6, -8.5, -1.5, top, false)
	var glow := Kit.material(Style.TEAL, 2.2)
	Kit.box_mesh(self, "SummitEdge", Vector3(-6.67, top + 0.015, -5.0), Vector3(0.1, 0.03, 7.0), glow)
	# Low parapets on the north and west sides.
	Kit.box_body(self, "ParapetNorth", Vector3(-8.3, top + 0.25, -8.35), Vector3(3.4, 0.5, 0.3), Style.stone(true))
	Kit.box_body(self, "ParapetWest", Vector3(-9.85, top + 0.25, -5.0), Vector3(0.3, 0.5, 7.0), Style.stone(true))
	_artifact = Style.artifact(self, ARTIFACT_ID, "Artefak Akuaduk", ARTIFACT_POS)
	# Return valve: base post, rotating handle, label.
	Kit.cylinder_body(self, "LeverBase", LEVER_POS + Vector3(0, 0.45, 0), 0.3, 0.9, Style.stone(true))
	_lever_handle = Node3D.new()
	_lever_handle.name = "LeverHandle"
	_lever_handle.position = LEVER_POS + Vector3(0, 0.95, 0)
	add_child(_lever_handle)
	Kit.box_mesh(_lever_handle, "Arm", Vector3(0, 0.35, 0), Vector3(0.12, 0.7, 0.12), Kit.material(Style.BRASS, 0.0, 1.0, 0.4))
	Kit.box_mesh(_lever_handle, "Grip", Vector3(0, 0.72, 0), Vector3(0.3, 0.12, 0.12), Kit.material(Style.WARM, 2.0))
	_lever = Kit.interactable(self, "ShortcutValve", LEVER_POS, "Putar Katup Puncak (buka jalan pulang)", 1.0)
	_lever.enabled_callable = func(_p: Node) -> bool: return not _open
	_lever.interact_callable = func(_p: Node) -> bool: return open_shortcut()
	_lever_label = Kit.label(self, "KATUP JALAN PULANG", LEVER_POS + Vector3(0, 2.1, 0), 34, 0.006, Style.WARM, true)
	_lever_label.name = "LeverLabel"
	_status_label = Kit.label(self, "Lompati celah akuaduk menuju puncak", Vector3(8.0, 4.4, 8.5), 36, 0.008, Style.TEXT, true)
	_status_label.name = "StatusLabel"


func _build_return_ramp() -> void:
	var stone := Style.stone()
	_return_ramp = Kit.ramp(self, "ReturnRamp", RETURN_BOTTOM, RETURN_TOP, RETURN_WIDTH, 0.5, stone)
	var length := RETURN_BOTTOM.distance_to(RETURN_TOP)
	var rail := Kit.material(Style.TEAL, 2.0)
	for sx in [-1.2, 1.2]:
		Kit.box_mesh(_return_ramp, "Rail", Vector3(sx, 0.2, 0), Vector3(0.1, 0.1, length), rail)
	_return_ramp.visible = false
	# Footprint of the (still closed) ramp stays visible: ground rails plus a landing pad at the foot, and a mark on the summit edge.
	_return_mat = Kit.material(Style.CORAL, 1.6)
	_return_pad_mat = Kit.material(Style.CORAL, 0.6)
	var ramp_len := absf(RETURN_BOTTOM.z - RETURN_TOP.z)
	for sx in [-1.3, 1.3]:
		Kit.box_mesh(self, "ReturnGroundRail", Vector3(RETURN_BOTTOM.x + sx, 0.03, (RETURN_BOTTOM.z + RETURN_TOP.z) * 0.5), Vector3(0.1, 0.03, ramp_len), _return_mat)
	Kit.box_mesh(self, "ReturnLandingPad", Vector3(RETURN_BOTTOM.x, 0.02, RETURN_BOTTOM.z + 0.9), Vector3(RETURN_WIDTH, 0.04, 1.8), _return_pad_mat)
	Kit.box_mesh(self, "ReturnTopMark", Vector3(RETURN_TOP.x, RETURN_TOP.y + 0.02, RETURN_TOP.z - 0.07), Vector3(RETURN_WIDTH, 0.03, 0.1), _return_mat)
	_return_ramp.collision_layer = 0


func _build_signs() -> void:
	Style.sign_board(self, "SignStart", Vector3(5.8, 0, 9.0), 0.0, Vector2(3.0, 2.2),
		"AKUADUK\nNaiki tanjakan timur.\nLompati celah (maks 2 m).\nArtefak ada di puncak.", 34, Style.TEXT)
	Style.sign_board(self, "SignName", Vector3(-4.5, 0, 9.0), 0.0, Vector2(3.0, 1.2),
		"AKUADUK\nReruntuhan Pasang", 40, Style.TEAL)
	var foot := Node3D.new()
	foot.name = "ReturnFoot"
	foot.position = Vector3(-5.8, 0, 8.4)
	add_child(foot)
	Style.sign_board(foot, "SignReturn", Vector3.ZERO, 90.0, Vector2(2.4, 1.4),
		"JALAN PULANG\nTerkunci. Putar katup\ndi puncak.", 32, Style.WARM)
	_foot_label = foot.get_node(^"SignReturn/Text") as Label3D
