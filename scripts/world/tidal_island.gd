extends Node3D
## Pulau 2 "Reruntuhan Pasang": a flooded canal-ruin island. Same duck-typed terrain interface as island_terrain.gd
## (anchor_positions, layout, height_at, route_names, get_route_points, get_camp_position, get_compass_targets, ...).
##
## Usage: var t := TIDAL.new(); t.configure(seed, procedural); add_child(t). configure() builds the whole layout
## (anchors, routes, encounters, potions) synchronously; _ready() builds the height field lazily and all geometry.
##
## World contract (terrain-local, X east, -Z forward, objective areas flat at y = 0):
##   spawn (0,0,77)  camp (-4,0,74)  symbol (-29,0,37)  energy (29,0,37)  summit (0,0,2)  boss (0,0,-43)
##   dock_start (0,0,-49)  dock_end (0,0,-65)  symbol_checkpoint (-31,0,58)  energy_checkpoint (31,0,58)
##   foothill_checkpoint (-4,0,20)  boss_checkpoint (-10,0,-30.5)  viewpoint (-58,0,12)  tidal_cache (-54,0,12)
## Routes: spawn_symbol, spawn_energy, spawn_summit, symbol_summit, energy_summit, summit_boss, viewpoint_spur.
## Authored traversal (heightfield, routes, pads, canals, cover) is fixed; the run seed only moves enemies inside their
## flat pads (procedural runs) and re-rolls dressing (trees, bushes, rocks, ruin pieces along canals).
## Water line is WATER_Y. The campaign session handles falls below the canal bed using its normal checkpoint rules.

signal generated(report: Dictionary)

const LAYOUT := preload("res://scripts/world/island_layout.gd")
const UI_THEME := preload("res://scripts/ui/ui_theme.gd")

const BASELINE_SEED := 20261201
const TERRAIN_SEED := 20261201
const HALF := 125.0
const CELL := 1.25
const N := 201
const WATER_Y := -0.9
const OUT_OF_BOUNDS_H := -14.0
const WORLD_LAYER := 1
const FALL_Y := -3.2
const ROUTE_HALF_WIDTH := 5.5
const ROUTE_BLEND := 16.0
const CANAL_W := 3.0
const CANAL_BED := -1.7
const CANAL_BANK := 0.62
const FLAT_TOLERANCE := 0.02

const FOREST := "res://assets/third_party/kaykit/forest_nature/"
const DUNGEON := "res://assets/third_party/kaykit/dungeon/"
const WATER_SHADER := "res://shaders/island/island_water.gdshader"

const TREE_OPEN: Array[String] = ["Tree_1_C", "Tree_2_C", "Tree_3_C", "Tree_1_A", "Tree_2_A"]
const TREE_BARE: Array[String] = ["Tree_Bare_1_A", "Tree_Bare_1_B", "Tree_Bare_2_A", "Tree_Bare_2_B"]
const BUSHES: Array[String] = ["Bush_1_A", "Bush_2_A", "Bush_3_A", "Bush_4_A", "Bush_1_C", "Bush_2_C"]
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
	&"symbol": Vector3(-29, 0, 37),
	&"energy": Vector3(29, 0, 37),
	&"summit": Vector3(0, 0, 2),
	&"boss": Vector3(0, 0, -43),
	&"dock_start": Vector3(0, 0, -49),
	&"dock_end": Vector3(0, 0, -65),
	&"symbol_checkpoint": Vector3(-31, 0, 58),
	&"energy_checkpoint": Vector3(31, 0, 58),
	&"foothill_checkpoint": Vector3(-4, 0, 20),
	&"boss_checkpoint": Vector3(-10, 0, -30.5),
	&"viewpoint": Vector3(-58, 0, 12),
	&"tidal_cache": Vector3(-54, 0, 12),
	&"fork": Vector3(0, 0, 60),
	&"encounter_warmup": Vector3(0, 0, 52),
	&"encounter_lock": Vector3(15, 0, 52),
	&"encounter_sluice": Vector3(0, 0, 34),
	&"encounter_spur": Vector3(-57, 0, 28),
}
## [center, radius_x, radius_z, blend, coast_margin, (&"rect")]. Every coast_margin >= 6 so pads never touch the beach slope.
const PAD_DEFS := {
	&"spawn": [Vector2(0, 77), 17.0, 13.0, 12.0, 6.0],
	&"fork": [Vector2(0, 60), 13.0, 11.0, 10.0, 8.0],
	&"symbol": [Vector2(-29, 37), 14.0, 14.0, 8.0, 10.0, &"rect"],
	&"energy": [Vector2(29, 37), 11.0, 9.0, 8.0, 10.0, &"rect"],
	&"summit": [Vector2(0, 2), 27.0, 24.0, 8.0, 12.0, &"rect"],
	&"boss": [Vector2(0, -42.5), 23.0, 19.5, 6.0, 6.0, &"rect"],
	&"symbol_checkpoint": [Vector2(-31, 58), 6.0, 6.0, 8.0, 10.0],
	&"energy_checkpoint": [Vector2(31, 58), 6.0, 6.0, 8.0, 10.0],
	&"viewpoint": [Vector2(-58, 12), 7.0, 7.0, 10.0, 6.0],
	&"encounter_warmup": [Vector2(0, 52), 9.0, 9.0, 8.0, 8.0],
	&"encounter_lock": [Vector2(15, 52), 8.0, 8.0, 8.0, 8.0],
	&"encounter_sluice": [Vector2(0, 34), 14.0, 14.0, 8.0, 8.0],
	&"encounter_spur": [Vector2(-57, 28), 7.0, 7.0, 8.0, 6.0],
}
const ROUTE_DEFS := {
	&"spawn_symbol": [Vector2(0, 77), Vector2(0, 62), Vector2(-14, 60), Vector2(-30, 56), Vector2(-29, 37)],
	&"spawn_energy": [Vector2(0, 77), Vector2(0, 62), Vector2(14, 60), Vector2(30, 56), Vector2(29, 37)],
	&"spawn_summit": [Vector2(0, 77), Vector2(0, 61), Vector2(0, 48), Vector2(0, 34), Vector2(0, 26), Vector2(1.5, 20), Vector2(1.5, 8), Vector2(0, 2)],
	&"symbol_summit": [Vector2(-29, 37), Vector2(-15, 37), Vector2(-6, 32), Vector2(0, 27), Vector2(1.5, 20), Vector2(1.5, 8), Vector2(0, 2)],
	&"energy_summit": [Vector2(29, 37), Vector2(15, 37), Vector2(6, 32), Vector2(0, 27), Vector2(1.5, 20), Vector2(1.5, 8), Vector2(0, 2)],
	&"summit_boss": [Vector2(0, 2), Vector2(1.5, -5), Vector2(1.5, -17), Vector2(1.5, -22), Vector2(0, -27), Vector2(0, -43)],
	&"viewpoint_spur": [Vector2(-30, 56), Vector2(-44, 57), Vector2(-55, 48), Vector2(-58, 30), Vector2(-58, 12)],
}
const ROUTE_EDGES := [
	[&"spawn", &"symbol", &"spawn_symbol"], [&"spawn", &"energy", &"spawn_energy"],
	[&"spawn", &"summit", &"spawn_summit"], [&"symbol", &"summit", &"symbol_summit"],
	[&"energy", &"summit", &"energy_summit"], [&"summit", &"boss", &"summit_boss"],
	[&"symbol", &"viewpoint", &"viewpoint_spur"],
]
## Canal polylines (fixed). Routes cross them on causeways (carving fades out near a route).
const CANAL_DEFS := [
	[Vector2(-72, -34), Vector2(-56, -30), Vector2(-47, -16), Vector2(-49, -2), Vector2(-51, 7)],
	[Vector2(-47, -16), Vector2(-43, -32), Vector2(-42, -50), Vector2(-40, -70)],
	[Vector2(74, -38), Vector2(58, -34), Vector2(48, -18), Vector2(50, -4), Vector2(52, 6)],
	[Vector2(48, -18), Vector2(44, -34), Vector2(42, -52), Vector2(40, -70)],
	[Vector2(-72, 70), Vector2(-58, 68), Vector2(-44, 72), Vector2(-38, 68)],
	[Vector2(72, 66), Vector2(56, 70), Vector2(44, 68), Vector2(37, 72)],
]
## [center, radius]: basins at canal ends.
const POOL_DEFS := [[Vector2(-51, 7), 5.0], [Vector2(52, 6), 5.0], [Vector2(-37, 69), 4.0], [Vector2(38, 72), 4.0]]
## Solid-free squares (objective anchor +-11 m plus the module footprint and a margin).
const KEEPOUTS: Array[Rect2] = [
	Rect2(-43.5, 22.5, 29.0, 29.0), Rect2(14.5, 22.5, 29.0, 29.0), Rect2(-28.0, -23.0, 56.0, 49.0),
	Rect2(-24.0, -63.0, 48.0, 41.0), Rect2(-9.0, 68.0, 18.0, 18.0),
]
const FOOTPRINTS := {
	&"symbol": Rect2(-41.0, 25.0, 24.0, 24.0), &"energy": Rect2(20.0, 30.0, 18.0, 14.0),
	&"summit": Rect2(-25.0, -20.0, 50.0, 44.0), &"boss": Rect2(-21.0, -60.0, 42.0, 35.0),
}
## [id, archetype, position, pad]
const ENCOUNTER_DEFS := [
	[&"tidal_warmup_guard", "standard", Vector3(3, 0, 53), &"encounter_warmup"],
	[&"tidal_warmup_wader", "standard", Vector3(-3, 0, 50), &"encounter_warmup"],
	[&"tidal_lock_heavy", "heavy", Vector3(15, 0, 52), &"encounter_lock"],
	[&"tidal_lock_sentry", "standard", Vector3(19, 0, 55), &"encounter_lock"],
	[&"tidal_sluice_guard", "standard", Vector3(3, 0, 33), &"encounter_sluice"],
	[&"tidal_sluice_archer", "ranged", Vector3(-1, 0, 30), &"encounter_sluice"],
	[&"tidal_cache_guard", "standard", Vector3(-57, 0, 26), &"encounter_spur"],
]
## Authored solid pieces: [piece, position, yaw, cover]. Sluice plaza walls sit between the archer (-1,30) and the flanks.
const AUTHORED_SOLIDS := [
	["wall_broken", Vector2(-8.5, 42.0), 0.0], ["wall", Vector2(8.0, 42.0), 0.0],
	["pillar", Vector2(11.5, 47.5), 0.0], ["pillar", Vector2(-7.5, 54.0), 0.0],
	["rubble_large", Vector2(8.0, 50.0), -0.3], ["rubble_large", Vector2(-50.0, 31.0), 1.2],
	["pillar", Vector2(-52.0, 22.0), 0.0], ["column", Vector2(-62.0, 7.0), 0.0], ["column", Vector2(-64.0, 17.0), 0.0],
]

# ---- Public state ---------------------------------------------------------------------------------------------------
var requested_seed := BASELINE_SEED
var procedural := false
var active_seed := BASELINE_SEED
var anchor_positions: Dictionary = {}
var layout: Dictionary = {}
var last_report: Dictionary = {}
var jump_links: Array = []

var _configured := false
var _fields_ready := false
var _decor_ready := false
var _nodes_built := false
var _h := PackedFloat32Array()
var _s := PackedFloat32Array()
var _route_d := PackedFloat32Array()
var _canal_d := PackedFloat32Array()
var _colors := PackedColorArray()
var _routes: Dictionary = {}
var _canals: Array[PackedVector2Array] = []
var _pads: Dictionary = {}
var _obstacles: Array[Dictionary] = []
var _instances: Dictionary = {}
var _pieces: Array[Dictionary] = []
var _noise_hill: FastNoiseLite
var _noise_ridge: FastNoiseLite
var _noise_coast: FastNoiseLite
var _noise_detail: FastNoiseLite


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
	if not _configured:
		configure(BASELINE_SEED, false)
	_ensure_fields()
	_ensure_decor()
	if not _nodes_built:
		_build_nodes()
	last_report = validate_layout()
	generated.emit(last_report)


func _build_layout() -> void:
	var anchors := {}
	for key: StringName in ANCHORS:
		anchors[key] = ANCHORS[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = active_seed ^ 0x71DA1
	var encounters: Array = []
	for e: Array in ENCOUNTER_DEFS:
		var pos: Vector3 = e[2]
		if procedural:
			var spread := 0.6 if e[1] == "ranged" else 1.2
			pos += Vector3(rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread, spread))
		encounters.append({"id": e[0], "archetype": e[1], "position": pos, "pad": e[3]})
	var potions: Array = [{"id": &"tidal_cache", "position": ANCHORS[&"tidal_cache"]}]
	_pads = PAD_DEFS.duplicate(true)
	_routes.clear()
	var control: Dictionary = {}
	for key: StringName in ROUTE_DEFS:
		var pts: Array = ROUTE_DEFS[key]
		_routes[key] = LAYOUT.catmull(pts)
		control[key] = pts.duplicate()
	_canals.clear()
	for c: Array in CANAL_DEFS:
		_canals.append(LAYOUT.catmull(c))
	var enc_pads: Array[StringName] = [&"encounter_warmup", &"encounter_lock", &"encounter_sluice", &"encounter_spur"]
	layout = {
		"procedural": procedural, "seed": requested_seed, "anchors": anchors, "encounters": encounters, "potions": potions,
		"camp": ANCHORS[&"camp"], "pads": _pads, "routes": control, "edges": ROUTE_EDGES.duplicate(true), "enc_pads": enc_pads,
		"footprints": FOOTPRINTS.duplicate(true), "summit_exit": Vector3(1.5, 0, -22), "boss_entrance": Vector3(0, 0, -25),
	}
	anchor_positions = anchors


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


func canal_distance(x: float, z: float) -> float:
	_ensure_fields()
	return _canal_d[_cell(Vector2(x, z))]


func route_distance(x: float, z: float) -> float:
	_ensure_fields()
	return _route_d[_cell(Vector2(x, z))]


func pad_names() -> Array:
	return _pads.keys()


func has_pad(pad: StringName) -> bool:
	return _pads.has(pad)


func get_pad_def(pad: StringName) -> Dictionary:
	var d: Array = _pads[pad]
	return {"center": d[0], "radius_x": d[1], "radius_z": d[2], "blend": d[3], "coast_margin": d[4], "rect": d.size() > 5}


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
	if canal_distance(x, z) < 14.0:
		return &"canal_ruins"
	if absf(x) > 40.0:
		return &"cliffs" if z < 0.0 else &"dunes"
	return &"causeway_plain"


func get_compass_targets() -> Array:
	var defs := [
		[&"spawn", "Titik Awal", "Dermaga Selatan"], [&"symbol", "Rumah Pompa", "Gerbang Pasang Barat"],
		[&"energy", "Katup Pasang", "Pintu Air Timur"], [&"summit", "Akuaduk", "Akuaduk Tengah"],
		[&"boss", "Gerbang Pulau", "Dermaga Utara"],
	]
	var out: Array = []
	for d: Array in defs:
		var p: Vector3 = anchor_positions[d[0]]
		out.append({"label": d[1], "position": to_global(p) if is_inside_tree() else p, "region": d[2]})
	return out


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


func _distance_field(field: PackedFloat32Array, lines: Array, cap: float) -> void:
	for pts: PackedVector2Array in lines:
		for si in range(pts.size() - 1):
			var a := pts[si]
			var b := pts[si + 1]
			var i0 := clampi(int((minf(a.x, b.x) - cap + HALF) / CELL), 0, N - 1)
			var i1 := clampi(int((maxf(a.x, b.x) + cap + HALF) / CELL) + 1, 0, N - 1)
			var j0 := clampi(int((minf(a.y, b.y) - cap + HALF) / CELL), 0, N - 1)
			var j1 := clampi(int((maxf(a.y, b.y) + cap + HALF) / CELL) + 1, 0, N - 1)
			for j in range(j0, j1 + 1):
				var z := -HALF + float(j) * CELL
				for i in range(i0, i1 + 1):
					var d := _seg_dist(Vector2(-HALF + float(i) * CELL, z), a, b)
					var k := j * N + i
					if d < field[k]:
						field[k] = d


func _coast_cap(s: float) -> float:
	if s >= -1.0:
		return WATER_Y + 1.2 * smoothstep(-1.0, 6.0, s)
	return maxf(WATER_Y - (-1.0 - s) * 2.2, OUT_OF_BOUNDS_H)


func _generate_fields() -> void:
	_noise_hill = _make_noise(TERRAIN_SEED + 1, 0.012, 4)
	_noise_ridge = _make_noise(TERRAIN_SEED + 2, 0.02, 3, FastNoiseLite.TYPE_PERLIN)
	_noise_coast = _make_noise(TERRAIN_SEED + 3, 0.018, 3)
	_noise_detail = _make_noise(TERRAIN_SEED + 5, 0.09, 2)
	if _pads.is_empty():
		_build_layout()
	var cnt := N * N
	_route_d.resize(cnt)
	_route_d.fill(99.0)
	_canal_d.resize(cnt)
	_canal_d.fill(99.0)
	_distance_field(_route_d, _routes.values(), ROUTE_BLEND + 4.0)
	_distance_field(_canal_d, _canals, 30.0)
	for pool: Array in POOL_DEFS:
		var c: Vector2 = pool[0]
		var r: float = pool[1]
		var reach := 30.0 + r
		for j in range(clampi(int((c.y - reach + HALF) / CELL), 0, N - 1), clampi(int((c.y + reach + HALF) / CELL) + 1, 0, N - 1) + 1):
			for i in range(clampi(int((c.x - reach + HALF) / CELL), 0, N - 1), clampi(int((c.x + reach + HALF) / CELL) + 1, 0, N - 1) + 1):
				var d := maxf(Vector2(-HALF + float(i) * CELL, -HALF + float(j) * CELL).distance_to(c) - r, 0.0)
				var k := j * N + i
				if d < _canal_d[k]:
					_canal_d[k] = d
	_s.resize(cnt)
	_h.resize(cnt)
	_colors.resize(cnt)
	for j in N:
		var z := -HALF + float(j) * CELL
		for i in N:
			var x := -HALF + float(i) * CELL
			var k := j * N + i
			var rd := _route_d[k]
			var cd := _canal_d[k]
			var pd := 1.0e9
			var wp := 0.0
			var ps := -1.0e9
			for key: StringName in _pads:
				var d: Array = _pads[key]
				var dp: float = LAYOUT.pad_dist(d, x, z)
				pd = minf(pd, dp)
				wp = maxf(wp, 1.0 - smoothstep(0.0, float(d[3]), dp))
				ps = maxf(ps, float(d[4]) - dp)
			var s := _land_s(x, z, rd, ps)
			_s[k] = s
			var hl := _noise_hill.get_noise_2d(x, z) * 0.5 + 0.5
			var rg := 1.0 - absf(_noise_ridge.get_noise_2d(x, z))
			var amp := 1.0 + 3.2 * smoothstep(26.0, 58.0, absf(x)) + 3.0 * (1.0 - smoothstep(-40.0, -8.0, z)) * smoothstep(18.0, 40.0, absf(x))
			var mask := smoothstep(10.0, 30.0, rd) * smoothstep(6.0, 18.0, pd) * smoothstep(6.0, 20.0, s) * smoothstep(CANAL_W + 1.0, CANAL_W + 12.0, cd)
			var micro := smoothstep(8.0, 20.0, pd) * smoothstep(8.0, 20.0, rd)
			var detail := _noise_detail.get_noise_2d(x, z)
			var h := (hl * amp + rg * rg * 1.8 * smoothstep(35.0, 60.0, absf(x)) + 0.3 * detail) * mask + 0.25 * detail * micro
			if cd < 30.0:
				var cw := smoothstep(ROUTE_HALF_WIDTH, ROUTE_HALF_WIDTH + 5.0, rd) * smoothstep(0.0, 8.0, pd)
				var prof := CANAL_BED + maxf(cd - CANAL_W, 0.0) * CANAL_BANK
				h = lerpf(h, minf(h, prof), cw)
			h = lerpf(h, 0.0, 1.0 - smoothstep(ROUTE_HALF_WIDTH, ROUTE_BLEND, rd))
			h = lerpf(h, 0.0, wp)
			_h[k] = minf(h, _coast_cap(s))
	_paint_colors()


func _land_s(x: float, z: float, route_d: float, pad_s: float) -> float:
	var q := Vector2(absf(x) - 32.0, absf(z - 14.0) - 44.0)
	var sd := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 34.0
	var s := -sd + _noise_coast.get_noise_2d(x, z) * 5.0
	s = maxf(s, 15.0 - Vector2(x + 66.0, z - 10.0).length())
	s = maxf(s, 12.0 - Vector2(x - 64.0, z + 8.0).length())
	s = maxf(s, pad_s)
	return maxf(s, 12.0 - route_d)


func normal_at_grid(i: int, j: int) -> Vector3:
	var il := maxi(i - 1, 0)
	var ir := mini(i + 1, N - 1)
	var jl := maxi(j - 1, 0)
	var jr := mini(j + 1, N - 1)
	var dx := (_h[j * N + ir] - _h[j * N + il]) / (float(ir - il) * CELL)
	var dz := (_h[jr * N + i] - _h[jl * N + i]) / (float(jr - jl) * CELL)
	return Vector3(-dx, 1.0, -dz).normalized()


func _paint_colors() -> void:
	var moss := Color(0.34, 0.54, 0.36)
	var meadow := Color(0.5, 0.62, 0.38)
	var rock := Color(0.44, 0.46, 0.47)
	var sand := Color(0.88, 0.82, 0.62)
	var wet := Color(0.5, 0.52, 0.42)
	var paving := Color(0.66, 0.62, 0.52)
	var path := Color(0.6, 0.55, 0.44)
	var bed := Color(0.27, 0.4, 0.4)
	for j in N:
		var z := -HALF + float(j) * CELL
		for i in N:
			var x := -HALF + float(i) * CELL
			var k := j * N + i
			var h := _h[k]
			var c := meadow.lerp(moss, smoothstep(0.0, 2.5, h))
			c = c.lerp(rock, smoothstep(2.5, 6.0, h))
			c = c.lerp(sand, 1.0 - smoothstep(3.0, 9.0, _s[k]))
			if h < WATER_Y + 0.4:
				c = c.lerp(wet, 0.6)
			c = c.lerp(bed, smoothstep(-0.2, -1.2, h))
			var slope := 1.0 - normal_at_grid(i, j).y
			c = c.lerp(rock * 0.9, smoothstep(0.12, 0.3, slope))
			var rd := _route_d[k] + _noise_detail.get_noise_2d(x * 1.3 + 40.0, z * 1.3) * 1.6
			c = c.lerp(path, (1.0 - smoothstep(1.8, ROUTE_HALF_WIDTH + 0.2, rd)) * 0.85)
			var pd := pad_distance(x, z)
			c = c.lerp(paving, 1.0 - smoothstep(-2.0, 1.0, pd))
			var dn := _noise_detail.get_noise_2d(x, z) * 0.06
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
	rng.seed = active_seed ^ 0x5EED5
	for a: Array in AUTHORED_SOLIDS:
		_add_piece(a[0], a[1], a[2], true, true)
	_place_causeway_posts()
	_place_canal_ruins(rng)
	_place_cape_ruins(rng)
	var occupied := {}
	_place_trees(rng, occupied)
	_place_rocks(rng, occupied)
	_place_bushes_and_grass(rng)
	_place_sea_rocks(rng)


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


func _place_causeway_posts() -> void:
	for key: StringName in _routes:
		var line := _resample(_routes[key], 4.0)
		var last := -100.0
		var run := 0.0
		for i in range(1, line.size() - 1):
			run += 4.0
			var p := line[i]
			if _canal_d[_cell(p)] > 11.0 or run - last < 12.0:
				continue
			var dir := (line[i + 1] - line[i - 1]).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var placed := false
			for side in [-1.0, 1.0]:
				var q: Vector2 = p + nrm * float(side) * 7.0
				if _clear_for(q, 0.75, 5.5, 0.0, 8.0, 0.85):
					_add_piece("pillar" if int(run) % 2 == 0 else "pillar_decorated", q, 0.0)
					placed = true
			if placed:
				last = run


func _place_canal_ruins(rng: RandomNumberGenerator) -> void:
	var table := ["wall_arched", "wall_arched", "wall_arched", "wall_broken", "pillar", "rubble_large", "wall_arched", "column"]
	for pts in _canals:
		var line := _resample(pts, 4.6)
		for i in range(1, line.size() - 1):
			var dir := (line[i + 1] - line[i - 1]).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			for side in [-1.0, 1.0]:
				if rng.randf() < 0.38:
					continue
				var piece: String = table[rng.randi() % table.size()]
				var def: Array = RUIN_PIECES[piece]
				var p: Vector2 = line[i] + nrm * float(side) * (7.6 + rng.randf_range(-0.4, 0.8))
				var yaw := atan2(-dir.y, dir.x) + rng.randf_range(-0.12, 0.12)
				if not _clear_for(p, float(def[0]), 6.5, 2.0, 8.0, 0.85):
					continue
				var overlap := false
				for o in _obstacles:
					if (o["pos"] as Vector2).distance_to(p) < float(o["r"]) + float(def[0]) - 0.3:
						overlap = true
						break
				if not overlap:
					_add_piece(piece, p, yaw)


func _place_cape_ruins(rng: RandomNumberGenerator) -> void:
	# Ruined round tower on the east cape and a smaller colonnade on the north-west cliffs.
	for centre: Vector2 in [Vector2(60.0, -8.0), Vector2(-60.0, -52.0)]:
		for n in 6:
			var ang := float(n) / 6.0 * TAU + rng.randf_range(-0.1, 0.1)
			var p := centre + Vector2(cos(ang), sin(ang)) * 5.0
			if _clear_for(p, 0.75, 6.5, 2.0, 8.0, 0.85):
				_add_piece("pillar_decorated" if n % 2 == 0 else "pillar", p, 0.0)
		var rubble := centre + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		if _clear_for(rubble, 2.2, 6.5, 2.0, 8.0, 0.9):
			_add_piece("rubble_large", rubble, rng.randf() * TAU)


func _place_trees(rng: RandomNumberGenerator, occupied: Dictionary) -> void:
	var placed := 0
	for _try in 5000:
		if placed >= 170:
			break
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		var h := height_at(p.x, p.y)
		var bare := p.y < -10.0 or canal_distance(p.x, p.y) < 18.0
		var density := 0.05 + 0.55 * smoothstep(0.4, 3.0, h)
		if rng.randf() > density:
			continue
		var scale := rng.randf_range(1.5, 2.1)
		var yaw := rng.randf() * TAU
		var pool: Array[String] = TREE_BARE if bare and rng.randf() < 0.6 else TREE_OPEN
		var model := pool[rng.randi() % pool.size()]
		var r := 0.3 * scale
		if not _clear_for(p, r, 8.0, 3.0, 10.0, 0.88) or not _cell_free(occupied, p, 4.5):
			continue
		_add_instance(FOREST + model + "_Color1.gltf", p, scale, yaw)
		_obstacles.append({"pos": p, "r": r, "kind": &"tree", "h": 4.0 * scale})
		placed += 1


func _place_rocks(rng: RandomNumberGenerator, occupied: Dictionary) -> void:
	var placed := 0
	for _try in 2500:
		if placed >= 110:
			break
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		var beach := land_depth_at(p.x, p.y) < 9.0
		var prob := 0.35 if beach else 0.2 + 0.3 * smoothstep(1.5, 5.0, height_at(p.x, p.y))
		if rng.randf() > prob:
			continue
		var scale := rng.randf_range(3.0, 6.0)
		var r := 0.28 * scale
		if not _clear_for(p, r, 8.0, 3.0, 2.0, 0.8) or not _cell_free(occupied, p, 5.0):
			continue
		_add_instance(FOREST + ROCKS[rng.randi() % ROCKS.size()] + "_Color1.gltf", p, scale, rng.randf() * TAU)
		_obstacles.append({"pos": p, "r": r, "kind": &"rock", "h": 0.5 * scale})
		placed += 1


func _place_bushes_and_grass(rng: RandomNumberGenerator) -> void:
	var bushes := 0
	var grass := 0
	for _try in 7000:
		if bushes >= 200 and grass >= 420:
			break
		var p := Vector2(rng.randf_range(-HALF, HALF), rng.randf_range(-HALF, HALF))
		var k := _cell(p)
		if _s[k] < 9.0 or _canal_d[k] < CANAL_W + 2.0 or _h[k] < 0.0 and _canal_d[k] < 8.0:
			continue
		var scale := rng.randf_range(3.0, 5.0)
		if bushes < 200 and rng.randf() < 0.35:
			if _clear_for(p, 0.4, ROUTE_HALF_WIDTH + 1.0, 1.5, 9.0, 0.8):
				_add_instance(FOREST + BUSHES[rng.randi() % BUSHES.size()] + "_Color1.gltf", p, scale, rng.randf() * TAU)
				bushes += 1
		elif grass < 420 and _route_d[k] > 2.5 and pad_distance(p.x, p.y) > 1.0:
			_add_instance(FOREST + GRASS[rng.randi() % GRASS.size()] + "_Color1.gltf", p, rng.randf_range(2.2, 3.4), rng.randf() * TAU)
			grass += 1


func _place_sea_rocks(rng: RandomNumberGenerator) -> void:
	var placed := 0
	for _try in 1500:
		if placed >= 16:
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
	_rebuild_decoration_nodes()
	_build_anchor_markers()


func _clear_nodes() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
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
	# The ground is one 80k-triangle mesh; as a caster it was re-drawn in every sun shadow cascade (~320k extra triangles
	# per frame) while only shading itself. Everything standing on it still casts onto it.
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
		m.albedo_color = Color(0.2, 0.55, 0.78, 0.72)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.25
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


func _static_box(parent: Node, nm: String, size: Vector3, pos: Vector3) -> void:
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
	var ring := _std(Color(0.45, 0.45, 0.45))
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
	light.light_energy = 1.5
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
	_add_sign(camp, Vector3(-7.0, 0, 67.0), 0.0, "Kemah Dermaga\nTitik aman - tidak ada musuh\nPersimpangan: utara 15 m", Color(0.7, 0.9, 1.0))
	# Torches lining the routes (visual only, just outside the flattened path).
	var torch := DUNGEON + "torch_lit.gltf"
	for key: StringName in [&"spawn_summit", &"spawn_symbol", &"spawn_energy", &"summit_boss"]:
		var line := _resample(_routes[key], 18.0)
		for i in range(1, line.size() - 1):
			var dir := (line[i + 1] - line[i - 1]).normalized()
			var side := 1.0 if i % 2 == 0 else -1.0
			var p: Vector2 = line[i] + Vector2(-dir.y, dir.x) * side * 6.6
			if _s[_cell(p)] < 8.0 or _canal_d[_cell(p)] < CANAL_W + 2.0:
				continue
			_place_scene(camp, torch, Vector3(p.x, height_at(p.x, p.y), p.y), 0.0, 1.3)


func _add_sign(parent: Node, pos: Vector3, yaw: float, text: String, tint: Color) -> void:
	var root := Node3D.new()
	root.name = "Papan"
	root.position = Vector3(pos.x, height_at(pos.x, pos.z), pos.z)
	root.rotation.y = yaw
	parent.add_child(root)
	var wood := _std(Color(0.36, 0.25, 0.15))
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
		label.outline_modulate = Color("211B16")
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
	_add_sign(signs, Vector3(-7.5, 0, 63.5), 0.0, "PERSIMPANGAN PASANG\nBarat (kiri): Pilar Simbol\nTimur (kanan): Jalur Energi\nUtara (lurus): Plaza Pintu Air & Puncak", Color(1.0, 0.95, 0.75))
	_add_sign(signs, Vector3(7.5, 0, 63.5), PI, "Kembali ke selatan:\nKemah Dermaga (titik aman)", Color(0.7, 0.9, 1.0))
	_add_flag(signs, Vector3(-9.5, 0, 59.0), Color(0.3, 0.75, 0.4))
	_add_flag(signs, Vector3(9.5, 0, 59.0), Color(0.95, 0.4, 0.25))
	_add_flag(signs, Vector3(-3.5, 0, 52.5), Color(0.3, 0.5, 0.95))
	_add_sign(signs, Vector3(-37.5, 0, 63.0), 0.0, "Cabang barat laut:\nTitik Pandang (tanjung)", Color(1.0, 0.95, 0.75))
	_add_sign(signs, Vector3(-37.0, 0, 51.5), 0.0, "Checkpoint Pilar Simbol\nPilar di utara 15 m", Color(0.7, 1.0, 0.8))
	_add_sign(signs, Vector3(-22.5, 0, 51.5), PI, "Kembali ke Persimpangan\n(timur, sekitar 30 m)", Color(0.7, 0.9, 1.0))
	_add_sign(signs, Vector3(22.5, 0, 51.5), 0.0, "Checkpoint Jalur Energi\nKatup di utara 15 m", Color(1.0, 0.85, 0.6))
	_add_sign(signs, Vector3(37.0, 0, 51.5), PI, "Kembali ke Persimpangan\n(barat, sekitar 30 m)", Color(0.7, 0.9, 1.0))
	_add_sign(signs, Vector3(-8.0, 0, 44.5), 0.0, "PLAZA PINTU AIR\nPemanah berlindung di utara\nGunakan dinding reruntuhan", Color(1.0, 0.8, 0.7))
	_add_sign(signs, Vector3(-52.0, 0, 16.0), PI, "Titik Pandang\nKembali: Pilar Simbol & Persimpangan\n(ikuti jalur ke tenggara)", Color(0.7, 0.9, 1.0))


func _build_cache_corner() -> void:
	var corner := Node3D.new()
	corner.name = "Tanjung"
	add_child(corner)
	_place_scene(corner, DUNGEON + "chest.gltf", Vector3(-53.0, 0, 15.5), 2.6)
	_place_scene(corner, DUNGEON + "torch_lit.gltf", Vector3(-61.0, 0, 12.0), 0.0, 1.4)
	_place_scene(corner, DUNGEON + "torch_lit.gltf", Vector3(-55.5, 0, 6.0), 0.0, 1.4)
	_add_flag(corner, Vector3(-62.5, 0, 12.0), Color(0.3, 0.6, 0.9))
	for rect_key: StringName in [&"symbol_checkpoint", &"energy_checkpoint"]:
		var c: Vector3 = anchor_positions[rect_key]
		for side in [-1.0, 1.0]:
			_place_scene(corner, DUNGEON + "torch_lit.gltf", Vector3(c.x + 4.5 * float(side), 0, c.z + 3.0), 0.0, 1.4)


func _rebuild_decoration_nodes() -> void:
	var deco := Node3D.new()
	deco.name = "Decoration"
	add_child(deco)
	for path: String in _instances:
		var ps := _scene(path)
		if ps == null:
			continue
		var xfs: Array = _instances[path]
		var inst := ps.instantiate()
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
func validate_layout() -> Dictionary:
	_ensure_decor()
	var errors: Array[String] = []
	for key: StringName in [&"spawn", &"camp", &"symbol", &"energy", &"summit", &"boss", &"symbol_checkpoint", &"energy_checkpoint",
			&"foothill_checkpoint", &"boss_checkpoint", &"viewpoint", &"tidal_cache", &"dock_start"]:
		var a: Vector3 = anchor_positions[key]
		if absf(height_at(a.x, a.z)) > FLAT_TOLERANCE:
			errors.append("anchor %s not flat (%.3f)" % [key, height_at(a.x, a.z)])
	for key: StringName in [&"symbol", &"energy", &"summit", &"spawn"]:
		var a: Vector3 = anchor_positions[key]
		var dx := -11.0
		while dx <= 11.0:
			var dz := -11.0
			while dz <= 11.0:
				if absf(height_at(a.x + dx, a.z + dz)) > FLAT_TOLERANCE:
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
		for i in pts.size():
			var hh := height_at(pts[i].x, pts[i].y)
			if hh < -0.2 or hh > 0.3:
				errors.append("route %s point %d height %.2f" % [key, i, hh])
			if i > 0:
				var run := pts[i].distance_to(pts[i - 1])
				if run > 0.01 and absf(hh - height_at(pts[i - 1].x, pts[i - 1].y)) / run > tan(deg_to_rad(14.0)):
					errors.append("route %s steep at %d" % [key, i])
	for e: Dictionary in layout["encounters"]:
		var ep: Vector3 = e["position"]
		if absf(height_at(ep.x, ep.z)) > FLAT_TOLERANCE:
			errors.append("encounter %s not flat" % e["id"])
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
