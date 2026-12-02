extends SceneTree
## Rendered performance probe for both islands: one real island_game per island, the real player camera, one stop per area.
##
## Run in a WINDOW on the real GPU (never --headless; no --fixed-fps; the normal frame loop is measured). Example:
##   C:/Godot/godot.exe --path . --rendering-driver opengl3 --resolution 1280x720 --windowed --script res://scripts/tests/island_render_profile.gd -- --qa-no-save --shots
## Engine flags worth knowing: --disable-vsync (uncapped; shows headroom, otherwise frames are quantised to the refresh rate).
##
## User args after `--` (all optional except --qa-no-save, which is mandatory so no real save is ever written):
##   --islands=1,2,3      islands to visit              --seed=42            island seed (default 42)
##   --procedural=1|0     procedural vs baseline layout --frames=240         measured frames per area
##   --settle=90          min frames after teleport     --areas=a,b          only these area names
##   --shots              PNG of the real viewport at each area       --out=<dir>  default res://tmp/closure-profile
##   --ab=motes,canopy,shadow,glow,fog   strips those atmosphere layers AFTER the build (A/B on the same scene)
##   --shadow-distance=56             change only the directional shadow distance (A/B; metres)
##   --tag=name           suffix for the output files (so A and B runs do not overwrite each other)
## Output: <out>/profile<tag>.json and a table on stdout. Exit code 1 only if the probe itself could not run.
##
## FIXTURE (the only state writes): the player is teleported onto each area anchor (ground found by a physics ray) and
## its Health is restored each frame. Nothing is silenced: enemies, boss, HUD, audio and atmosphere keep running, so an
## area whose pack woke up reports engaged>0 and its numbers include that fight. The boss altar is never pressed.
## Dock anchors are skipped (completion would be triggered). No input events are sent.
##
## WHAT IS MEASURED PER AREA
##   frame_ms median/p95/max   wall-clock gap between rendered frames (includes vsync wait unless --disable-vsync)
##   draw_calls median/max, primitives median     Performance monitors for the previous frame (Compatibility renderer)
##   engaged                   enemies not idle after settling (contaminates the area with combat)
## PER ISLAND: build_ms (instantiate+add_child, blocking), first_frames_ms (first 5 frames, shader/texture hitches),
## object/node/static-memory/video-memory deltas build -> area-visits -> freed.
## LIMITS (disclosed in the JSON too): GPU time is not measured separately (frame_ms is wall-clock); one machine/driver;
## static memory counts the engine heap, not driver memory; video-memory monitors may read 0 on Compatibility;
## object/node deltas after free can retain deferred frees and cached resources, so a small positive residue is normal.

const GAME := preload("res://scenes/world/island_game.tscn")
const LAYER_GROUND := 1
## Candidate stops in route order; anchors missing from a layout are skipped. Offsets keep the player off triggers.
const STOPS: Array[Array] = [
	[&"spawn", &"spawn", Vector3.ZERO],
	[&"camp", &"camp", Vector3.ZERO],
	[&"fork", &"fork", Vector3.ZERO],
	[&"encounter_warmup", &"encounter_warmup", Vector3.ZERO],
	[&"encounter_standard", &"encounter_standard", Vector3.ZERO],
	[&"encounter_lock", &"encounter_lock", Vector3.ZERO],
	[&"encounter_sluice", &"encounter_sluice", Vector3.ZERO],
	[&"encounter_heavy", &"encounter_heavy", Vector3.ZERO],
	[&"encounter_ranged", &"encounter_ranged", Vector3.ZERO],
	[&"encounter_spur", &"encounter_spur", Vector3.ZERO],
	[&"encounter_gate", &"encounter_gate", Vector3.ZERO],
	[&"encounter_ridge", &"encounter_ridge", Vector3.ZERO],
	[&"encounter_cove", &"encounter_cove", Vector3.ZERO],
	[&"symbol", &"symbol", Vector3(0, 0, 6)],
	[&"energy", &"energy", Vector3(0, 0, 6)],
	[&"viewpoint", &"viewpoint", Vector3.ZERO],
	[&"foothill_checkpoint", &"foothill_checkpoint", Vector3.ZERO],
	[&"summit", &"summit", Vector3(0, 0, 6)],
	[&"boss_checkpoint", &"boss_checkpoint", Vector3.ZERO],
	[&"boss_arena", &"boss", Vector3(0, 0, 12)],
	[&"beacon", &"beacon", Vector3(0, 0, 4)],
]

var _out_dir := "res://tmp/closure-profile"
var _frames := 240
var _settle := 90
var _shots := false
var _seed := 42
var _procedural := true
var _only: PackedStringArray = []
var _ab: PackedStringArray = []
var _tag := ""


func _initialize() -> void:
	_run.call_deferred()


func _arg(name: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name):
			return a.get_slice("=", 1)
	return fallback


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--qa-no-save"):
		printerr("island_render_profile: refusing to run without --qa-no-save")
		quit(1)
		return
	_out_dir = _arg("out", _out_dir)
	_frames = clampi(int(_arg("frames", "240")), 16, 600)
	_settle = clampi(int(_arg("settle", "90")), 16, 300)
	_seed = int(_arg("seed", "42"))
	_procedural = _arg("procedural", "1") != "0"
	_shots = args.has("--shots")
	_tag = _arg("tag", "")
	_only = _arg("areas", "").split(",", false)
	_ab = _arg("ab", "").split(",", false)
	var islands := _arg("islands", "1,2,3").split(",", false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	paused = false
	for i in 20:
		await process_frame
	var win := root.get_visible_rect().size
	var report := {
		"meta": {
			"seed": _seed, "procedural": _procedural, "viewport": [int(win.x), int(win.y)],
			"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
			"renderer": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
			"adapter": RenderingServer.get_video_adapter_name(), "vsync": DisplayServer.window_get_vsync_mode(),
			"refresh_hz": DisplayServer.screen_get_refresh_rate(), "frames_per_area": _frames, "settle_frames": _settle,
			"ab_stripped": Array(_ab), "headless": DisplayServer.get_name() == "headless",
			"shadow_distance": float(_arg("shadow-distance", "0")),
			"limits": "frame_ms is wall-clock (vsync-capped unless --disable-vsync); no separate GPU/CPU split (TIME_PROCESS is unreliable under --script); one machine; "
				+ "static memory = engine heap; video-mem monitors may be 0 on Compatibility; free deltas keep deferred frees.",
		},
		"islands": {},
	}
	if report["meta"]["headless"]:
		printerr("island_render_profile: headless display has no GPU; use a rendered window")
		quit(1)
		return
	for island in islands:
		var result := await _profile_island(int(island))
		if result["areas"].is_empty():
			printerr("island_render_profile: no areas measured for island ", island)
			quit(1)
			return
		report["islands"][island] = result
	var path := ProjectSettings.globalize_path("%s/profile%s.json" % [_out_dir, _tag])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("island_render_profile: cannot write ", path)
		quit(1)
		return
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	print("island_render_profile: wrote ", path)
	quit(0)


## Godot-side counters ("static_mb" = engine heap) are kept apart from the OS view ("working_set_mb", whole process incl.
## driver/GPU-mapped memory, Windows only, read through PowerShell; NaN-free: -1 when unavailable). Island-level only: the call is slow.
func _working_set_mb() -> float:
	if OS.get_name() != "Windows":
		return -1.0
	var out: Array = []
	if OS.execute("powershell", ["-NoProfile", "-Command", "(Get-Process -Id %d).WorkingSet64" % OS.get_process_id()], out) != 0 or out.is_empty():
		return -1.0
	return snappedf(String(out[0]).strip_edges().to_float() / 1048576.0, 0.1)


func _snapshot() -> Dictionary:
	return {
		"working_set_mb": _working_set_mb(),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"texture_mb": snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, 0.1),
	}


func _delta(a: Dictionary, b: Dictionary) -> Dictionary:
	var d := {}
	for k in a:
		d[k] = snappedf(float(b[k]) - float(a[k]), 0.1)
	return d


func _profile_island(index: int) -> Dictionary:
	for i in 10:
		await process_frame
	var before := _snapshot()
	var t0 := Time.get_ticks_usec()
	var game := GAME.instantiate()
	game.start_in_menu = false
	game.island_seed = _seed
	game.procedural = _procedural
	game.island_index = index
	root.add_child(game)
	var build_ms := (Time.get_ticks_usec() - t0) / 1000.0
	var result := {"build_ms": snappedf(build_ms, 0.1), "areas": {}}
	if not game._qa_mode:
		printerr("island_render_profile: game is not in QA mode; aborting to protect the save")
		game.queue_free()
		return result
	var first: Array[float] = []
	for i in 5:
		var s := Time.get_ticks_usec()
		await process_frame
		first.append((Time.get_ticks_usec() - s) / 1000.0)
	result["first_frames_ms"] = first.map(func(v): return snappedf(v, 0.1))
	_apply_ab(game)
	for i in 30:
		await process_frame
	var built := _snapshot()
	result["after_build"] = _delta(before, built)
	var health: Node = game.player.get_node_or_null("Health")
	var layout: Dictionary = game.terrain.layout
	var anchors: Dictionary = layout["anchors"]
	var camera: Camera3D = game.get_node("Camera3D")
	var island_pos := {}
	for stop in STOPS:
		var key: StringName = stop[1]
		var area: StringName = stop[0]
		if not _only.is_empty() and not _only.has(String(area)):
			continue
		var base: Vector3
		if key == &"camp":
			base = layout["camp"]
		elif anchors.has(key):
			base = anchors[key]
		else:
			continue
		var target: Vector3 = base + (stop[2] as Vector3)
		island_pos[area] = await _measure_area(game, camera, health, index, area, target)
	result["areas"] = island_pos
	var visited := _snapshot()
	result["after_visits"] = _delta(built, visited)
	game.queue_free()
	for i in 30:
		await process_frame
	var freed := _snapshot()
	result["after_free_vs_before"] = _delta(before, freed)
	_print_island(index, result)
	return result


func _ground(game: Node, p: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 80.0, p.z), Vector3(p.x, -20.0, p.z), LAYER_GROUND)
	var hit: Dictionary = space.intersect_ray(q)
	var y: float = hit["position"].y if not hit.is_empty() else game.terrain.height_at(p.x, p.z)
	return Vector3(p.x, y + 0.15, p.z)


func _measure_area(game: Node, camera: Camera3D, health: Node, index: int, area: StringName, target: Vector3) -> Dictionary:
	var player: CharacterBody3D = game.player
	player.velocity = Vector3.ZERO
	player.global_position = _ground(game, target)
	# Settle: physics lands the player, the damped camera converges, streaming/first-use costs are paid outside the sample.
	var calm := 0
	var last := camera.global_position
	var n := 0
	while n < _settle or (calm < 10 and n < _settle * 3):
		await process_frame
		n += 1
		if health != null and health.current_health < health.max_health:
			health.restore_full()
		calm = calm + 1 if camera.global_position.distance_to(last) < 0.01 else 0
		last = camera.global_position
	var frame: Array[float] = []
	var draws: Array[float] = []
	var prims: Array[float] = []
	var stamp := Time.get_ticks_usec()
	var engaged := 0
	for i in _frames:
		await process_frame
		var now := Time.get_ticks_usec()
		frame.append((now - stamp) / 1000.0)
		stamp = now
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		if health != null and health.current_health < health.max_health:
			health.restore_full()
	var enemies := game.get_node_or_null("Enemies")
	if enemies != null:
		for e in enemies.get_children():
			if e.has_method("get_state_name") and e.get_state_name() != &"idle":
				engaged += 1
	var shot := ""
	if _shots:
		shot = "%s/island%d_%s%s.png" % [_out_dir, index, area, _tag]
		root.get_texture().get_image().save_png(ProjectSettings.globalize_path(shot))
	return {
		"pos": [snappedf(target.x, 0.1), snappedf(target.y, 0.1), snappedf(target.z, 0.1)],
		"frame_ms": {"median": _pct(frame, 0.5), "p95": _pct(frame, 0.95), "max": _pct(frame, 1.0)},
		"draw_calls": {"median": _pct(draws, 0.5), "max": _pct(draws, 1.0)},
		"primitives_median": _pct(prims, 0.5),
		"engaged": engaged, "settled_frames": n, "screenshot": shot,
	}


static func _pct(values: Array[float], q: float) -> float:
	var s := values.duplicate()
	s.sort()
	if s.is_empty():
		return 0.0
	var i := clampi(int(ceil(q * s.size())) - 1, 0, s.size() - 1)
	if q == 0.5 and s.size() % 2 == 0:
		return snappedf((s[s.size() / 2 - 1] + s[s.size() / 2]) * 0.5, 0.01)
	return snappedf(s[i], 0.01)


func _apply_ab(game: Node) -> void:
	var atmo := game.get_node_or_null("Atmosphere")
	var cam: Camera3D = game.get_node("Camera3D")
	var env: Environment = game.get_node("WorldEnvironment").environment
	var distance := float(_arg("shadow-distance", "0"))
	if distance > 0.0:
		var light := game.get_node_or_null(^"KeyLight") as DirectionalLight3D
		if light != null:
			light.directional_shadow_max_distance = distance
	for what in _ab:
		match what:
			"motes":
				var m := cam.get_node_or_null("AmbientMotes")
				if m != null:
					m.free()
			"canopy":
				var c := atmo.get_node_or_null("CanopyClusters") if atmo != null else null
				if c != null:
					c.free()
			"shadow":
				var sun := game.get_node_or_null("KeyLight") as DirectionalLight3D
				if sun != null:
					sun.shadow_enabled = false
			"glow":
				env.glow_enabled = false
			"fog":
				env.fog_enabled = false


func _print_island(index: int, result: Dictionary) -> void:
	print("== Island %d: build %.1f ms, first frames %s, after_build %s, after_visits %s, after_free %s" % [
		index, result["build_ms"], str(result["first_frames_ms"]), str(result["after_build"]),
		str(result["after_visits"]), str(result["after_free_vs_before"])])
	print("%-20s %8s %8s %6s %6s %5s" % ["area", "med_ms", "p95_ms", "draws", "dmax", "enag"])
	for area in result["areas"]:
		var a: Dictionary = result["areas"][area]
		print("%-20s %8.2f %8.2f %6d %6d %5d" % [area, a["frame_ms"]["median"], a["frame_ms"]["p95"],
			int(a["draw_calls"]["median"]), int(a["draw_calls"]["max"]), a["engaged"]])
