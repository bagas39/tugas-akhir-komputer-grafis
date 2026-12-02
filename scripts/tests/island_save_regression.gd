extends SceneTree
## Save persistence regression (island_save.gd + SessionProgress export/import).
## Run: C:/Godot/godot.exe --headless --path . --script res://scripts/tests/island_save_regression.gd
## Exit 0 = all checks passed. Uses a private save path; the real user save is never touched.

const IslandSave := preload("res://scripts/world/island_save.gd")
const Campaign := preload("res://scripts/world/campaign_progress.gd")
const SessionScript := preload("res://scripts/world/session_progress.gd")
const TEST_PATH := "user://island_save_regression.json"

var _checks := 0
var _failures := 0
var _suites_done := 0
## A script error aborts a suite function silently (exit stays 0), so every suite must reach its end marker.
const EXPECTED_SUITES := 7
const MIN_CHECKS := 175


func _initialize() -> void:
	var original_path := IslandSave.save_path
	IslandSave.save_path = TEST_PATH
	IslandSave.clear_save()
	_test_roundtrip()
	_test_malformed_transaction()
	_test_prior_save_and_corruption()
	_test_voyage_migration()
	_test_campaign_identity()
	_test_killed_enemy_applied()
	_test_v4_chain()
	IslandSave.clear_save()
	IslandSave.save_path = original_path
	check(_suites_done == EXPECTED_SUITES, "all %d suites completed (got %d)" % [EXPECTED_SUITES, _suites_done])
	check(_checks >= MIN_CHECKS, "check count floor %d (got %d)" % [MIN_CHECKS, _checks])
	print("island_save_regression: %d checks, %d failures, %d suites" % [_checks, _failures, _suites_done])
	quit(1 if _failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)


func _boss_session() -> Node:
	var s: Node = SessionScript.new()
	s.checkpoint_id = &"boss_checkpoint"
	s.checkpoint_transform = Transform3D(Basis.from_euler(Vector3(0, 0.7, 0)), Vector3(12.5, 3.25, -40.0))
	s.collected_ids[&"forest_artifact"] = &"artifact"
	s.collected_ids[&"island_potion_0"] = &"potion"
	s.killed_enemy_ids[&"wolf_1"] = true
	s.killed_enemy_ids[&"golem_2"] = true
	s.puzzle_progress = {
		&"symbol_pillars": true,
		&"gatekeeper_sockets": {&"forest_artifact": true, &"energy_artifact": true},
		&"gatekeeper_started": true,
		&"gatekeeper_snapshot": {"hp": 70, "stamina": 45.5, "potions": 5},
	}
	return s


func _root(session_state: Dictionary) -> Dictionary:
	return {"version": 1, "island_seed": 9007199254740993, "procedural": true, "session": session_state,
		"player": {"hp": 70, "stamina": 45.5, "potions": 5}}


func _test_roundtrip() -> void:
	var src := _boss_session()
	check(IslandSave.write_save(_root(src.export_state())) == OK, "write ok")
	check(IslandSave.has_save(), "has_save after write")
	var root := IslandSave.read_save()
	check(root.get("island_seed") == 9007199254740993, "large seed survives disk as int")
	check(root.get("procedural") == true, "procedural flag")
	var dst: Node = SessionScript.new()
	check(dst.import_state(root["session"]), "import of disk data")
	check(dst.checkpoint_id == &"boss_checkpoint", "checkpoint id")
	check(dst.checkpoint_transform.is_equal_approx(src.checkpoint_transform), "checkpoint transform")
	check(dst.collected_ids == src.collected_ids, "collected ids")
	check(dst.killed_enemy_ids.has(&"wolf_1") and dst.killed_enemy_ids.size() == 2, "killed ids")
	check(dst.puzzle_progress.get(&"symbol_pillars") == true, "puzzle flag")
	var sockets: Dictionary = dst.puzzle_progress[&"gatekeeper_sockets"]
	check(sockets.has(&"forest_artifact") and sockets.has(&"energy_artifact") and not sockets.has(&"summit_artifact"), "partial sockets")
	var snap: Dictionary = dst.get_boss_snapshot()
	check(snap == {"hp": 70, "stamina": 45.5, "potions": 5}, "boss snapshot exact: %s" % [snap])
	check(typeof(snap["hp"]) == TYPE_INT and typeof(snap["potions"]) == TYPE_INT, "snapshot ints are ints")
	check(dst.is_boss_retry_pending(), "boss retry pending after reload")
	dst.puzzle_progress[&"gatekeeper_defeated"] = true
	dst.puzzle_progress.erase(&"gatekeeper_snapshot")
	var won: Dictionary = dst.export_state()
	check(not IslandSave.decode_session(won).is_empty(), "defeated state without snapshot is valid")
	src.free()
	dst.free()
	_suites_done += 1


func _test_malformed_transaction() -> void:
	var good_src := _boss_session()
	var good: Dictionary = good_src.export_state()
	good_src.free()
	var target := _boss_session()
	target.checkpoint_id = &"foothill_checkpoint"
	var before: Dictionary = target.export_state()
	var cases := {}
	cases["bad transform"] = _mutate(good, func(d): d["checkpoint_transform"] = [1, 2, 3])
	cases["nan transform"] = _mutate(good, func(d): d["checkpoint_transform"] = [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, INF, 0])
	cases["degenerate basis"] = _mutate(good, func(d): d["checkpoint_transform"] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	cases["bad collected kind"] = _mutate(good, func(d): d["collected"]["x"] = "sword")
	cases["killed not strings"] = _mutate(good, func(d): d["killed"] = [1, 2])
	cases["unknown puzzle key"] = _mutate(good, func(d): d["puzzle_progress"]["mystery"] = true)
	cases["flag not bool"] = _mutate(good, func(d): d["puzzle_progress"]["symbol_pillars"] = "yes")
	cases["started without snapshot"] = _mutate(good, func(d): d["puzzle_progress"].erase("gatekeeper_snapshot"))
	cases["snapshot hp zero"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_snapshot"]["hp"] = 0)
	cases["snapshot string stamina"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_snapshot"]["stamina"] = "full")
	cases["snapshot extra field"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_snapshot"]["x"] = 1)
	cases["snapshot after defeat"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_defeated"] = true)
	cases["socket false"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_sockets"]["forest_artifact"] = false)
	cases["socket unknown id"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_sockets"]["rock"] = true)
	cases["sockets not dict"] = _mutate(good, func(d): d["puzzle_progress"]["gatekeeper_sockets"] = [true])
	cases["missing killed"] = _mutate(good, func(d): d.erase("killed"))
	for label in cases:
		check(not target.import_state(cases[label]), "rejects: " + label)
		check(target.export_state() == before, "state untouched after reject: " + label)
		check(IslandSave.write_save(_root(cases[label])) == ERR_INVALID_DATA, "write refuses: " + label)
	target.free()
	_suites_done += 1


func _mutate(src: Dictionary, fn: Callable) -> Dictionary:
	var d := src.duplicate(true)
	fn.call(d)
	return d


func _test_prior_save_and_corruption() -> void:
	IslandSave.clear_save()
	check(not IslandSave.has_save(), "no save after clear")
	var session := _boss_session()
	var good_root := _root(session.export_state())
	check(IslandSave.write_save(good_root) == OK, "first write")
	var first := IslandSave.read_save()

	var bad := _root(session.export_state())
	bad["player"]["hp"] = -5
	check(IslandSave.write_save(bad) != OK, "invalid write fails")
	check(IslandSave.read_save() == first, "invalid write preserved previous save")
	check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "no tmp left after failed write")

	var changed := _root(session.export_state())
	changed["island_seed"] = 77
	check(IslandSave.write_save(changed) == OK, "overwrite ok")
	check(IslandSave.read_save()["island_seed"] == 77, "overwrite replaced save")
	check(not FileAccess.file_exists(TEST_PATH + ".bak"), "no backup left after success")

	_raw_write(TEST_PATH, "{\"version\":1,\"island_seed\":\"5\",")
	check(not IslandSave.has_save() and IslandSave.read_save().is_empty(), "truncated json is invalid")
	_raw_write(TEST_PATH, "[1,2,3]")
	check(not IslandSave.has_save(), "non-dictionary json is invalid")
	_raw_write(TEST_PATH, JSON.stringify({"version": 99, "island_seed": "1", "procedural": true,
		"session": session.export_state(), "player": {"hp": 1, "stamina": 0, "potions": 0}}))
	check(not IslandSave.has_save(), "wrong version is invalid")
	_raw_write(TEST_PATH, "x".repeat(IslandSave.MAX_BYTES + 1))
	check(not IslandSave.has_save(), "oversized file is invalid")

	# Interrupted replacement: corrupt main + valid backup -> backup is recovered.
	var out := first.duplicate()
	out["island_seed"] = str(first["island_seed"])
	_raw_write(TEST_PATH, "garbage")
	_raw_write(TEST_PATH + ".bak", JSON.stringify(out))
	check(IslandSave.read_save() == first, "valid .bak recovered when main corrupt")

	check(IslandSave.clear_save() == OK, "clear ok")
	check(not IslandSave.has_save() and not FileAccess.file_exists(TEST_PATH + ".bak"), "clear removes everything")
	session.free()
	_suites_done += 1


func _test_voyage_migration() -> void:
	var session := _boss_session()
	var payload := _root(session.export_state())
	session.free()
	payload["version"] = 2
	payload["island_seed"] = "42"
	payload["active_island"] = 2
	var cleared := payload["session"].duplicate(true) as Dictionary
	cleared["puzzle_progress"].erase("gatekeeper_snapshot")
	cleared["puzzle_progress"]["gatekeeper_defeated"] = true
	cleared["puzzle_progress"]["gatekeeper_gate_open"] = true
	cleared["puzzle_progress"]["island_completed"] = true
	payload["first_island_session"] = cleared
	_raw_write(TEST_PATH, JSON.stringify(payload))
	var loaded := IslandSave.read_save()
	check(loaded.get("active_island") == 2 and not loaded.get("at_voyage_map", true), "v2 resumes the active island and skips tutorial")
	check(IslandSave.decode_session(loaded.get("completed_island_sessions", {}).get("1")) == IslandSave.decode_session(cleared), "v2 first_island_session migrates to completed \"1\"")
	check(not loaded.has("first_island_session") and loaded.get("version") == 4, "migrated root is v4 shape")
	check(FileAccess.get_file_as_string(TEST_PATH).contains("first_island_session"), "loading a v2 file never rewrites it")
	var tutorial := loaded.duplicate()
	tutorial["active_island"] = 0
	tutorial["tutorial_step"] = 2
	tutorial["completed_island_sessions"] = {}
	check(IslandSave.write_save(tutorial) == OK and IslandSave.read_save().get("tutorial_step") == 2, "tutorial checkpoint persists")
	var previous := IslandSave.read_save()
	tutorial["at_voyage_map"] = true
	check(IslandSave.write_save(tutorial) != OK and IslandSave.read_save() == previous, "incomplete tutorial cannot park on the map")
	tutorial["at_voyage_map"] = false
	tutorial["tutorial_step"] = 3
	check(IslandSave.write_save(tutorial) != OK and IslandSave.read_save() == previous, "out-of-range tutorial checkpoint preserves the previous save")
	_suites_done += 1


func _test_campaign_identity() -> void:
	var session := _boss_session()
	var base := _root(session.export_state())
	base["island_seed"] = "42"
	session.free()
	var cleared := base["session"].duplicate(true) as Dictionary
	cleared["puzzle_progress"].erase("gatekeeper_snapshot")
	for k in ["gatekeeper_defeated", "gatekeeper_gate_open", "island_completed"]:
		cleared["puzzle_progress"][k] = true
	IslandSave.clear_save()

	# v1 (no campaign fields) migrates in memory to the current shape.
	_raw_write(TEST_PATH, JSON.stringify(base))
	var v1 := IslandSave.read_save()
	check(v1.get("version") == IslandSave.VERSION and v1.get("active_island") == 1 and not v1.get("at_voyage_map", true), "v1 migrates to island 1, not parked")
	# v2 completed Pulau 2 stays resumable.
	var v2 := base.duplicate(true)
	v2["version"] = 2
	v2["active_island"] = 2
	v2["first_island_session"] = cleared
	v2["session"]["puzzle_progress"]["island_completed"] = false
	_raw_write(TEST_PATH, JSON.stringify(v2))
	check(IslandSave.read_save().get("active_island") == 2, "v2 active island 2 with cleared predecessor loads")
	# v3 parked map after clearing island 1, and parked on island 2.
	var parked := base.duplicate(true)
	parked["version"] = 3
	parked["active_island"] = 1
	parked["at_voyage_map"] = true
	parked["session"] = cleared
	_raw_write(TEST_PATH, JSON.stringify(parked))
	check(IslandSave.read_save().get("at_voyage_map") == true, "v3 parked map on island 1 loads")
	check(Campaign.highest_unlocked(1, true) == 2 and Campaign.highest_unlocked(2, true) == 3 and Campaign.highest_unlocked(3, true) == 3, "unlock stops at the last implemented island")
	check(Campaign.highest_unlocked(0, false) == 0 and Campaign.highest_unlocked(1, false) == 1, "uncleared island unlocks nothing")
	parked["active_island"] = 2
	parked["first_island_session"] = cleared
	check(IslandSave.write_save(parked) == OK and IslandSave.read_save().get("at_voyage_map") == true, "v3 parked on island 2 round-trips")

	# Unimplemented / inconsistent identities never load, and never replace a valid save.
	var previous := IslandSave.read_save()
	var rejects := {}
	rejects["active 3 (no content)"] = _mutate(parked, func(d): d["active_island"] = 3)
	rejects["v2 active 3"] = _mutate(parked, func(d): d["version"] = 2; d["at_voyage_map"] = false; d["active_island"] = 3)
	rejects["active 2 without predecessor"] = _mutate(parked, func(d): d["first_island_session"] = {})
	rejects["active 2 uncleared predecessor"] = _mutate(parked, func(d): d["first_island_session"] = base["session"])
	rejects["active 1 with predecessor"] = _mutate(parked, func(d): d["active_island"] = 1)
	rejects["fractional active"] = _mutate(parked, func(d): d["active_island"] = 1.5)
	rejects["fractional version"] = _mutate(parked, func(d): d["version"] = 2.5)
	rejects["seed overflow"] = _mutate(parked, func(d): d["island_seed"] = "99999999999999999999")
	rejects["seed non-canonical"] = _mutate(parked, func(d): d["island_seed"] = "+5")
	rejects["seed float"] = _mutate(parked, func(d): d["island_seed"] = 1.5)
	rejects["seed plus 19 chars"] = _mutate(parked, func(d): d["island_seed"] = "+123456789012345678")
	rejects["seed int64 max + 1"] = _mutate(parked, func(d): d["island_seed"] = "9223372036854775808")
	rejects["seed int64 min - 1"] = _mutate(parked, func(d): d["island_seed"] = "-9223372036854775809")
	rejects["seed leading zero 19"] = _mutate(parked, func(d): d["island_seed"] = "0123456789012345678")
	rejects["seed minus zero"] = _mutate(parked, func(d): d["island_seed"] = "-0")
	rejects["extreme active"] = _mutate(parked, func(d): d["active_island"] = 1e300)
	rejects["extreme version"] = _mutate(parked, func(d): d["version"] = 1e300)
	rejects["extreme tutorial"] = _mutate(parked, func(d): d["tutorial_step"] = -1e300)
	for label in rejects:
		check(IslandSave.write_save(rejects[label]) == ERR_INVALID_DATA, "write refuses: " + label)
		check(IslandSave.read_save() == previous, "previous save intact after: " + label)
	check(Campaign.is_implemented(3) and not Campaign.is_implemented(4) and not Campaign.is_valid_active(4), "island 3 is the last implemented island")

	for edge in ["9223372036854775807", "-9223372036854775808", "-1", "0", "42"]:
		var edge_save := parked.duplicate(true)
		edge_save["island_seed"] = edge
		check(IslandSave.write_save(edge_save) == OK and IslandSave.read_save()["island_seed"] == int(edge), "seed boundary accepted exactly: " + edge)

	# Corrupt main + stale valid .bak: a new save must still install and clear the .bak.
	var out := previous.duplicate()
	out["island_seed"] = str(previous["island_seed"])
	_raw_write(TEST_PATH, "garbage")
	_raw_write(TEST_PATH + ".bak", JSON.stringify(out))
	var next := parked.duplicate(true)
	next["island_seed"] = 123
	check(IslandSave.write_save(next) == OK, "write succeeds over corrupt main with stale .bak")
	check(IslandSave.read_save().get("island_seed") == 123 and not FileAccess.file_exists(TEST_PATH + ".bak"), "new save installed, .bak cleared")
	IslandSave.clear_save()
	_suites_done += 1


func _test_killed_enemy_applied() -> void:
	var s: Node = SessionScript.new()
	s.killed_enemy_ids[&"wolf_1"] = true
	var dead := Node3D.new()
	dead.name = "wolf_1"
	var alive := Node3D.new()
	alive.name = "wolf_2"
	s.register_enemy(dead)
	s.register_enemy(alive)
	check(dead.is_queued_for_deletion(), "persisted-killed enemy removed on register")
	check(not alive.is_queued_for_deletion(), "other enemy kept")
	dead.free()
	alive.free()
	s.free()
	_suites_done += 1


func _cleared_state(lit: bool) -> Dictionary:
	var s := _boss_session()
	var d: Dictionary = s.export_state()
	s.free()
	d["puzzle_progress"].erase("gatekeeper_snapshot")
	for k in ["gatekeeper_defeated", "gatekeeper_gate_open", "island_completed"]:
		d["puzzle_progress"][k] = true
	if lit:
		d["puzzle_progress"]["lighthouse_beacon_lit"] = true
	return d


func _test_v4_chain() -> void:
	IslandSave.clear_save()
	var active := _boss_session_state()
	var root := {"version": 4, "island_seed": "42", "procedural": true, "active_island": 3, "tutorial_step": 0,
		"at_voyage_map": false, "completed_island_sessions": {"1": _cleared_state(false), "2": _cleared_state(false)},
		"session": active, "player": {"hp": 70, "stamina": 45.5, "potions": 5}}
	check(IslandSave.write_save(root) == OK, "v4 active island 3 with cleared 1,2 writes")
	var good := IslandSave.read_save()
	check(good.get("version") == 4 and good.get("active_island") == 3 and good["completed_island_sessions"].keys() == ["1", "2"], "v4 round-trips string-keyed chain")
	check(Campaign.predecessor_islands(3) == [1, 2] and Campaign.predecessor_islands(1).is_empty(), "predecessor prefix helper")
	# Beacon semantics.
	var lit_active := _mutate(root, func(d): d["session"] = _cleared_state(true))
	check(IslandSave.write_save(lit_active) == OK, "island 3 cleared + lit writes")
	good = IslandSave.read_save()
	var rejects := {}
	rejects["island 3 completed unlit"] = _mutate(root, func(d): d["session"] = _cleared_state(false))
	rejects["lit before boss defeated"] = _mutate(root, func(d): d["session"]["puzzle_progress"]["lighthouse_beacon_lit"] = true)
	rejects["lit without gate open"] = _mutate(root, func(d): d["session"] = _cleared_state(true); d["session"]["puzzle_progress"].erase("gatekeeper_gate_open"); d["session"]["puzzle_progress"]["island_completed"] = false)
	rejects["lit not bool"] = _mutate(root, func(d): d["session"] = _cleared_state(true); d["session"]["puzzle_progress"]["lighthouse_beacon_lit"] = 1)
	rejects["lit on island 2"] = _mutate(root, func(d): d["active_island"] = 2; d["completed_island_sessions"].erase("2"); d["session"] = _cleared_state(true))
	rejects["completed 2 lit (past island)"] = _mutate(root, func(d): d["completed_island_sessions"]["2"] = _cleared_state(true))
	rejects["completed 3 unlit in prefix"] = _mutate(root, func(d): d["active_island"] = 3; d["completed_island_sessions"]["3"] = _cleared_state(false))
	rejects["missing area 2"] = _mutate(root, func(d): d["completed_island_sessions"].erase("2"))
	rejects["missing area 1"] = _mutate(root, func(d): d["completed_island_sessions"].erase("1"))
	rejects["future area 3 for active 3"] = _mutate(root, func(d): d["completed_island_sessions"]["3"] = _cleared_state(true))
	rejects["uncleared area 2"] = _mutate(root, func(d): d["completed_island_sessions"]["2"] = _boss_session_state())
	rejects["int key"] = _mutate(root, func(d): d["completed_island_sessions"] = {1: _cleared_state(false), 2: _cleared_state(false)})
	rejects["non-canonical key"] = _mutate(root, func(d): d["completed_island_sessions"]["02"] = d["completed_island_sessions"]["2"]; d["completed_island_sessions"].erase("2"))
	rejects["completed not dict"] = _mutate(root, func(d): d["completed_island_sessions"] = [])
	rejects["active 3 omitted completed"] = _mutate(root, func(d): d.erase("completed_island_sessions"))
	rejects["v4 with legacy first key"] = _mutate(root, func(d): d["first_island_session"] = _cleared_state(false))
	rejects["active 1 with completed"] = _mutate(root, func(d): d["active_island"] = 1)
	rejects["active 4"] = _mutate(root, func(d): d["active_island"] = 4)
	rejects["v3 active 3"] = _mutate(root, func(d): d["version"] = 3; d.erase("completed_island_sessions"); d["first_island_session"] = _cleared_state(false))
	rejects["v2 active 3"] = _mutate(root, func(d): d["version"] = 2; d.erase("completed_island_sessions"); d["first_island_session"] = _cleared_state(false))
	rejects["v1 active 3"] = _mutate(root, func(d): d["version"] = 1; d.erase("completed_island_sessions"))
	rejects["v3 with completed key"] = _mutate(root, func(d): d["version"] = 3; d["active_island"] = 2; d["completed_island_sessions"].erase("2"))
	rejects["future version 5"] = _mutate(root, func(d): d["version"] = 5)
	for label in rejects:
		check(IslandSave.write_save(rejects[label]) == ERR_INVALID_DATA, "v4 write refuses: " + label)
		check(IslandSave.read_save() == good, "previous save intact after: " + label)
		if label == "int key":
			continue # JSON.stringify turns int keys into valid string keys; only the in-memory guard applies
		# A corrupt/invalid payload written straight to disk never overrides the valid .bak either.
		_raw_write(TEST_PATH, JSON.stringify(rejects[label]))
		var out := good.duplicate()
		out["island_seed"] = str(good["island_seed"])
		_raw_write(TEST_PATH + ".bak", JSON.stringify(out))
		check(IslandSave.read_save() == good, "invalid main falls back to valid .bak: " + label)
		IslandSave.clear_save()
		check(IslandSave.write_save(good) == OK, "restore good save after: " + label)
	# v2 fixture migration to chain "1", island 3 later parked on the map after clearing.
	var v2 := {"version": 2, "island_seed": "42", "procedural": true, "active_island": 2, "first_island_session": _cleared_state(false),
		"session": active, "player": {"hp": 70, "stamina": 45.5, "potions": 5}}
	_raw_write(TEST_PATH, JSON.stringify(v2))
	var mig := IslandSave.read_save()
	check(mig.get("version") == 4 and mig["completed_island_sessions"].keys() == ["1"] and mig["island_seed"] == 42, "v2 -> completed \"1\" with exact seed")
	var v3 := v2.duplicate(true)
	v3["version"] = 3
	_raw_write(TEST_PATH, JSON.stringify(v3))
	check(IslandSave.read_save()["completed_island_sessions"].keys() == ["1"], "v3 first_island_session -> completed \"1\"")
	var v4_omit := {"version": 4, "island_seed": "7", "procedural": true, "active_island": 1,
		"session": active, "player": {"hp": 70, "stamina": 45.5, "potions": 5}}
	check(IslandSave.write_save(v4_omit) == OK and IslandSave.read_save()["completed_island_sessions"].is_empty(), "v4 island 1 may omit the empty chain")
	# Island-3 partial input state.
	var partial := _mutate(root, func(d): d["session"]["puzzle_progress"]["lighthouse_mirror_angles"] = [0, 1, 2, 3, 0]; d["session"]["puzzle_progress"]["lighthouse_weight_slots"] = [5, 0, 3, 1])
	check(IslandSave.write_save(partial) == OK, "island 3 partial mirror/weight state writes")
	var dec := IslandSave.decode_session(IslandSave.read_save()["session"], 3)
	check(dec["puzzle_progress"][&"lighthouse_mirror_angles"] == [0, 1, 2, 3, 0] and dec["puzzle_progress"][&"lighthouse_weight_slots"] == [5, 0, 3, 1], "partial state round-trips")
	var floats := {"lighthouse_mirror_angles": [0.0, 1.0, 2.0, 3.0, 1.0], "lighthouse_weight_slots": [2.0, 4.0, 0.0, 5.0]}
	var norm: Variant = IslandSave.decode_progress(floats, 3)
	check(norm != null and typeof(norm[&"lighthouse_mirror_angles"][0]) == TYPE_INT and typeof(norm[&"lighthouse_weight_slots"][3]) == TYPE_INT, "loaded values normalize to ints")
	check(IslandSave.decode_progress(floats) != null, "island-agnostic runtime import accepts partial state")
	var bad := {
		"mirror short": {"lighthouse_mirror_angles": [0, 1, 2, 3]},
		"mirror long": {"lighthouse_mirror_angles": [0, 1, 2, 3, 0, 1]},
		"mirror out of range": {"lighthouse_mirror_angles": [0, 1, 2, 4, 0]},
		"mirror negative": {"lighthouse_mirror_angles": [0, 1, 2, -1, 0]},
		"mirror fractional": {"lighthouse_mirror_angles": [0, 1, 2, 1.5, 0]},
		"mirror string": {"lighthouse_mirror_angles": [0, 1, 2, "1", 0]},
		"mirror not array": {"lighthouse_mirror_angles": 3},
		"weights short": {"lighthouse_weight_slots": [0, 1, 2]},
		"weights long": {"lighthouse_weight_slots": [0, 1, 2, 3, 4]},
		"weights duplicate": {"lighthouse_weight_slots": [0, 1, 1, 2]},
		"weights out of range": {"lighthouse_weight_slots": [0, 1, 2, 6]},
		"weights fractional": {"lighthouse_weight_slots": [0, 1, 2, 2.5]},
		"weights nan": {"lighthouse_weight_slots": [0, 1, 2, NAN]},
	}
	for label in bad:
		check(IslandSave.decode_progress(bad[label], 3) == null, "island 3 rejects: " + label)
	for legacy in [0, 1, 2]:
		check(IslandSave.decode_progress({"lighthouse_mirror_angles": [0, 1, 2, 3, 0]}, legacy) == null, "island %d rejects mirror angles" % legacy)
		check(IslandSave.decode_progress({"lighthouse_weight_slots": [0, 1, 2, 3]}, legacy) == null, "island %d rejects weight slots" % legacy)
	var legacy_save := _mutate(root, func(d): d["active_island"] = 2; d["completed_island_sessions"].erase("2"); d["session"]["puzzle_progress"]["lighthouse_weight_slots"] = [0, 1, 2, 3])
	check(IslandSave.write_save(legacy_save) == ERR_INVALID_DATA, "island 2 save with weight slots refused")
	var enc: Dictionary = IslandSave.encode_progress({&"lighthouse_mirror_angles": [1, 2, 3, 0, 1]})
	check(enc.get("lighthouse_mirror_angles") == [1, 2, 3, 0, 1], "encode_progress keeps arrays")
	IslandSave.clear_save()
	_suites_done += 1


func _boss_session_state() -> Dictionary:
	var s := _boss_session()
	var d: Dictionary = s.export_state()
	s.free()
	return d


func _raw_write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
