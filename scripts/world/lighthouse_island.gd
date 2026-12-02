extends Node3D
## Pulau 3 "Tanjung Mercusuar": a dark basalt headland with a cool sea and warm amber wayfinding. Same duck-typed terrain
## interface as tidal_island.gd (anchor_positions, layout, height_at, route_names, get_route_points, get_camp_position,
## get_compass_targets, ...) plus set_beacon_lit(lit) and set_shortcut_open(open).
##
## Usage: var t := LIGHTHOUSE.new(); t.configure(seed, procedural); add_child(t). configure() builds the whole layout
## (anchors, routes, gaps, encounters, potions) synchronously; _ready() builds the height field lazily and all geometry.
##
## World contract (terrain-local, X east, -Z north; y is the walkable height at the anchor):
##   spawn (0,0,77)  camp (-4,0,74)  fork (0,0,60)  symbol (-30,0,44)  energy (30,0,44)  summit (-44,7.5,-18)
##   boss (0,0,-43)  beacon (0,0,-53.5)  dock_start (0,0,-58)  dock_end (0,0,-64)  tower (33,3,-42)
##   symbol_checkpoint (-31,0,62)  energy_checkpoint (31,0,62)  foothill_checkpoint (-4,0,20)  summit_checkpoint (-37,7.5,-11)
##   boss_checkpoint (-10,0,-30.5)  lighthouse_cache (54,0,66)  shortcut_gate (-58,7.2,-14)  gap1_*/gap2_* (jump gaps).
## Routes: spawn_symbol, spawn_energy, spawn_summit (mandatory: hillside ascent with two jump gaps), symbol_summit,
## energy_summit, summit_boss (mandatory), summit_shortcut (summit -> camp, gated until the top handle opens it), cache_spur (optional).
## Symbol/energy pads are physically flat at y = 0 (+-11.5 m square), the summit pad is flat at y = 7.5 (+-11.5 m), the boss
## footprint is flat at y = 0 (x +-21, z -71..-18). Authored traversal is fixed; the run seed only moves enemies inside
## the optional lighthouse_cache potion (inside its flat pad) and re-rolls dressing (rocks, trees, bushes, grass).
## Water line is WATER_Y; falling below FALL_Y is handled by the session using its checkpoint rules.

signal generated(report: Dictionary)

const LAYOUT := preload("res://scripts/world/island_layout.gd")
const UI_THEME := preload("res://scripts/ui/ui_theme.gd")

const BASELINE_SEED := 20261203
const TERRAIN_SEED := 20261203
const HALF := 125.0
const CELL := 1.25
const N := 201
const WATER_Y := -0.9
const OUT_OF_BOUNDS_H := -14.0
const MAX_HEIGHT := 16.0
const WORLD_LAYER := 1
const FALL_Y := -3.2
const ROUTE_HALF_WIDTH := 5.5
const ROUTE_BLEND := 16.0
const FLAT_TOLERANCE := 0.02
const GAP_WIDTH := 2.4
const GAP_FLOOR := -4.5
const RAIL_HALF := 3.5
const RAIL_THICK := 1.0
const RAIL_RISE := 3.0
const RAIL_OPEN := 3.2
const RAIL_CAMP_CUT := 12.0
const RAIL_ASCENT_X := -35.0
const SUMMIT_RING := Rect2(-57.0, -31.0, 26.0, 26.0)
const GAP_LATERAL := 12.0
const GAP_KEEP_NEAR := 2.5
const GAP_KEEP_FAR := 4.0
const SUMMIT_H := 7.5
const TOWER_H := 3.0

const FOREST := "res://assets/third_party/kaykit/forest_nature/"
const DUNGEON := "res://assets/third_party/kaykit/dungeon/"
const WATER_SHADER := "res://shaders/island/island_water.gdshader"
const RAIL_SHADER := "res://shaders/island/rail_cutaway.gdshader"

const TREE_OPEN: Array[String] = ["Tree_1_C", "Tree_2_C", "Tree_3_C"]
const TREE_BARE: Array[String] = ["Tree_Bare_1_A", "Tree_Bare_1_B", "Tree_Bare_2_A", "Tree_Bare_2_B"]
const BUSHES: Array[String] = ["Bush_1_A", "Bush_2_A", "Bush_3_A", "Bush_4_A"]
const ROCKS: Array[String] = ["Rock_1_A", "Rock_1_D", "Rock_1_G", "Rock_3_A", "Rock_3_D", "Rock_3_H"]
const GRASS: Array[String] = ["Grass_1_A", "Grass_1_B", "Grass_2_A", "Grass_2_B"]
## piece -> [collision radius, height]
const RUIN_PIECES := {
	"pillar": [0.75, 4.0], "column": [0.35, 1.4], "wall_broken": [2.0, 4.0], "wall": [2.0, 4.0],
	"rubble_large": [2.2, 2.0], "wall_arched": [2.0, 4.0], "barrier_column": [2.0, 1.4], "pillar_decorated": [0.75, 4.0],
}
const WALL_LIKE: Array[String] = ["wall", "wall_broken", "wall_arched", "barrier_column"]

const ANCHORS := {
	&"spawn": Vector3(0, 0, 77),
	&"camp": Vector3(-4, 0, 74),
	&"fork": Vector3(0, 0, 60),
	&"symbol": Vector3(-30, 0, 44),
	&"energy": Vector3(30, 0, 44),
	&"summit": Vector3(-44, SUMMIT_H, -18),
	&"boss": Vector3(0, 0, -43),
	&"beacon": Vector3(0, 0, -53.5),
	&"dock_start": Vector3(0, 0, -58),
	&"dock_end": Vector3(0, 0, -64),
	&"tower": Vector3(33, TOWER_H, -42),
	&"symbol_checkpoint": Vector3(-31, 0, 62),
	&"energy_checkpoint": Vector3(31, 0, 62),
	&"foothill_checkpoint": Vector3(-4, 0, 20),
	&"summit_checkpoint": Vector3(-37, SUMMIT_H, -11),
	&"boss_checkpoint": Vector3(-10, 0, -30.5),
	&"lighthouse_cache": Vector3(54, 0, 66),
	&"encounter_warmup": Vector3(0, 0, 50),
	&"encounter_gate": Vector3(0, 0, 34),
	&"encounter_ridge": Vector3(-28, 1.2, 14),
	&"encounter_cove": Vector3(51, 0, 62),
}
## [center, radius_x, radius_z, blend, coast_margin, (&"rect")]. Every coast_margin >= 6 so pads never touch the beach slope.
const PAD_DEFS := {
	&"spawn": [Vector2(0, 77), 17.0, 13.0, 12.0, 6.0],
	&"fork": [Vector2(0, 60), 13.0, 11.0, 10.0, 8.0],
	&"symbol": [Vector2(-30, 44), 11.5, 11.5, 6.0, 10.0, &"rect"],
	&"energy": [Vector2(30, 44), 11.5, 11.5, 6.0, 10.0, &"rect"],
	&"summit": [Vector2(-44, -18), 11.5, 11.5, 8.0, 14.0, &"rect"],
	&"boss": [Vector2(0, -44.5), 22.0, 27.0, 6.0, 6.0, &"rect"],
	&"tower": [Vector2(33, -42), 7.0, 7.0, 10.0, 8.0],
	&"symbol_checkpoint": [Vector2(-31, 62), 6.0, 6.0, 8.0, 10.0],
	&"energy_checkpoint": [Vector2(31, 62), 6.0, 6.0, 8.0, 10.0],
	&"foothill_checkpoint": [Vector2(-4, 20), 6.0, 6.0, 8.0, 8.0],
	&"lighthouse_cache": [Vector2(54, 66), 7.0, 7.0, 8.0, 6.0],
	&"encounter_warmup": [Vector2(0, 50), 9.0, 9.0, 8.0, 8.0],
	&"encounter_gate": [Vector2(0, 34), 14.0, 14.0, 8.0, 8.0],
	&"encounter_ridge": [Vector2(-28, 14), 6.0, 5.0, 6.0, 10.0],
	&"encounter_cove": [Vector2(51, 62), 5.0, 5.0, 6.0, 6.0],
}
## Flat height of every pad (default 0).
const PAD_H := {&"summit": SUMMIT_H, &"tower": TOWER_H, &"encounter_ridge": 1.2}
## Control points are Vector3(x, walkable height, z); heights are linearly interpolated along the path.
const ROUTE_DEFS := {
	&"spawn_symbol": [Vector3(0, 0, 77), Vector3(0, 0, 62), Vector3(-14, 0, 60), Vector3(-30, 0, 60), Vector3(-30, 0, 44)],
	&"spawn_energy": [Vector3(0, 0, 77), Vector3(0, 0, 62), Vector3(14, 0, 60), Vector3(30, 0, 60), Vector3(30, 0, 44)],
	&"spawn_summit": [Vector3(0, 0, 77), Vector3(0, 0, 61), Vector3(0, 0, 48), Vector3(0, 0, 34), Vector3(0, 0, 26),
		Vector3(-4, 0, 20), Vector3(-16, 0.4, 19), Vector3(-24, 1.2, 14), Vector3(-32, 1.2, 14), Vector3(-42, 2.8, 10),
		Vector3(-52, 4.9, 6), Vector3(-52, 6.5, -1), Vector3(-51, 7.4, -6), Vector3(-48, SUMMIT_H, -9), Vector3(-44, SUMMIT_H, -18)],
	&"symbol_summit": [Vector3(-30, 0, 44), Vector3(-26, 0, 32), Vector3(-16, 0, 26), Vector3(-6, 0, 22), Vector3(-4, 0, 20)],
	&"energy_summit": [Vector3(30, 0, 44), Vector3(26, 0, 32), Vector3(16, 0, 26), Vector3(6, 0, 22), Vector3(-4, 0, 20)],
	&"summit_boss": [Vector3(-44, SUMMIT_H, -18), Vector3(-32, SUMMIT_H, -14), Vector3(-26, 6.6, -8), Vector3(-18, 5.4, -3),
		Vector3(-8, 4.0, -3), Vector3(2, 2.6, -7), Vector3(8, 1.4, -12), Vector3(4, 0.55, -16), Vector3(1, 0, -18), Vector3(0, 0, -26)],
	&"summit_shortcut": [Vector3(-44, SUMMIT_H, -18), Vector3(-56, SUMMIT_H, -18), Vector3(-62, 6.8, -10), Vector3(-64, 6.0, 2),
		Vector3(-64, 4.8, 16), Vector3(-62, 3.5, 30), Vector3(-60, 2.4, 44), Vector3(-56, 1.4, 56), Vector3(-46, 0.5, 66),
		Vector3(-34, 0, 70), Vector3(-20, 0, 73), Vector3(-4, 0, 74)],
	&"cache_spur": [Vector3(30, 0, 60), Vector3(42, 0, 63), Vector3(54, 0, 66)],
}
const ROUTE_EDGES := [
	[&"spawn", &"symbol", &"spawn_symbol"], [&"spawn", &"energy", &"spawn_energy"],
	[&"spawn", &"summit", &"spawn_summit"], [&"symbol", &"summit", &"symbol_summit"],
	[&"energy", &"summit", &"energy_summit"], [&"summit", &"boss", &"summit_boss"],
	[&"summit", &"camp", &"summit_shortcut"], [&"energy", &"lighthouse_cache", &"cache_spur"],
]
## Mandatory route per gap: [id, route, approximate centre]. The pit axis follows the path tangent at the nearest sample.
const GAP_DEFS := [[&"gap1", &"spawn_summit", Vector2(-37, 12)], [&"gap2", &"spawn_summit", Vector2(-47, 8)]]
## West ridge crest (hillside massif the ascent climbs).
const RIDGE: Array[Vector2] = [Vector2(-60, 34), Vector2(-56, 10), Vector2(-50, -10), Vector2(-44, -26), Vector2(-30, -40)]
## Solid-free squares (objective anchor +-11.5 m plus the module footprint and a margin) and the tower foot.
const KEEPOUTS: Array[Rect2] = [
	Rect2(-43.0, 31.0, 26.0, 26.0), Rect2(17.0, 31.0, 26.0, 26.0), Rect2(-58.0, -33.0, 28.0, 30.0),
	Rect2(-24.0, -74.0, 48.0, 56.0), Rect2(26.0, -49.0, 14.0, 14.0), Rect2(-9.0, 68.0, 18.0, 18.0),
]
const FOOTPRINTS := {
	&"symbol": Rect2(-41.5, 32.5, 23.0, 23.0), &"energy": Rect2(18.5, 32.5, 23.0, 23.0),
	&"summit": Rect2(-55.5, -29.5, 23.0, 23.0), &"boss": Rect2(-21.0, -71.0, 42.0, 53.0),
}
## [id, archetype, position, pad]. Every position is on flat ground (y = the corridor/pad height).
const ENCOUNTER_DEFS := [
	[&"lh_warmup_guard", "standard", Vector3(3, 0, 52), &"encounter_warmup"],
	[&"lh_warmup_wader", "standard", Vector3(-3, 0, 48), &"encounter_warmup"],
	[&"lh_gate_guard", "standard", Vector3(3, 0, 33), &"encounter_gate"],
	[&"lh_gate_archer", "ranged", Vector3(-1, 0, 30), &"encounter_gate"],
	[&"lh_ridge_guard", "standard", Vector3(-28, 1.2, 14), &"encounter_ridge"],
	[&"lh_cove_guard", "standard", Vector3(51, 0, 62), &"encounter_cove"],
]
## Authored solid pieces: [piece, position, yaw]. Cover only; nothing near the puzzle pads.
const AUTHORED_SOLIDS := [
	["wall_broken", Vector2(-9.0, 39.0), 0.0], ["wall", Vector2(8.5, 39.0), 0.0],
	["pillar", Vector2(11.5, 47.5), 0.0], ["pillar", Vector2(-8.0, 53.0), 0.0],
	["rubble_large", Vector2(8.5, 50.0), -0.3], ["rubble_large", Vector2(-29.0, 6.5), 0.4],
	["pillar", Vector2(46.0, 72.0), 0.0], ["rubble_large", Vector2(57.0, 58.0), 1.0],
]

# ---- Public state ---------------------------------------------------------------------------------------------------
var requested_seed := BASELINE_SEED
var procedural := false
var active_seed := BASELINE_SEED
var anchor_positions: Dictionary = {}
var layout: Dictionary = {}
var last_report: Dictionary = {}

var _configured := false
var _fields_ready := false
var _decor_ready := false
var _nodes_built := false
var _h := PackedFloat32Array()
var _s := PackedFloat32Array()
var _route_d := PackedFloat32Array()
var _route_h := PackedFloat32Array()
var _colors := PackedColorArray()
var _routes: Dictionary = {}
var _route_hs: Dictionary = {}
var _gaps: Array[Dictionary] = []
var _pads: Dictionary = {}
var _obstacles: Array[Dictionary] = []
var _instances: Dictionary = {}
var _pieces: Array[Dictionary] = []
var _noise_hill: FastNoiseLite
var _noise_ridge: FastNoiseLite
var _noise_coast: FastNoiseLite
var _noise_detail: FastNoiseLite

var _beacon_lit := false
var _shortcut_open := false
var _summit_open := false
var _summit_gate: Node3D
var _summit_label: Label3D
var _rail_mat: ShaderMaterial
var _player: Node3D
var _session: Node
var _gate_body: StaticBody3D
var _gate_visual: Node3D
var _gate_label: Label3D
var _lens_mat: StandardMaterial3D
var _glass_mat: StandardMaterial3D
var _window_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _tower_light: OmniLight3D
var _beam_pivot: Node3D
var _sea_glow: MeshInstance3D


# ---- Entry points ---------------------------------------------------------------------------------------------------
func configure(seed_value: int, procedural_enabled: bool = false) -> void:
	requested_seed = seed_value
	procedural = procedural_enabled
	active_seed = seed_value if procedural_enabled else BASELINE_SEED
	_configured = true
	_build_layout()
	_decor_ready = false
	if _nodes_built:
		_clear_nodes()
		_ensure_decor()
		_build_nodes()


func _ready() -> void:
	set_process(false)
	if not _configured:
		configure(BASELINE_SEED, false)
	_ensure_fields()
	_ensure_decor()
	if not _nodes_built:
		_build_nodes()
	_bind_session.call_deferred()
	last_report = validate_layout()
	generated.emit(last_report)


func _process(delta: float) -> void:
	if _beam_pivot != null:
		_beam_pivot.rotation.y += delta * 0.4
	if _rail_mat != null:
		if _player == null or not is_instance_valid(_player):
			_player = get_tree().get_first_node_in_group(&"player") as Node3D
		if _player != null:
			_rail_mat.set_shader_parameter(&"player_pos", _player.global_position)


func _build_layout() -> void:
	var anchors := {}
	for key: StringName in ANCHORS:
		anchors[key] = ANCHORS[key]
	_routes.clear()
	_route_hs.clear()
	var control: Dictionary = {}
	for key: StringName in ROUTE_DEFS:
		var pts: Array = ROUTE_DEFS[key]
		var sampled := _sample_route(pts)
		_routes[key] = sampled["pts"]
		_route_hs[key] = sampled["h"]
		control[key] = pts.duplicate()
	_gaps.clear()
	for g: Array in GAP_DEFS:
		var pts: PackedVector2Array = _routes[g[1]]
		var hs: PackedFloat32Array = _route_hs[g[1]]
		var best := 1
		for i in range(1, pts.size() - 1):
			if pts[i].distance_to(g[2]) < pts[best].distance_to(g[2]):
				best = i
		var dir := (pts[best + 1] - pts[best - 1]).normalized()
		var centre := pts[best]
		var half := GAP_WIDTH * 0.5 + 0.6
		var slope := (hs[best + 1] - hs[best - 1]) / maxf(pts[best + 1].distance_to(pts[best - 1]), 0.01)
		var a := centre - dir * half
		var b := centre + dir * half
		var ya := hs[best] - slope * half
		var yb := hs[best] + slope * half
		anchors[StringName(String(g[0]) + "_start")] = Vector3(a.x, ya, a.y)
		anchors[StringName(String(g[0]) + "_end")] = Vector3(b.x, yb, b.y)
		var far := PackedVector2Array()
		for i in pts.size():
			if absi(i - best) >= 2:
				far.append(pts[i])
		_gaps.append({"id": g[0], "route": g[1], "centre": centre, "dir": dir, "start": Vector3(a.x, ya, a.y), "far": far,
			"end": Vector3(b.x, yb, b.y), "width": a.distance_to(b), "depth": minf(ya, yb) - GAP_FLOOR})
	var rng := RandomNumberGenerator.new()
	rng.seed = active_seed ^ 0x71DA3
	var encounters: Array = []
	for e: Array in ENCOUNTER_DEFS:
		encounters.append({"id": e[0], "archetype": e[1], "position": e[2], "pad": e[3]})
	# Only the optional supply moves with the seed: inside its flat cache pad, short walk from the spur end (54,66).
	var cache: Vector3 = ANCHORS[&"lighthouse_cache"]
	if procedural:
		var ang := rng.randf() * TAU
		cache += Vector3(cos(ang), 0.0, sin(ang)) * rng.randf_range(0.0, 2.5)
	anchors[&"lighthouse_cache"] = cache
	var potions: Array = [{"id": &"lighthouse_cache", "position": cache}]
	_pads = PAD_DEFS.duplicate(true)
	var enc_pads: Array[StringName] = [&"encounter_warmup", &"encounter_gate", &"encounter_ridge", &"encounter_cove"]
	var gap_list: Array = []
	for g in _gaps:
		gap_list.append({"id": g["id"], "route": g["route"], "start": g["start"], "end": g["end"], "width": g["width"], "depth": g["depth"]})
	layout = {
		"procedural": procedural, "seed": requested_seed, "anchors": anchors, "encounters": encounters, "potions": potions,
		"camp": ANCHORS[&"camp"], "pads": _pads, "routes": control, "edges": ROUTE_EDGES.duplicate(true), "enc_pads": enc_pads,
		"footprints": FOOTPRINTS.duplicate(true), "gaps": gap_list, "summit_exit": Vector3(-32, SUMMIT_H, -14),
		"boss_entrance": Vector3(0, 0, -26), "shortcut_gate": anchors[&"shortcut_gate"] if anchors.has(&"shortcut_gate") else Vector3.ZERO,
	}
	anchor_positions = anchors


## Catmull-Rom through the control points (x, z); heights are linear per control segment.
func _sample_route(ctrl: Array) -> Dictionary:
	var xz: Array = []
	for c: Vector3 in ctrl:
		xz.append(Vector2(c.x, c.z))
	var pts := PackedVector2Array()
	var hs := PackedFloat32Array()
	var n := xz.size()
	for i in n - 1:
		var p0: Vector2 = xz[maxi(i - 1, 0)]
		var p1: Vector2 = xz[i]
		var p2: Vector2 = xz[i + 1]
		var p3: Vector2 = xz[mini(i + 2, n - 1)]
		var subdiv := maxi(2, ceili(p1.distance_to(p2) / 4.0))
		for s in subdiv:
			var t := float(s) / float(subdiv)
			var t2 := t * t
			var t3 := t2 * t
			pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
			hs.append(lerpf((ctrl[i] as Vector3).y, (ctrl[i + 1] as Vector3).y, t))
	pts.append(xz[n - 1])
	hs.append((ctrl[n - 1] as Vector3).y)
	return {"pts": pts, "h": hs}


func _ensure_fields() -> void:
	if _fields_ready:
		return
	_fields_ready = true
	_generate_fields()


func _ensure_decor() -> void:
	if _decor_ready:
		return
	_decor_ready = true
	_ensure_fields()
	_place_decoration()


# ---- Queries --------------------------------------------------------------------------------------------------------
func height_at(x: float, z: float) -> float:
	_ensure_fields()
	var gx := (x + HALF) / CELL
	var gz := (z + HALF) / CELL
	if gx < 0.0 or gz < 0.0 or gx >= float(N - 1) or gz >= float(N - 1):
		return OUT_OF_BOUNDS_H
	var i := int(gx)
	var j := int(gz)
	var u := gx - float(i)
	var v := gz - float(j)
	var k := j * N + i
	var h00 := _h[k]
	var h10 := _h[k + 1]
	var h01 := _h[k + N]
	var h11 := _h[k + N + 1]
	if u + v <= 1.0:
		return h00 + u * (h10 - h00) + v * (h01 - h00)
	return h11 + (1.0 - u) * (h01 - h11) + (1.0 - v) * (h10 - h11)


## 0 at the water line, 1 at MAX_HEIGHT: what the map shader colours by.
func height_factor(x: float, z: float) -> float:
	return clampf((height_at(x, z) - WATER_Y) / (MAX_HEIGHT - WATER_Y), 0.0, 1.0)


func normal_at(x: float, z: float) -> Vector3:
	var e := 0.6
	var dx := height_at(x + e, z) - height_at(x - e, z)
	var dz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-dx, 2.0 * e, -dz).normalized()


func slope_deg_at(x: float, z: float) -> float:
	return rad_to_deg(acos(clampf(normal_at(x, z).y, -1.0, 1.0)))


func land_depth_at(x: float, z: float) -> float:
	_ensure_fields()
	return _s[_cell(Vector2(x, z))]


func is_dry_at(x: float, z: float) -> bool:
	return height_at(x, z) > WATER_Y + 0.05


func route_distance(x: float, z: float) -> float:
	_ensure_fields()
	return _route_d[_cell(Vector2(x, z))]


func pad_names() -> Array:
	return _pads.keys()


func has_pad(pad: StringName) -> bool:
	return _pads.has(pad)


func get_pad_def(pad: StringName) -> Dictionary:
	var d: Array = _pads[pad]
	return {"center": d[0], "radius_x": d[1], "radius_z": d[2], "blend": d[3], "coast_margin": d[4], "rect": d.size() > 5,
		"height": float(PAD_H.get(pad, 0.0))}


func pad_distance(x: float, z: float) -> float:
	var best := 1.0e9
	for key: StringName in _pads:
		best = minf(best, LAYOUT.pad_dist(_pads[key], x, z))
	return best


func pad_distance_to(pad: StringName, x: float, z: float) -> float:
	return LAYOUT.pad_dist(_pads[pad], x, z)


func route_names() -> Array:
	return ROUTE_DEFS.keys()


func get_route_points(route: StringName) -> PackedVector3Array:
	_ensure_fields()
	var out := PackedVector3Array()
	var pts: PackedVector2Array = _routes[route]
	for p in pts:
		out.append(Vector3(p.x, height_at(p.x, p.y), p.y))
	return out


func route_graph_edges() -> Array:
	return ROUTE_EDGES


func get_gaps() -> Array:
	return layout["gaps"]


func get_obstacles() -> Array[Dictionary]:
	_ensure_decor()
	return _obstacles


func get_spawn_position() -> Vector3:
	return anchor_positions[&"spawn"]


func get_camp_position() -> Vector3:
	return layout["camp"]


func get_encounters() -> Array:
	return layout["encounters"]


func get_potions() -> Array:
	return layout["potions"]


func get_module_footprint(module: StringName) -> Rect2:
	return FOOTPRINTS[module]


func get_world_anchor(anchor: StringName) -> Vector3:
	var p: Vector3 = anchor_positions[anchor]
	return to_global(p) if is_inside_tree() else p


func biome_at(x: float, z: float) -> StringName:
	if land_depth_at(x, z) < 7.0:
		return &"beach"
	if height_at(x, z) > 3.0:
		return &"cliffs"
	return &"headland"


func get_compass_targets() -> Array:
	var defs := [
		[&"spawn", "Titik Awal", "Pantai Pendaratan"], [&"symbol", "Kebun Cermin", "Taman Barat"],
		[&"energy", "Ruang Pemberat", "Aula Timur"], [&"summit", "Punggung Tebing", "Tebing Barat Laut"],
		[&"boss", "Penjaga Mercusuar", "Kaki Mercusuar"], [&"tower", "Api Mercusuar", "Menara Mercusuar"],
	]
	var out: Array = []
	for d: Array in defs:
		var p: Vector3 = anchor_positions[d[0]]
		out.append({"key": d[0], "label": d[1], "position": to_global(p) if is_inside_tree() else p, "region": d[2]})
	return out


func is_beacon_lit() -> bool:
	return _beacon_lit


## Restores or lights the lighthouse lantern. Safe before or after the geometry exists.
func set_beacon_lit(lit: bool) -> void:
	_beacon_lit = lit
	_apply_beacon()


func is_shortcut_open() -> bool:
	return _shortcut_open


func is_summit_gate_open() -> bool:
	return _summit_open


## Opens (or re-seals) the summit-to-camp shortcut gate. Normally driven by session flag `summit_shortcut`.
func set_shortcut_open(open: bool) -> void:
	_shortcut_open = open
	_apply_shortcut()


func _bind_session() -> void:
	var parent := get_parent()
	_session = parent.get_node_or_null(^"Session") if parent != null else null
	if _session == null:
		return
	if not _session.status_changed.is_connected(_sync_gates):
		_session.status_changed.connect(_sync_gates)
	_sync_gates()


func _sync_gates() -> void:
	if _session != null:
		set_shortcut_open(bool(_session.puzzle_progress.get(&"summit_shortcut", false)))
		_summit_open = _session.is_collected(&"summit_artifact")
		_apply_summit_gate()



# ---- Field generation -----------------------------------------------------------------------------------------------
func _make_noise(seed_value: int, freq: float, octaves: int, kind: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = kind
	n.frequency = freq
	n.fractal_octaves = octaves
	return n


func _cell(p: Vector2) -> int:
	var gi := clampi(roundi((p.x + HALF) / CELL), 0, N - 1)
	var gj := clampi(roundi((p.y + HALF) / CELL), 0, N - 1)
	return gj * N + gi


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Nearest-route distance and the walkable height of that nearest route point.
func _route_field(cap: float) -> void:
	for key: StringName in _routes:
		var pts: PackedVector2Array = _routes[key]
		var hs: PackedFloat32Array = _route_hs[key]
		for si in range(pts.size() - 1):
			var a := pts[si]
			var b := pts[si + 1]
			var ab := b - a
			var l2 := maxf(ab.length_squared(), 0.0001)
			var i0 := clampi(int((minf(a.x, b.x) - cap + HALF) / CELL), 0, N - 1)
			var i1 := clampi(int((maxf(a.x, b.x) + cap + HALF) / CELL) + 1, 0, N - 1)
			var j0 := clampi(int((minf(a.y, b.y) - cap + HALF) / CELL), 0, N - 1)
			var j1 := clampi(int((maxf(a.y, b.y) + cap + HALF) / CELL) + 1, 0, N - 1)
			for j in range(j0, j1 + 1):
				var z := -HALF + float(j) * CELL
				for i in range(i0, i1 + 1):
					var p := Vector2(-HALF + float(i) * CELL, z)
					var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
					var d := p.distance_to(a + ab * t)
					var k := j * N + i
					if d < _route_d[k]:
						_route_d[k] = d
						_route_h[k] = lerpf(hs[si], hs[si + 1], t)


func _coast_cap(s: float) -> float:
	if s >= -1.0:
		return WATER_Y + 1.2 * smoothstep(-1.0, 6.0, s) + maxf(s - 6.0, 0.0) * 1.6
	return maxf(WATER_Y - (-1.0 - s) * 2.2, OUT_OF_BOUNDS_H)


func _ridge_distance(p: Vector2) -> float:
	var best := 1.0e9
	for i in RIDGE.size() - 1:
		best = minf(best, _seg_dist(p, RIDGE[i], RIDGE[i + 1]))
	return best


func _generate_fields() -> void:
	_noise_hill = _make_noise(TERRAIN_SEED + 1, 0.014, 4)
	_noise_ridge = _make_noise(TERRAIN_SEED + 2, 0.02, 3, FastNoiseLite.TYPE_PERLIN)
	_noise_coast = _make_noise(TERRAIN_SEED + 3, 0.018, 3)
	_noise_detail = _make_noise(TERRAIN_SEED + 5, 0.09, 2)
	if _pads.is_empty():
		_build_layout()
	var cnt := N * N
	_route_d.resize(cnt)
	_route_d.fill(99.0)
	_route_h.resize(cnt)
	_route_h.fill(0.0)
	_route_field(ROUTE_BLEND + 8.0)
	_s.resize(cnt)
	_h.resize(cnt)
	_colors.resize(cnt)
	var pad_keys: Array = _pads.keys()
	for j in N:
		var z := -HALF + float(j) * CELL
		for i in N:
			var x := -HALF + float(i) * CELL
			var k := j * N + i
			var rd := _route_d[k]
			var rh := _route_h[k]
			var ps := -1.0e9
			var best_eff := 0.0
			var best_h := 0.0
			var rcore := 1.0 - smoothstep(ROUTE_HALF_WIDTH - 0.5, ROUTE_HALF_WIDTH + 2.0, rd)
			for key: StringName in pad_keys:
				var d: Array = _pads[key]
				var dp: float = LAYOUT.pad_dist(d, x, z)
				ps = maxf(ps, float(d[4]) - dp)
				var wp := 1.0 - smoothstep(0.0, float(d[3]), dp)
				if wp <= 0.0:
					continue
				var eff := wp * lerpf(1.0, 1.0 - rcore, smoothstep(0.0, 3.0, dp))
				if eff > best_eff:
					best_eff = eff
					best_h = float(PAD_H.get(key, 0.0))
			var s := _land_s(x, z, rd, rh, ps)
			_s[k] = s
			var hl := _noise_hill.get_noise_2d(x, z) * 0.5 + 0.5
			var rg := 1.0 - absf(_noise_ridge.get_noise_2d(x, z))
			var detail := _noise_detail.get_noise_2d(x, z)
			var west := 10.5 * (1.0 - smoothstep(4.0, 30.0, _ridge_distance(Vector2(x, z))))
			var east := 7.0 * smoothstep(36.0, 58.0, x) * (1.0 - smoothstep(50.0, 64.0, z))
			var north := 5.0 * smoothstep(-52.0, -66.0, z) * smoothstep(-30.0, -48.0, -absf(x))
			var h := 0.5 + hl * 1.4 + (west + east + north) * (0.8 + 0.5 * rg) + 0.25 * detail
			h = lerpf(h, rh, 1.0 - smoothstep(ROUTE_HALF_WIDTH, ROUTE_BLEND, rd))
			h = lerpf(h, best_h, best_eff)
			for g in _gaps:
				var rel := Vector2(x, z) - (g["centre"] as Vector2)
				var dir: Vector2 = g["dir"]
				var u := absf(rel.dot(dir))
				if u > GAP_WIDTH * 0.5 + 1.0 or absf(rel.dot(Vector2(-dir.y, dir.x))) > GAP_LATERAL:
					continue
				var keep := 1.0
				for q: Vector2 in g["far"]:
					keep = minf(keep, smoothstep(GAP_KEEP_NEAR, GAP_KEEP_FAR, Vector2(x, z).distance_to(q)))
				h = lerpf(h, GAP_FLOOR, (1.0 - smoothstep(GAP_WIDTH * 0.5, GAP_WIDTH * 0.5 + 0.6, u)) * (1.0 - best_eff) * keep)
			var cap := _coast_cap(s)
			cap = lerpf(cap, maxf(cap, rh + 0.5), 1.0 - smoothstep(ROUTE_HALF_WIDTH + 1.0, ROUTE_HALF_WIDTH + 4.0, rd))
			_h[k] = minf(minf(h, cap), MAX_HEIGHT - 0.2)
	_paint_colors()


func _land_s(x: float, z: float, route_d: float, route_h: float, pad_s: float) -> float:
	var q := Vector2(absf(x) - 32.0, absf(z - 14.0) - 44.0)
	var sd := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 34.0
	var s := -sd + _noise_coast.get_noise_2d(x, z) * 5.0
	s = maxf(s, pad_s)
	return maxf(s, 12.0 + route_h * 1.5 - route_d)


func normal_at_grid(i: int, j: int) -> Vector3:
	var il := maxi(i - 1, 0)
	var ir := mini(i + 1, N - 1)
	var jl := maxi(j - 1, 0)
	var jr := mini(j + 1, N - 1)
	var dx := (_h[j * N + ir] - _h[j * N + il]) / (float(ir - il) * CELL)
	var dz := (_h[jr * N + i] - _h[jl * N + i]) / (float(jr - jl) * CELL)
	return Vector3(-dx, 1.0, -dz).normalized()


func _paint_colors() -> void:
	var moss := Color(0.2, 0.3, 0.25)
	var basalt := Color(0.3, 0.32, 0.36)
	var basalt_dark := Color(0.16, 0.18, 0.21)
	var shore := Color(0.37, 0.36, 0.34)
	var wet := Color(0.2, 0.24, 0.27)
	var paving := Color(0.46, 0.47, 0.5)
	var path := Color(0.74, 0.55, 0.3)
	for j in N:
		var z := -HALF + float(j) * CELL
		for i in N:
			var x := -HALF + float(i) * CELL
			var k := j * N + i
			var h := _h[k]
			var c := moss.lerp(basalt, smoothstep(0.8, 3.5, h))
			c = c.lerp(basalt_dark, smoothstep(3.5, 9.0, h))
			c = c.lerp(shore, 1.0 - smoothstep(3.0, 9.0, _s[k]))
			if h < WATER_Y + 0.4:
				c = c.lerp(wet, 0.7)
			var slope := 1.0 - normal_at_grid(i, j).y
			c = c.lerp(basalt_dark, smoothstep(0.1, 0.3, slope))
			var rd := _route_d[k] + _noise_detail.get_noise_2d(x * 1.3 + 40.0, z * 1.3) * 1.6
			c = c.lerp(path, (1.0 - smoothstep(1.6, ROUTE_HALF_WIDTH, rd)) * 0.8)
			var pd := pad_distance(x, z)
			c = c.lerp(paving, 1.0 - smoothstep(-2.0, 1.0, pd))
			var dn := _noise_detail.get_noise_2d(x, z) * 0.05
			_colors[k] = Color(clampf(c.r + dn, 0.0, 1.0), clampf(c.g + dn, 0.0, 1.0), clampf(c.b + dn, 0.0, 1.0))


# ---- Decoration -----------------------------------------------------------------------------------------------------
func _clear_for(p: Vector2, r: float, route_margin: float, pad_margin: float, min_s: float, min_ny: float) -> bool:
	if absf(p.x) > HALF - 6.0 or absf(p.y) > HALF - 6.0:
		return false
	for rect: Rect2 in KEEPOUTS:
		if rect.grow(r).has_point(p):
			return false
	var k := _cell(p)
	if _s[k] < min_s or _route_d[k] < route_margin + r:
		return false
	if pad_margin > 0.0 and pad_distance(p.x, p.y) < pad_margin + r:
		return false
	return normal_at(p.x, p.y).y >= min_ny


func _cell_free(occupied: Dictionary, p: Vector2, size: float) -> bool:
	var key := Vector2i(floori(p.x / size), floori(p.y / size))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if occupied.has(Vector2i(key.x + dx, key.y + dz)):
				return false
	occupied[key] = true
	return true


func _add_instance(path: String, p: Vector2, scale: float, yaw: float, y: float = NAN) -> void:
	var gy := height_at(p.x, p.y) - 0.05 if is_nan(y) else y
	var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), Vector3(p.x, gy, p.y))
	if not _instances.has(path):
		_instances[path] = []
	_instances[path].append(xf)


func _add_piece(piece: String, p: Vector2, yaw: float, solid: bool = true, cover: bool = false) -> void:
	var def: Array = RUIN_PIECES[piece]
	var y := height_at(p.x, p.y) - 0.05
	_pieces.append({"path": DUNGEON + piece + ".gltf", "xform": Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, y, p.y))})
	if solid:
		_obstacles.append({"pos": p, "r": float(def[0]), "kind": &"ruin", "h": float(def[1]), "piece": piece, "yaw": yaw, "cover": cover})


func _place_decoration() -> void:
	_obstacles.clear()
	_instances.clear()
	_pieces.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = active_seed ^ 0x5EED7
	for a: Array in AUTHORED_SOLIDS:
		_add_piece(a[0], a[1], a[2], true, true)
	_place_keeper_ruins(rng)
	var occupied := {}
	_place_trees(rng, occupied)
	_place_rocks(rng, occupied)
	_place_bushes_and_grass(rng)
	_place_sea_rocks(rng)


func _place_keeper_ruins(rng: RandomNumberGenerator) -> void:
	# Broken keeper's wall below the tower and a ring of pillars on the north-west crest (decor, seed-jittered).
	for centre: Vector2 in [Vector2(46.0, -20.0), Vector2(-48.0, -42.0)]:
		for n in 6:
			var ang := float(n) / 6.0 * TAU + rng.randf_range(-0.1, 0.1)
			var p := centre + Vector2(cos(ang), sin(ang)) * 5.0
			if _clear_for(p, 0.75, 6.5, 2.0, 8.0, 0.85):
				_add_piece("pillar_decorated" if n % 2 == 0 else "pillar", p, 0.0)


func _place_trees(rng: RandomNumberGenerator, occupied: Dictionary) -> void:
	var placed := 0
	for _try in 4000:
		if placed >= 90:
			break
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		var h := height_at(p.x, p.y)
		var density := 0.04 + 0.4 * smoothstep(0.4, 2.5, h) * (1.0 - smoothstep(4.0, 8.0, h))
		if rng.randf() > density:
			continue
		var scale := rng.randf_range(1.5, 2.0)
		var yaw := rng.randf() * TAU
		var pool: Array[String] = TREE_BARE if rng.randf() < 0.7 else TREE_OPEN
		var model := pool[rng.randi() % pool.size()]
		var r := 0.3 * scale
		if not _clear_for(p, r, 8.0, 3.0, 10.0, 0.88) or not _cell_free(occupied, p, 5.0):
			continue
		_add_instance(FOREST + model + "_Color1.gltf", p, scale, yaw)
		_obstacles.append({"pos": p, "r": r, "kind": &"tree", "h": 4.0 * scale})
		placed += 1


func _place_rocks(rng: RandomNumberGenerator, occupied: Dictionary) -> void:
	var placed := 0
	for _try in 3500:
		if placed >= 150:
			break
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		var beach := land_depth_at(p.x, p.y) < 9.0
		var prob := 0.4 if beach else 0.25 + 0.4 * smoothstep(1.5, 5.0, height_at(p.x, p.y))
		if rng.randf() > prob:
			continue
		var scale := rng.randf_range(3.0, 6.5)
		var r := 0.28 * scale
		if not _clear_for(p, r, 8.0, 3.0, 2.0, 0.8) or not _cell_free(occupied, p, 5.0):
			continue
		_add_instance(FOREST + ROCKS[rng.randi() % ROCKS.size()] + "_Color1.gltf", p, scale, rng.randf() * TAU)
		_obstacles.append({"pos": p, "r": r, "kind": &"rock", "h": 0.5 * scale})
		placed += 1


func _place_bushes_and_grass(rng: RandomNumberGenerator) -> void:
	var bushes := 0
	var grass := 0
	for _try in 5000:
		if bushes >= 70 and grass >= 260:
			break
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		var k := _cell(p)
		if _s[k] < 9.0 or _h[k] > 5.0:
			continue
		var scale := rng.randf_range(3.0, 4.5)
		if bushes < 70 and rng.randf() < 0.3:
			if _clear_for(p, 0.4, ROUTE_HALF_WIDTH + 1.0, 1.5, 9.0, 0.8):
				_add_instance(FOREST + BUSHES[rng.randi() % BUSHES.size()] + "_Color1.gltf", p, scale, rng.randf() * TAU)
				bushes += 1
		elif grass < 260 and _route_d[k] > 2.5 and pad_distance(p.x, p.y) > 1.0:
			_add_instance(FOREST + GRASS[rng.randi() % GRASS.size()] + "_Color1.gltf", p, rng.randf_range(2.2, 3.2), rng.randf() * TAU)
			grass += 1


func _place_sea_rocks(rng: RandomNumberGenerator) -> void:
	var placed := 0
	for _try in 1500:
		if placed >= 18:
			break
		var p := Vector2(rng.randf_range(-115.0, 115.0), rng.randf_range(-115.0, 120.0))
		var s := _s[_cell(p)]
		if s > -9.0 or s < -30.0:
			continue
		_add_instance(FOREST + ROCKS[rng.randi() % ROCKS.size()] + "_Color1.gltf", p, rng.randf_range(5.0, 9.0), rng.randf() * TAU, WATER_Y - 0.5)
		placed += 1


# ---- Nodes ----------------------------------------------------------------------------------------------------------
func _build_nodes() -> void:
	_nodes_built = true
	_build_terrain_node()
	_build_sea()
	_build_boundary()
	_build_pier()
	_build_camp()
	_build_signs()
	_build_cache_corner()
	_build_lanterns()
	_build_gap_markers()
	_build_rails()
	_build_shortcut_gate()
	_build_tower()
	_rebuild_decoration_nodes()
	_build_anchor_markers()
	_apply_beacon()
	_apply_shortcut()
	_apply_summit_gate()


func _clear_nodes() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_gate_body = null
	_gate_visual = null
	_gate_label = null
	_summit_gate = null
	_summit_label = null
	_rail_mat = null
	_player = null
	_tower_light = null
	_beam_pivot = null
	_sea_glow = null
	set_process(false)
	_nodes_built = false


func _scene(path: String) -> PackedScene:
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	return null


func _build_terrain_node() -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(N * N)
	norms.resize(N * N)
	for j in N:
		for i in N:
			var k := j * N + i
			verts[k] = Vector3(-HALF + float(i) * CELL, _h[k], -HALF + float(j) * CELL)
			norms[k] = normal_at_grid(i, j)
	var idx := PackedInt32Array()
	idx.resize((N - 1) * (N - 1) * 6)
	var w := 0
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			var b := a + 1
			var c := a + N
			var d := c + 1
			idx[w] = a
			idx[w + 1] = b
			idx[w + 2] = c
			idx[w + 3] = b
			idx[w + 4] = d
			idx[w + 5] = c
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mesh.surface_set_material(0, mat)
	var body := StaticBody3D.new()
	body.name = "Terrain"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	# One 80k-triangle mesh as a caster is re-drawn in every sun shadow cascade; everything on it still casts onto it.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "TerrainCollision"
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)


func _build_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.position.y = WATER_Y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ResourceLoader.exists(WATER_SHADER):
		plane.subdivide_width = 120
		plane.subdivide_depth = 120
		var sm := ShaderMaterial.new()
		sm.shader = load(WATER_SHADER)
		mi.material_override = sm
	else:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.34, 0.56, 0.8)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.2
		mi.material_override = m
	mi.mesh = plane
	add_child(mi)


func _build_boundary() -> void:
	var body := StaticBody3D.new()
	body.name = "Bounds"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var defs := [[Vector3(0, 0, -HALF - 2.0), Vector3(2 * HALF + 8.0, 60, 4)], [Vector3(0, 0, HALF + 2.0), Vector3(2 * HALF + 8.0, 60, 4)],
		[Vector3(-HALF - 2.0, 0, 0), Vector3(4, 60, 2 * HALF)], [Vector3(HALF + 2.0, 0, 0), Vector3(4, 60, 2 * HALF)]]
	for d: Array in defs:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = d[1]
		cs.shape = bs
		cs.position = d[0]
		body.add_child(cs)
	add_child(body)


func _std(color: Color, rough: float = 0.9, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, nm: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	if nm != "":
		mi.name = nm
	parent.add_child(mi)
	return mi


func _cylinder(parent: Node, top: float, bottom: float, height: float, pos: Vector3, mat: Material, segments: int = 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _static_box(parent: Node, nm: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)
	return body


func _static_cylinder(parent: Node, nm: String, radius: float, height: float, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = nm
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	cs.shape = cyl
	body.add_child(cs)
	body.position = pos
	parent.add_child(body)


func _place_scene(parent: Node, path: String, pos: Vector3, yaw: float, scale: float = 1.0) -> Node3D:
	var ps := _scene(path)
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3.ONE * scale
	parent.add_child(n)
	return n


## Landing pier south of the spawn: deck y = 0.03, 8 m wide, from the beach out over open water.
func _build_pier() -> void:
	var pier := Node3D.new()
	pier.name = "Pier"
	add_child(pier)
	var tile := _scene(DUNGEON + "floor_wood_large.gltf")
	if tile != null:
		for tz in 5:
			for tx in 2:
				var n := tile.instantiate() as Node3D
				n.position = Vector3(-2.0 + 4.0 * float(tx), -0.02, 92.0 + 4.0 * float(tz))
				pier.add_child(n)
	_static_box(pier, "PierCollision", Vector3(8.0, 0.6, 20.0), Vector3(0, 0.03 - 0.3, 100.0))
	for tz in 4:
		for side in [-1.0, 1.0]:
			_place_scene(pier, DUNGEON + "column.gltf", Vector3(4.3 * float(side), -1.35, 93.0 + 6.0 * float(tz)), 0.0, 1.3)
	for side in [-1.0, 1.0]:
		_place_scene(pier, DUNGEON + "torch_lit.gltf", Vector3(3.6 * float(side), 0.0, 109.0), 0.0, 1.4)
	var boat := Node3D.new()
	boat.name = "Perahu"
	boat.position = Vector3(8.5, WATER_Y + 0.05, 101.0)
	boat.rotation.y = 0.08
	pier.add_child(boat)
	var hull := _std(Color(0.42, 0.28, 0.16))
	_box(boat, Vector3(2.6, 0.7, 6.0), Vector3(0, 0.0, 0), hull)
	_box(boat, Vector3(2.2, 0.35, 5.2), Vector3(0, 0.45, 0), _std(Color(0.5, 0.35, 0.2)))
	_box(boat, Vector3(0.14, 3.2, 0.14), Vector3(0, 1.9, -0.6), hull)
	_box(boat, Vector3(1.7, 2.0, 0.05), Vector3(0.0, 2.2, -0.2), _std(Color(0.88, 0.84, 0.72)))


func _build_camp() -> void:
	var camp := Node3D.new()
	camp.name = "Kemah"
	add_child(camp)
	var fire := Vector3(-11.0, 0.0, 75.0)
	var ring := _std(Color(0.35, 0.36, 0.4))
	for n in 8:
		var a := float(n) / 8.0 * TAU
		var st := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.45
		st.mesh = sm
		st.material_override = ring
		st.position = fire + Vector3(cos(a) * 0.95, 0.15, sin(a) * 0.95)
		camp.add_child(st)
	_box(camp, Vector3(0.9, 0.2, 0.2), fire + Vector3(0, 0.12, 0), _std(Color(0.25, 0.15, 0.08)))
	var flame := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.38
	cone.height = 0.95
	flame.mesh = cone
	flame.material_override = _std(Color(1.0, 0.55, 0.15), 0.5, 3.0)
	flame.position = fire + Vector3(0, 0.55, 0)
	camp.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.68, 0.34)
	light.light_energy = 1.6
	light.omni_range = 11.0
	light.position = fire + Vector3(0, 1.2, 0)
	camp.add_child(light)
	_static_cylinder(camp, "FireCollision", 0.9, 1.0, fire + Vector3(0, 0.5, 0))
	_place_scene(camp, DUNGEON + "table_medium.gltf", Vector3(-14.5, 0, 71.0), 0.4)
	_static_cylinder(camp, "TableCollision", 1.1, 1.0, Vector3(-14.5, 0.5, 71.0))
	for p: Vector3 in [Vector3(-11.0, 0, 72.2), Vector3(-8.7, 0, 76.2), Vector3(-13.0, 0, 77.6)]:
		_place_scene(camp, DUNGEON + "stool.gltf", p, p.x)
	_place_scene(camp, DUNGEON + "barrel_small.gltf", Vector3(-16.0, 0, 79.0), 0.0)
	_place_scene(camp, DUNGEON + "barrel_small.gltf", Vector3(-17.2, 0, 77.8), 1.1)
	_static_cylinder(camp, "BarrelCollision", 1.1, 1.0, Vector3(-16.6, 0.5, 78.4))
	_place_scene(camp, DUNGEON + "crates_stacked.gltf", Vector3(-14.5, 0, 66.5), 0.3)
	_static_cylinder(camp, "CrateCollision", 1.0, 1.4, Vector3(-14.5, 0.7, 66.5))
	_place_scene(camp, DUNGEON + "bed_floor.gltf", Vector3(-16.5, 0, 73.5), 1.57)
	_place_scene(camp, DUNGEON + "chest.gltf", Vector3(-8.0, 0, 80.5), 3.1)
	_place_scene(camp, DUNGEON + "torch_lit.gltf", Vector3(-6.8, 0, 70.0), 0.0, 1.4)
	_place_scene(camp, DUNGEON + "torch_lit.gltf", Vector3(6.8, 0, 70.0), 0.0, 1.4)
	_add_sign(camp, Vector3(-7.0, 0, 67.0), 0.0, "Kemah Pantai\nTitik aman - tidak ada musuh\nMercusuar terlihat di timur laut\nPersimpangan: utara 15 m", Color(0.7, 0.9, 1.0))
	_add_sign(camp, Vector3(-9.0, 0, 70.5), PI, "Pintas Tebing berakhir di sini\n(terbuka setelah tuas puncak dibuka)", Color(1.0, 0.85, 0.55))


func _add_sign(parent: Node, pos: Vector3, yaw: float, text: String, tint: Color) -> void:
	var root := Node3D.new()
	root.name = "Papan"
	root.position = Vector3(pos.x, height_at(pos.x, pos.z), pos.z)
	root.rotation.y = yaw
	parent.add_child(root)
	var wood := _std(Color(0.3, 0.22, 0.15))
	var lines := text.count("\n") + 1
	var board_h := 0.45 + 0.34 * float(lines)
	var font := UI_THEME.body_font()
	var widest := 0.0
	for line in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x)
	var pixel := minf(0.0085, 3.35 / maxf(widest, 1.0))
	_box(root, Vector3(0.22, 2.9, 0.22), Vector3(0, 1.45, 0), wood)
	_box(root, Vector3(3.8, board_h, 0.12), Vector3(0, 2.6, 0), wood)
	for face in [1.0, -1.0]:
		var label := Label3D.new()
		label.text = text
		label.font_size = 40
		label.font = font
		label.pixel_size = pixel
		label.outline_size = 8
		label.outline_modulate = Color("14181E")
		label.modulate = tint
		label.position = Vector3(0, 2.6, 0.075 * float(face))
		label.rotation.y = 0.0 if face > 0.0 else PI
		label.double_sided = false
		root.add_child(label)


func _add_flag(parent: Node, pos: Vector3, color: Color) -> void:
	var root := Node3D.new()
	root.position = Vector3(pos.x, height_at(pos.x, pos.z), pos.z)
	parent.add_child(root)
	_box(root, Vector3(0.14, 3.8, 0.14), Vector3(0, 1.9, 0), _std(Color(0.3, 0.22, 0.14)))
	_box(root, Vector3(1.3, 1.5, 0.04), Vector3(0.7, 3.0, 0), _std(color, 0.8, 0.4))


func _build_signs() -> void:
	var signs := Node3D.new()
	signs.name = "Penunjuk"
	add_child(signs)
	_add_sign(signs, Vector3(-7.5, 0, 63.5), 0.0, "PERSIMPANGAN TANJUNG\nBarat (kiri): Kebun Cermin\nTimur (kanan): Ruang Pemberat\nUtara (lurus): Tebing & Mercusuar\nKedua puzzle bebas urutan", Color(1.0, 0.9, 0.65))
	_add_sign(signs, Vector3(7.5, 0, 63.5), PI, "Kembali ke selatan:\nKemah Pantai (titik aman)", Color(0.7, 0.9, 1.0))
	_add_flag(signs, Vector3(-9.5, 0, 59.0), Color(0.35, 0.75, 0.6))
	_add_flag(signs, Vector3(9.5, 0, 59.0), Color(0.95, 0.5, 0.25))
	_add_flag(signs, Vector3(-3.5, 0, 46.0), Color(0.3, 0.5, 0.95))
	_add_sign(signs, Vector3(-37.0, 0, 64.5), 0.0, "Checkpoint Kebun Cermin\nTaman cermin di utara 18 m", Color(0.7, 1.0, 0.8))
	_add_sign(signs, Vector3(-24.0, 0, 64.5), PI, "Kembali ke Persimpangan\n(timur, sekitar 30 m)", Color(0.7, 0.9, 1.0))
	_add_sign(signs, Vector3(24.5, 0, 64.5), 0.0, "Checkpoint Ruang Pemberat\nAula di utara 18 m", Color(1.0, 0.85, 0.6))
	_add_sign(signs, Vector3(38.0, 0, 64.5), PI, "Kembali ke Persimpangan\n(barat, sekitar 30 m)", Color(0.7, 0.9, 1.0))
	_add_sign(signs, Vector3(-9.0, 0, 37.0), 0.0, "GERBANG PENJAGA\nPemanah berlindung di utara\nGunakan dinding reruntuhan", Color(1.0, 0.8, 0.7))
	_add_sign(signs, Vector3(-9.0, 0, 21.5), 0.0, "KAKI TEBING\nCheckpoint di sini\nBarat laut: Punggung Tebing (menanjak)\nTimur laut: Mercusuar (setelah artefak)", Color(1.0, 0.9, 0.65))
	_add_sign(signs, Vector3(-33.0, 1.2, 9.0), 0.0, "Jalur tebing\nLompatan pendek di depan\nTekan lompat sebelum tepi", Color(1.0, 0.85, 0.6))
	var g1: Vector3 = anchor_positions[&"gap1_start"]
	var g2: Vector3 = anchor_positions[&"gap2_start"]
	_add_sign(signs, Vector3(g1.x + 5.0, 0, g1.z + 4.0), -0.5, "Celah pertama\nLebar 4 m, kedalaman 1 m", Color(1.0, 0.85, 0.6))
	_add_sign(signs, Vector3(g2.x + 5.0, 0, g2.z + 4.0), 0.4, "Celah kedua\nJatuh = hanya turun 1 m", Color(1.0, 0.85, 0.6))
	_add_sign(signs, Vector3(-41.0, SUMMIT_H, -9.0), 0.0, "PUNGGUNG TEBING\nPuncak aman - tidak ada musuh\nPintas ke kemah: tuas di puncak, lalu\ngerbang barat", Color(1.0, 0.9, 0.65))
	_add_sign(signs, Vector3(-9.0, 0.0, -21.0), 0.0, "KAKI MERCUSUAR\nPenjaga di arena utara\nCheckpoint 12 m ke barat laut", Color(1.0, 0.8, 0.7))
	_add_sign(signs, Vector3(6.0, 0.0, 70.0), PI, "Teluk timur: pondok penjaga suar\n(suplai opsional, 1 penjaga)", Color(0.7, 0.9, 1.0))


func _build_cache_corner() -> void:
	var corner := Node3D.new()
	corner.name = "Pondok"
	add_child(corner)
	var p: Vector3 = ANCHORS[&"lighthouse_cache"]
	_place_scene(corner, DUNGEON + "chest.gltf", Vector3(p.x + 2.0, 0, p.z + 2.4), 2.6)
	_place_scene(corner, DUNGEON + "torch_lit.gltf", Vector3(p.x - 4.0, 0, p.z), 0.0, 1.4)
	_place_scene(corner, DUNGEON + "torch_lit.gltf", Vector3(p.x + 4.5, 0, p.z - 3.5), 0.0, 1.4)
	_add_flag(corner, Vector3(p.x - 4.5, 0, p.z - 3.0), Color(0.95, 0.7, 0.25))
	for key: StringName in [&"symbol_checkpoint", &"energy_checkpoint", &"foothill_checkpoint", &"summit_checkpoint"]:
		var c: Vector3 = anchor_positions[key]
		for side in [-1.0, 1.0]:
			_place_scene(corner, DUNGEON + "torch_lit.gltf", Vector3(c.x + 4.5 * float(side), c.y, c.z + 3.0), 0.0, 1.4)


## Warm amber torch posts along every mandatory route (visual only, just outside the corridor).
func _build_lanterns() -> void:
	var root := Node3D.new()
	root.name = "Lentera"
	add_child(root)
	var torch := DUNGEON + "torch_lit.gltf"
	for key: StringName in [&"spawn_summit", &"spawn_symbol", &"spawn_energy", &"summit_boss", &"summit_shortcut", &"cache_spur"]:
		var line := _resample(_routes[key], 16.0)
		for i in range(1, line.size() - 1):
			var dir := (line[i + 1] - line[i - 1]).normalized()
			var side := 1.0 if i % 2 == 0 else -1.0
			var p: Vector2 = line[i] + Vector2(-dir.y, dir.x) * side * 6.6
			var k := _cell(p)
			if _s[k] < 8.0 or pad_distance(p.x, p.y) < 1.0 or _h[k] < 0.0:
				continue
			if normal_at(p.x, p.y).y < 0.85:
				continue
			_place_scene(root, torch, Vector3(p.x, _h[k], p.y), 0.0, 1.3)


func _resample(pts: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if pts.size() < 2:
		return pts
	var carry := 0.0
	out.append(pts[0])
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg := a.distance_to(b)
		var t := spacing - carry
		while t <= seg:
			out.append(a.lerp(b, t / seg))
			t += spacing
		carry = seg - (t - spacing)
	return out


## Amber warning posts on both lips of each jump gap.
func _build_gap_markers() -> void:
	var root := Node3D.new()
	root.name = "Celah"
	add_child(root)
	var post := _std(Color(0.2, 0.2, 0.22))
	for g in _gaps:
		var dir: Vector2 = g["dir"]
		var perp := Vector2(-dir.y, dir.x)
		for end_key in ["start", "end"]:
			var base: Vector3 = g[end_key]
			var out_dir := -dir if end_key == "start" else dir
			for side in [-1.0, 1.0]:
				var q := Vector2(base.x, base.z) + perp * float(side) * 4.2 + out_dir * 0.6
				var y := height_at(q.x, q.y)
				_box(root, Vector3(0.3, 1.5, 0.3), Vector3(q.x, y + 0.75, q.y), post)
				_box(root, Vector3(0.4, 0.4, 0.4), Vector3(q.x, y + 1.7, q.y), _std(Color(1.0, 0.72, 0.28), 0.5, 2.4))


## Stone gate across the first stretch of the shortcut, sealed until the top handle opens it.
func _build_shortcut_gate() -> void:
	var pts: PackedVector2Array = _routes[&"summit_shortcut"]
	var line := _resample(pts, 1.0)
	var idx := mini(_first_outside_ring(line) + 3, line.size() - 2)
	var c := line[idx]
	var dir := (line[idx + 1] - line[idx - 1]).normalized()
	var y := height_at(c.x, c.y)
	anchor_positions[&"shortcut_gate"] = Vector3(c.x, y, c.y)
	layout["shortcut_gate"] = anchor_positions[&"shortcut_gate"]
	var root := Node3D.new()
	root.name = "GerbangPintas"
	root.position = Vector3(c.x, y, c.y)
	root.rotation.y = atan2(-dir.x, -dir.y)
	add_child(root)
	var stone := _std(Color(0.26, 0.27, 0.3))
	_gate_visual = Node3D.new()
	_gate_visual.name = "Pintu"
	root.add_child(_gate_visual)
	_box(_gate_visual, Vector3(RAIL_HALF * 2.0 + 2.0, 4.6, 0.9), Vector3(0, 2.3, 0), stone, "Slab")
	for sx in [-1.0, 1.0]:
		_box(root, Vector3(1.2, 5.4, 1.2), Vector3((RAIL_HALF + 0.9) * float(sx), 2.7, 0), stone)
		_box(root, Vector3(0.3, 0.3, 0.3), Vector3((RAIL_HALF + 0.9) * float(sx), 5.6, 0), _std(Color(1.0, 0.72, 0.28), 0.5, 2.0))
	_gate_label = Label3D.new()
	_gate_label.font = UI_THEME.body_font()
	_gate_label.font_size = 44
	_gate_label.pixel_size = 0.01
	_gate_label.outline_size = 8
	_gate_label.outline_modulate = Color("14181E")
	_gate_label.position = Vector3(0, 3.4, 0.55)
	_gate_label.double_sided = true
	_gate_visual.add_child(_gate_label)
	_gate_body = _static_box(root, "GerbangCollision", Vector3(RAIL_HALF * 2.0 + 2.0, 4.6, 0.9), Vector3(0, 2.3, 0))


func _apply_shortcut() -> void:
	if _gate_body == null:
		return
	_gate_visual.visible = not _shortcut_open
	_gate_body.get_child(0).set_deferred(&"disabled", _shortcut_open)
	_gate_label.text = "Gerbang Pintas\nTerbuka dari tuas di puncak"


## The boss-exit gate of the summit ring: sealed until the summit artifact is claimed (session status), then the exit is clear.
func _apply_summit_gate() -> void:
	if _summit_gate == null:
		return
	_summit_gate.get_node(^"PagarBatu").visible = not _summit_open
	_summit_label.visible = not _summit_open
	for cs in _summit_gate.get_node(^"PuncakCollision").get_children():
		(cs as CollisionShape3D).set_deferred(&"disabled", _summit_open)


## First resampled index of `line` that leaves the summit ring.
func _first_outside_ring(line: PackedVector2Array) -> int:
	for i in line.size():
		if not SUMMIT_RING.has_point(line[i]):
			return i
	return line.size() - 1


## Continuous stone retaining walls: both sides of the ascent from just before gap 1 to the summit, both sides of the
## shortcut from the summit to near the camp, and a ring around the summit pad open only where the three routes cross it.
## Every piece tops the hillside beside it by RAIL_RISE (more than the jump apex); the gate fills the shortcut between them.
func _build_rails() -> void:
	var ascent := _resample(_routes[&"spawn_summit"], 1.0)
	var shortcut := _resample(_routes[&"summit_shortcut"], 1.0)
	var boss := _resample(_routes[&"summit_boss"], 1.0)
	var a0 := 0
	while a0 < ascent.size() - 1 and ascent[a0].x > RAIL_ASCENT_X:
		a0 += 1
	var a1 := a0
	while a1 < ascent.size() - 1 and not SUMMIT_RING.has_point(ascent[a1]):
		a1 += 1
	var pieces: Array[Dictionary] = []
	_corridor_pieces(pieces, ascent, a0, mini(a1 + 4, ascent.size() - 1))
	var s0 := _first_outside_ring(shortcut)
	_corridor_pieces(pieces, shortcut, maxi(s0 - 4, 0), shortcut.size() - 1 - int(RAIL_CAMP_CUT))
	var openings := PackedVector2Array()
	openings.append_array(ascent.slice(maxi(a1 - 4, 0)))
	openings.append_array(shortcut.slice(0, s0 + 2))
	var gate_pieces: Array[Dictionary] = []
	_ring_pieces(pieces, openings, boss.slice(0, 40), gate_pieces)
	_emit_rails(pieces, "PagarKoridor", "PagarCollision")
	_summit_gate = _emit_rails(gate_pieces, "GerbangPuncak", "PuncakCollision")
	var centre := Vector3.ZERO
	for p in gate_pieces:
		centre += Vector3(((p["a"] as Vector2).x + (p["b"] as Vector2).x) * 0.5, 0.0, ((p["a"] as Vector2).y + (p["b"] as Vector2).y) * 0.5)
	centre /= float(maxi(gate_pieces.size(), 1))
	_summit_label = Label3D.new()
	_summit_label.font = UI_THEME.body_font()
	_summit_label.font_size = 44
	_summit_label.pixel_size = 0.01
	_summit_label.outline_size = 8
	_summit_label.outline_modulate = Color("14181E")
	_summit_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_summit_label.text = "Gerbang Puncak\nAmbil artefak puncak untuk membuka"
	_summit_label.position = Vector3(centre.x, height_at(centre.x, centre.z) + 3.4, centre.z)
	_summit_gate.add_child(_summit_label)


func _corridor_pieces(out: Array[Dictionary], line: PackedVector2Array, i0: int, i1: int) -> void:
	var last := line.size() - 1
	var i := i0
	while i < i1:
		var j := mini(i + 2, i1)
		var ta := (line[mini(i + 1, last)] - line[maxi(i - 1, 0)]).normalized()
		var tb := (line[mini(j + 1, last)] - line[maxi(j - 1, 0)]).normalized()
		for side in [-1.0, 1.0]:
			var na := Vector2(-ta.y, ta.x) * float(side)
			var nb := Vector2(-tb.y, tb.x) * float(side)
			out.append({"a": line[i] + na * RAIL_HALF, "b": line[j] + nb * RAIL_HALF, "out": (na + nb).normalized()})
		i = j


func _ring_pieces(out: Array[Dictionary], openings: PackedVector2Array, boss_exit: PackedVector2Array, gate_out: Array[Dictionary]) -> void:
	var r := SUMMIT_RING
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for e in 4:
		var p: Vector2 = corners[e]
		var q: Vector2 = corners[(e + 1) % 4]
		var d := (q - p).normalized()
		var n := Vector2(d.y, -d.x)
		if n.dot((p + q) * 0.5 - r.get_center()) < 0.0:
			n = -n
		var steps := int(p.distance_to(q))
		var k := 0
		while k < steps:
			var a := p + d * float(k)
			var b := p + d * float(mini(k + 2, steps))
			k += 2
			var open := false
			for o in openings:
				if a.distance_to(o) < RAIL_OPEN or b.distance_to(o) < RAIL_OPEN:
					open = true
					break
			if open:
				continue
			var piece := {"a": a, "b": b, "out": n}
			var at_exit := false
			for o in boss_exit:
				if a.distance_to(o) < RAIL_OPEN or b.distance_to(o) < RAIL_OPEN:
					at_exit = true
					break
			(gate_out if at_exit else out).append(piece)


func _emit_rails(pieces: Array[Dictionary], root_name: String, body_name: String) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	add_child(root)
	var body := StaticBody3D.new()
	body.name = body_name
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	root.add_child(body)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	mm.mesh = bm
	mm.instance_count = pieces.size()
	for n in pieces.size():
		var a: Vector2 = pieces[n]["a"]
		var b: Vector2 = pieces[n]["b"]
		var o: Vector2 = pieces[n]["out"]
		var d := b - a
		var length := d.length()
		var u := d / length
		var top := -1.0e9
		var base := 1.0e9
		for t in [-3.0, -1.5, 0.0, 0.5, 1.0]:
			var s := a + u * (length * float(t) if absf(t) <= 1.0 else float(t))
			base = minf(base, height_at(s.x, s.y))
			for off in [0.0, 1.5, 3.0]:
				var w := s + o * float(off)
				top = maxf(top, height_at(w.x, w.y))
		for t in [1.5, 3.0]:
			var s := b + u * float(t)
			for off in [0.0, 1.5, 3.0]:
				var w := s + o * float(off)
				top = maxf(top, height_at(w.x, w.y))
		var mid := (a + b) * 0.5
		top += RAIL_RISE
		base -= 1.0
		var size := Vector3(length + 0.5, top - base, RAIL_THICK)
		var xf := Transform3D(Basis(Vector3.UP, -atan2(d.y, d.x)), Vector3(mid.x, (top + base) * 0.5, mid.y))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.transform = xf
		body.add_child(cs)
		mm.set_instance_transform(n, xf.scaled_local(size))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PagarBatu"
	mmi.multimesh = mm
	if _rail_mat == null:
		_rail_mat = ShaderMaterial.new()
		_rail_mat.shader = load(RAIL_SHADER) as Shader
		set_process(true)
	mmi.material_override = _rail_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	return root


## The tower: dark plinth, banded shaft, gallery and lantern room whose lens glows when the beacon is lit.
func _build_tower() -> void:
	var c: Vector3 = anchor_positions[&"tower"]
	var root := Node3D.new()
	root.name = "Mercusuar"
	root.position = c
	add_child(root)
	var dark := _std(Color(0.2, 0.21, 0.25), 0.95)
	var cream := _std(Color(0.78, 0.74, 0.66), 0.9)
	var band := _std(Color(0.2, 0.28, 0.4), 0.9)
	_cylinder(root, 5.2, 6.0, 1.6, Vector3(0, 0.8, 0), dark)
	var y := 1.6
	for n in 5:
		var r0 := 4.2 - 0.3 * float(n)
		var r1 := 4.2 - 0.3 * float(n + 1)
		_cylinder(root, r1, r0, 5.0, Vector3(0, y + 2.5, 0), cream if n % 2 == 0 else band)
		y += 5.0
	_cylinder(root, 3.6, 3.6, 0.5, Vector3(0, y + 0.25, 0), dark)
	for n in 16:
		var a := float(n) / 16.0 * TAU
		_box(root, Vector3(0.12, 1.0, 0.12), Vector3(cos(a) * 3.5, y + 1.0, sin(a) * 3.5), dark)
	_glass_mat = _std(Color(0.12, 0.14, 0.17, 0.55), 0.2)
	_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass_mat.emission_enabled = true
	_cylinder(root, 2.1, 2.1, 3.2, Vector3(0, y + 2.1, 0), _glass_mat, 12)
	_lens_mat = _std(Color(0.2, 0.17, 0.12), 0.3)
	_lens_mat.emission_enabled = true
	var lens := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.9
	sphere.height = 1.8
	sphere.radial_segments = 12
	sphere.rings = 6
	lens.mesh = sphere
	lens.material_override = _lens_mat
	lens.position = Vector3(0, y + 2.1, 0)
	root.add_child(lens)
	_cylinder(root, 0.0, 2.7, 2.2, Vector3(0, y + 4.8, 0), dark, 12)
	_box(root, Vector3(0.2, 1.0, 0.2), Vector3(0, y + 6.3, 0), dark)
	_window_mat = _std(Color(0.2, 0.17, 0.12), 0.5)
	_window_mat.emission_enabled = true
	for n in 4:
		var wy := 4.5 + float(n) * 5.0
		var wr := 4.2 - 0.3 * (float(n) + 0.9)
		var a := PI + 0.35 if n % 2 == 0 else PI - 0.35
		var win := _box(root, Vector3(0.5, 1.2, 0.3), Vector3(cos(a) * wr, wy, sin(a) * wr), _window_mat)
		win.rotation.y = -a
	_box(root, Vector3(0.3, 3.0, 1.9), Vector3(-5.2, 1.5, 0), _std(Color(0.3, 0.22, 0.14)))
	_beam_mat = _std(Color(1.0, 0.76, 0.3, 0.28), 0.5)
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_pivot = Node3D.new()
	_beam_pivot.name = "Sinar"
	_beam_pivot.position = Vector3(0, y + 2.1, 0)
	root.add_child(_beam_pivot)
	for sgn in [-1.0, 1.0]:
		var beam := _box(_beam_pivot, Vector3(70.0, 1.6, 2.4), Vector3(37.0 * float(sgn), 0, 0), _beam_mat)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tower_light = OmniLight3D.new()
	_tower_light.light_color = Color(1.0, 0.74, 0.3)
	_tower_light.omni_range = 46.0
	_tower_light.light_energy = 0.0
	_tower_light.shadow_enabled = false
	_tower_light.position = Vector3(0, y + 2.1, 0)
	root.add_child(_tower_light)
	_static_cylinder(root, "TowerCollision", 4.3, 32.0, Vector3(0, 16.0, 0))
	_static_cylinder(root, "PlinthCollision", 5.8, 1.6, Vector3(0, 0.8, 0))
	_add_sign(root, Vector3(c.x - 8.0, c.y, c.z), -PI * 0.5, "MERCUSUAR TANJUNG\nLentera padam\nNyalakan suar di arena setelah\nPenjaga kalah", Color(1.0, 0.85, 0.55))
	(root.get_child(root.get_child_count() - 1) as Node3D).position = Vector3(-8.0, 0, 0)


func _apply_beacon() -> void:
	if _lens_mat == null:
		return
	var lit := _beacon_lit
	var amber := Color(1.0, 0.76, 0.3)
	_lens_mat.emission = amber if lit else Color(0.2, 0.17, 0.12)
	_lens_mat.albedo_color = amber if lit else Color(0.2, 0.17, 0.12)
	_lens_mat.emission_energy_multiplier = 5.0 if lit else 0.15
	_glass_mat.emission = amber if lit else Color(0.0, 0.0, 0.0)
	_glass_mat.albedo_color = Color(1.0, 0.8, 0.4, 0.6) if lit else Color(0.12, 0.14, 0.17, 0.55)
	_glass_mat.emission_energy_multiplier = 1.6 if lit else 0.0
	_window_mat.emission = amber if lit else Color(0.2, 0.17, 0.12)
	_window_mat.emission_energy_multiplier = 2.4 if lit else 0.1
	_tower_light.light_energy = 3.0 if lit else 0.0
	_beam_pivot.visible = lit
	set_process(lit or _rail_mat != null)


func _rebuild_decoration_nodes() -> void:
	var deco := Node3D.new()
	deco.name = "Decoration"
	add_child(deco)
	var basalt := _std(Color(0.2, 0.22, 0.26), 0.95)
	for path: String in _instances:
		var ps := _scene(path)
		if ps == null:
			continue
		var xfs: Array = _instances[path]
		var inst := ps.instantiate()
		var is_rock := path.contains("/Rock_")
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var mesh_node := mi as MeshInstance3D
			var local := _relative_transform(mesh_node, inst)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh_node.mesh
			mm.instance_count = xfs.size()
			for q in xfs.size():
				mm.set_instance_transform(q, (xfs[q] as Transform3D) * local)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			if is_rock:
				mmi.material_override = basalt
			deco.add_child(mmi)
		inst.free()
	for r in _pieces:
		var rs := _scene(r["path"])
		if rs == null:
			continue
		var rn := rs.instantiate() as Node3D
		rn.transform = r["xform"]
		deco.add_child(rn)
	var body := StaticBody3D.new()
	body.name = "DecorationCollision"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	add_child(body)
	for o in _obstacles:
		var p: Vector2 = o["pos"]
		var y := height_at(p.x, p.y)
		var h: float = o["h"]
		var cs := CollisionShape3D.new()
		if o["kind"] == &"ruin" and WALL_LIKE.has(o["piece"]):
			var bs := BoxShape3D.new()
			bs.size = Vector3(4.0, h, 1.0)
			cs.shape = bs
			cs.transform = Transform3D(Basis(Vector3.UP, o["yaw"]), Vector3(p.x, y + h * 0.5, p.y))
		elif o["kind"] == &"ruin" and o["piece"] == "rubble_large":
			var bs := BoxShape3D.new()
			bs.size = Vector3(4.4, h, 2.6)
			cs.shape = bs
			cs.transform = Transform3D(Basis(Vector3.UP, o["yaw"]), Vector3(p.x, y + h * 0.5, p.y))
		else:
			var cyl := CylinderShape3D.new()
			cyl.radius = float(o["r"])
			cyl.height = h
			cs.shape = cyl
			cs.position = Vector3(p.x, y + h * 0.5, p.y)
		body.add_child(cs)


func _relative_transform(node: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _build_anchor_markers() -> void:
	var root := Node3D.new()
	root.name = "Anchors"
	add_child(root)
	for key: StringName in anchor_positions:
		var m := Marker3D.new()
		m.name = String(key)
		m.position = anchor_positions[key]
		root.add_child(m)


# ---- Validation -----------------------------------------------------------------------------------------------------
func _in_gap(p: Vector2) -> bool:
	for g in _gaps:
		var rel := p - (g["centre"] as Vector2)
		if absf(rel.dot(g["dir"])) < GAP_WIDTH * 0.5 + 1.2:
			return true
	return false


func validate_layout() -> Dictionary:
	_ensure_decor()
	var errors: Array[String] = []
	for key: StringName in [&"spawn", &"camp", &"symbol", &"energy", &"summit", &"boss", &"symbol_checkpoint", &"energy_checkpoint",
			&"foothill_checkpoint", &"summit_checkpoint", &"boss_checkpoint", &"dock_start", &"dock_end", &"beacon", &"lighthouse_cache"]:
		var a: Vector3 = anchor_positions[key]
		if absf(height_at(a.x, a.z) - a.y) > FLAT_TOLERANCE:
			errors.append("anchor %s height %.3f != %.3f" % [key, height_at(a.x, a.z), a.y])
	for key: StringName in [&"symbol", &"energy", &"summit", &"spawn"]:
		var a: Vector3 = anchor_positions[key]
		var dx := -11.0
		while dx <= 11.0:
			var dz := -11.0
			while dz <= 11.0:
				if absf(height_at(a.x + dx, a.z + dz) - a.y) > FLAT_TOLERANCE:
					errors.append("%s +-11 m square not flat at (%.0f,%.0f)" % [key, dx, dz])
				dz += 2.0
			dx += 2.0
	var fp: Rect2 = FOOTPRINTS[&"boss"]
	var bx := fp.position.x
	while bx <= fp.end.x:
		var bz := fp.position.y
		while bz <= fp.end.y:
			if absf(height_at(bx, bz)) > FLAT_TOLERANCE:
				errors.append("boss footprint not flat at (%.0f,%.0f)" % [bx, bz])
			bz += 3.0
		bx += 3.0
	for key: StringName in _routes:
		var pts: PackedVector2Array = _routes[key]
		var hs: PackedFloat32Array = _route_hs[key]
		for i in pts.size():
			var hh := height_at(pts[i].x, pts[i].y)
			var skip := _in_gap(pts[i])
			if not skip and absf(hh - hs[i]) > 0.35:
				errors.append("route %s point %d height %.2f != %.2f" % [key, i, hh, hs[i]])
			if i > 0 and not skip and not _in_gap(pts[i - 1]):
				var run := pts[i].distance_to(pts[i - 1])
				if run > 0.01 and absf(hh - height_at(pts[i - 1].x, pts[i - 1].y)) / run > tan(deg_to_rad(14.0)):
					errors.append("route %s steep at %d" % [key, i])
	for e: Dictionary in layout["encounters"]:
		var ep: Vector3 = e["position"]
		if absf(height_at(ep.x, ep.z) - ep.y) > 0.1:
			errors.append("encounter %s not on ground (%.2f vs %.2f)" % [e["id"], height_at(ep.x, ep.z), ep.y])
	for o in _obstacles:
		var p: Vector2 = o["pos"]
		var r: float = o["r"]
		for rect: Rect2 in KEEPOUTS:
			if rect.grow(r).has_point(p):
				errors.append("solid %s inside keepout at (%.0f,%.0f)" % [o["kind"], p.x, p.y])
		var lateral := _route_d[_cell(p)] - r
		var need := 4.4 if o.get("cover", false) else 6.0
		if lateral < need:
			errors.append("solid %s too close to a route (%.1f) at (%.0f,%.0f)" % [o["kind"], lateral, p.x, p.y])
	return {"ok": errors.is_empty(), "errors": errors, "obstacles": _obstacles.size()}


## Raycasts layer-1 collision over pads and route samples (needs the tree and a physics frame).
func probe_collision() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var checked := 0
	var missed := 0
	var max_error := 0.0
	var samples: Array[Vector2] = []
	for key: StringName in _routes:
		var pts: PackedVector2Array = _routes[key]
		for i in range(0, pts.size(), 2):
			if not _in_gap(pts[i]):
				samples.append(pts[i])
	for key: StringName in anchor_positions:
		samples.append(Vector2(anchor_positions[key].x, anchor_positions[key].z))
	for p in samples:
		var from := to_global(Vector3(p.x, 40.0, p.y))
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -80.0, 0), WORLD_LAYER)
		var hit := space.intersect_ray(q)
		checked += 1
		if hit.is_empty():
			missed += 1
			continue
		var gy := to_local(hit["position"]).y
		max_error = maxf(max_error, absf(gy - height_at(p.x, p.y)))
	return {"checked": checked, "missed": missed, "max_error": max_error}
