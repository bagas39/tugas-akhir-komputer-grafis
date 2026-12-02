extends "res://scripts/tests/island_completion_regression.gd"
## Penjaga Pasang (Pulau 2) consumer-level combat regression with the real Player, Interactor and Health.
## Covers: telegraph -> lock -> active -> recovery chain order/timings per phase, target lock, the visible zone against real
## damage, block / block break, dodge (accepted, too early, one dodge per strike), phase transition mid-chain, and the
## cancelled (death) / retried / won encounter. Island 1's Penjaga Gerbang stays covered by boss_pattern_regression.gd.
## Fixture: Pulau 2 loaded from an in-memory pending_save; other enemies' AI is off; the player is placed inside or outside
## the DISPLAYED zone (never aimed by editing boss state); phase changes and death use real Health damage.
## USER SAVE SAFETY: the base class redirects the save path to scratch and verifies the real save bytes afterwards; no
## encounter write ever reaches the user's save.
## Run: C:/Godot/godot.exe --headless --fixed-fps 60 --path . --script res://scripts/tests/tidal_boss_regression.gd -- --qa-no-save

const FRAME := 1.0 / 60.0
## Mirrors gatekeeper_encounter.gd TIDAL_ATTACKS. Deliberately restated: a silent retune must fail here.
const ATTACK := {
	&"sweep": {"damage": 22, "windup": 0.95, "recovery": 1.0},
	&"slam": {"damage": 34, "windup": 1.7, "recovery": 2.2},
	&"charge": {"damage": 28, "windup": 1.35, "recovery": 1.7},
}
const NEXT_NEAR := {&"sweep": &"slam", &"slam": &"charge", &"charge": &"sweep"}
## Where the player stands before the warning locks (metres ahead of the boss).
const STAND := {&"sweep": 3.0, &"slam": 3.0, &"charge": 6.0}
const BLOCKED_DAMAGE := {&"sweep": 6, &"slam": 9, &"charge": 7}
const BLOCK_COST := {&"sweep": 17.6, &"slam": 27.2, &"charge": 22.4}

var game: Node
var player: Node
var boss: Node
var arena: Node
var snapshot_hp := 68


func _main() -> void:
	_suite = "tidal-boss"
	guard_user_save()
	var state := {
		"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D(Basis.IDENTITY, Vector3(0, 0.1, -25))),
		"collected": {"forest_artifact": "artifact", "energy_artifact": "artifact", "summit_artifact": "artifact"},
		"killed": [], "puzzle_progress": {},
	}
	var prior := state.duplicate()
	prior["puzzle_progress"] = {"gatekeeper_defeated": true, "gatekeeper_gate_open": true, "island_completed": true}
	var saved := {"version": SAVE.VERSION, "island_seed": 42, "procedural": false, "elapsed_seconds": 1.0, "active_island": 2,
		"completed_island_sessions": {"1": prior}, "session": state, "player": {"hp": 68, "stamina": 49.0, "potions": 2}}
	game = load_game(saved)
	await frames(10)
	quiet_enemies()
	player = game.player
	boss = game.boss
	arena = boss.get_arena()
	player.stamina_regen = 0.0
	check(game.island_index == 2 and boss.tidal_variant and not paused, "fixture is the unpaused Pulau 2 with the tidal variant")
	for id: StringName in ARTIFACTS:
		check(await use(game, arena.consoles[id], SOCKET_OFFSETS), "tidal socket accepts %s" % id)
	player.get_health().current_health = snapshot_hp
	player.stamina = 49.0
	player.potion_count = 2
	check(await use(game, arena.altar, ALTAR_OFFSETS), "real altar starts Penjaga Pasang")
	check(await until(func(): return boss.get_mode_name() == &"fighting", 8.0), "wake enters combat")
	check(snapshot_is(boss.get_snapshot(), snapshot_hp, 49.0, 2), "altar snapshot is the exact HP/stamina/ramuan")
	var hud: Dictionary = boss.get_hud_state()
	check(hud["name"] == "Penjaga Pasang" and hud["phase"] == 1 and hud["hp"] == 420 and hud["max_hp"] == 420, "fight opens as phase one at full health")
	player.stamina = player.max_stamina

	var only := ""
	for argument in _args:
		if argument.begins_with("--only="):
			only = argument.substr(7)
	var sections := {"zones": _test_zones, "chains": _test_phase_one_chains, "lock": _test_lock, "block": _test_block,
		"dodge": _test_dodge, "phase2": _test_phase_two, "retry": _test_cancellation_and_retry}
	for name: String in sections:
		if only.is_empty() or only.split(",").has(name):
			await (sections[name] as Callable).call()

	Input.action_release(&"block")
	Input.action_release(&"dodge")
	await shutdown_cleanly()
	_suite = "save-guard"
	restore_user_save()
	check(not only.is_empty() or _checks >= 230, "tidal boss regression ran all cases (%d checks)" % _checks)
	print("tidal_boss_regression: %d checks, %d failed" % [_checks, _failed.size()])
	quit(0 if _failed.is_empty() else 1)


# ===================================================================================================== phase one chains

func _test_phase_one_chains() -> void:
	_suite = "phase1-chain"
	for kind: StringName in [&"sweep", &"slam", &"charge"]:
		var r := await drive(kind, true, {"measure_pause": kind == &"sweep"})
		var strikes: Array = r["strikes"]
		check(strikes.size() == 2 and r["finished"], "%s: a phase-one chain is exactly two strikes then a real pause" % kind)
		var expect := kind
		var total := 0
		for i in strikes.size():
			var s: Dictionary = strikes[i]
			check(s["kind"] == expect, "%s: strike %d is %s (ebb -> surge -> flood order)" % [kind, i + 1, expect])
			check(is_equal_approx(s["windup"], ATTACK[expect]["windup"] * (1.0 if i == 0 else 0.86)), "%s: strike %d warning length %.3f" % [kind, i + 1, s["windup"]])
			check(absf(s["windup_frames"] * FRAME - s["windup"]) < 0.04, "%s: strike %d warning really lasts its advertised time" % [kind, i + 1])
			check(not s["delayed"], "%s: phase-one strikes are never delayed" % kind)
			check(s["visible_whole_strike"] and s["poly_size"] >= 3, "%s: strike %d shows a warning from first wind-up tick to last active tick" % [kind, i + 1])
			check(s["lock_stable"] and s["locked"], "%s: strike %d locks and keeps geometry and facing" % [kind, i + 1])
			check(not s["leak"], "%s: strike %d warning is gone during recovery" % [kind, i + 1])
			if i == 0:
				check(is_equal_approx(s["recovery"], 0.36) and absf(s["recovery_frames"] * FRAME - 0.36) < 0.04, "%s: phase-one interstrike reset is 0.36 s" % kind)
			else:
				check(s["final"] and is_equal_approx(s["recovery"], ATTACK[expect]["recovery"]), "%s: final recovery is the full %.1f s punish window" % [kind, ATTACK[expect]["recovery"]])
			total += int(ATTACK[expect]["damage"])
			expect = NEXT_NEAR[expect]
		check(r["damage_total"] == total and r["hp"] == 100 - total, "%s: both telegraphed strikes reach the real damage consumer (%d) %s hp %d" % [kind, total, r["damage"], r["hp"]])
		check(r["damage_frames_apart"] > 30, "%s: strikes cannot be covered by one reaction" % kind)
		if kind == &"sweep":
			check(absf(r["pause_frames"] * FRAME - 0.8) < 0.06, "pause after a phase-one chain is 0.8 s (%d frames)" % r["pause_frames"])
	# Far from the boss the follow-up closes distance instead of repeating a short attack.
	var far := await drive(&"sweep", true, {"recovery_stand": 7.0})
	check(far["strikes"].size() == 2 and far["strikes"][1]["kind"] == &"charge", "far follow-up after a sweep is the charge")
	var far_charge := await drive(&"charge", true, {"recovery_stand": 7.0})
	check(far_charge["strikes"].size() == 2 and far_charge["strikes"][1]["kind"] == &"slam", "far follow-up after a charge is the slam")


# ===================================================================================================== zone vs damage

func _test_zones() -> void:
	_suite = "zones"
	# [label, kind, (ahead, right) offset at lock, expected hit]. Tidal geometry: sweep 5.6 m / 95 deg, slam ring 4.8 m
	# centred 4.4 m ahead, charge lane 3.8 m wide (player body radius 0.35 m).
	var cases := [
		["sweep in front", &"sweep", Vector2(3.0, 0.0), true],
		["sweep near the rim", &"sweep", Vector2(4.8, 0.0), true],
		["sweep beyond the rim", &"sweep", Vector2(6.8, 0.0), false],
		["sweep side flank (wider than Island 1's 72 deg)", &"sweep", Vector2(0.0, 4.0), true],
		["sweep behind", &"sweep", Vector2(-3.0, 0.0), false],
		["sweep rear flank", &"sweep", Vector2(-1.5, 3.0), false],
		["slam ring centre", &"slam", Vector2(4.4, 0.0), true],
		["slam ring side (wider than Island 1's 4.2 m)", &"slam", Vector2(4.4, 4.6), true],
		["slam outside the ring", &"slam", Vector2(4.4, 6.0), false],
		["slam behind the boss", &"slam", Vector2(-3.0, 0.0), false],
		["charge lane centre", &"charge", Vector2(6.0, 0.0), true],
		["charge lane edge", &"charge", Vector2(6.0, 1.6), true],
		["charge beside the lane", &"charge", Vector2(6.0, 3.2), false],
		["charge behind the boss", &"charge", Vector2(-3.0, 0.0), false],
	]
	for c: Array in cases:
		var r := await drive(c[1], false, {"offset": c[2]})
		var s: Dictionary = r["strikes"][0]
		var expected: bool = c[3]
		check(s["zone_contains"] == expected, "%s: the displayed zone %s the player" % [c[0], "covers" if expected else "excludes"])
		check(r["damage"].size() == (1 if expected else 0), "%s: damage %s matches the displayed zone" % [c[0], "lands" if expected else "is avoided"])
		if expected:
			check(r["damage"][0][0] == ATTACK[c[1]]["damage"] and not r["damage"][0][1], "%s: full %d damage" % [c[0], ATTACK[c[1]]["damage"]])
		check(s["visible_whole_strike"] and s["lock_stable"], "%s: warning stays visible and locked" % c[0])


# ===================================================================================================== target lock

func _test_lock() -> void:
	_suite = "lock"
	for kind: StringName in [&"sweep", &"slam", &"charge"]:
		var r := await drive(kind, false, {"retarget": true, "offset": Vector2(-3.0, 0.0)})
		var s: Dictionary = r["strikes"][0]
		check(s["yaw_swing"] > 0.15, "%s: the warning still tracks a moving target before it locks" % kind)
		check(s["lock_stable"], "%s: after locking, geometry and facing never follow the player" % kind)
		check(r["damage"].is_empty(), "%s: stepping behind the boss after the lock avoids the strike" % kind)


# ===================================================================================================== block

func _test_block() -> void:
	_suite = "block"
	for kind: StringName in [&"sweep", &"slam", &"charge"]:
		var r := await drive(kind, false, {"block": true})
		check(r["damage"].size() == 1 and r["damage"][0][1], "%s: held guard blocks the hit" % kind)
		if r["damage"].size() == 1:
			check(r["damage"][0][0] == BLOCKED_DAMAGE[kind], "%s: blocked damage is %d (got %d)" % [kind, BLOCKED_DAMAGE[kind], r["damage"][0][0]])
			var drained: float = float(r["damage"][0][5]) - float(r["damage"][0][3])
			check(absf(drained - BLOCK_COST[kind]) < 0.8, "%s: the blocked impact drains %.1f stamina (drained %.2f)" % [kind, BLOCK_COST[kind], drained])
		check(r["hp"] == 100 - BLOCKED_DAMAGE[kind], "%s: HP only loses the reduced hit" % kind)
	var broken := await drive(&"slam", false, {"block": true, "stamina_at_active": 10.0})
	check(broken["damage"].size() == 1 and not broken["damage"][0][1] and broken["damage"][0][0] == 34, "an unaffordable guard breaks and takes the full 34")
	check(broken["hp"] == 66 and is_zero_approx(player.stamina), "a broken guard empties stamina")
	Input.action_release(&"block")


# ===================================================================================================== dodge

func _test_dodge() -> void:
	_suite = "dodge"
	await reset_fight()
	# One dodge covers one strike: the chain's follow-up lands.
	var once := await drive(&"sweep", true, {"dodge": [1]})
	check(once["damage"].size() == 1 and once["damage"][0][2] == 2 and once["damage"][0][0] == 34 and once["hp"] == 66, "dodging only the sweep leaves the slam follow-up at 34 (%s hp %d dodges %d)" % [once["damage"], once["hp"], once["dodges"]])
	await reset_fight()
	# A fresh dodge for each strike clears the whole chain.
	var clean := await drive(&"slam", true, {"dodge": [1, 2]})
	check(clean["damage"].is_empty() and clean["dodges"] == 2 and clean["hp"] == 100, "a fresh dodge for each strike avoids slam + charge entirely (%s dodges %d)" % [clean["damage"], clean["dodges"]])
	for kind: StringName in [&"sweep", &"slam", &"charge"]:
		var hit := await drive(kind, false, {})
		check(hit["damage"].size() == 1 and hit["hp"] == 100 - int(ATTACK[kind]["damage"]), "%s: control without dodging takes %d" % [kind, ATTACK[kind]["damage"]])
		var r := await drive(kind, false, {"dodge": [1]})
		check(r["damage"].is_empty() and r["hp"] == 100, "%s: a dodge timed into the strike avoids all damage (%s, dodges %d)" % [kind, r["damage"], r["dodges"]])
		check(r["dodges"] == 1 and player.stamina <= player.max_stamina - 25.0 + 0.01, "%s: the dodge really spent 25 stamina" % kind)
	for kind: StringName in [&"sweep", &"slam"]:
		var early := await drive(kind, false, {"early": [1]})
		check(early["dodges"] == 1 and early["damage"].size() == 1, "%s: a dodge that expires before the strike gives no protection" % kind)


# ===================================================================================================== phase two

func _test_phase_two() -> void:
	_suite = "phase2"
	await reset_fight()
	var health: Node = boss.get_boss_health()
	health.apply_damage(209)
	check(boss.get_hud_state()["phase"] == 1 and health.current_health == 211, "one point above half health is still phase one")
	# The transition lands while a phase-one chain is running: the chain keeps its length and its phase-one timing.
	var cross := await drive(&"sweep", true, {"damage_at_recovery": {1: 1}})
	check(boss.get_hud_state()["phase"] == 2 and health.current_health == 210, "exactly half health enters phase two")
	check(cross["strikes"].size() == 2 and cross["finished"], "phase change cannot extend a running chain")
	check(is_equal_approx(cross["strikes"][1]["windup"], ATTACK[&"slam"]["windup"] * 0.86) and not cross["strikes"][1]["delayed"], "phase change cannot retime a running chain")
	var dodged := await drive(&"sweep", true, {"dodge": [1, 2, 3]})
	check(dodged["damage"].is_empty() and dodged["hp"] == 100 and dodged["dodges"] == dodged["strikes"].size(), "a fresh dodge for each phase-two strike avoids the whole chain")
	var lengths: Array[int] = []
	var delayed_seen := 0
	var quick_seen := 0
	var kinds: Array[StringName] = [&"sweep", &"slam", &"charge", &"sweep", &"slam"]
	for n in kinds.size():
		var r := await drive(kinds[n], true, {"measure_pause": n == 2 or n == 4})
		var strikes: Array = r["strikes"]
		lengths.append(strikes.size())
		check(strikes.size() == 2 or strikes.size() == 3, "phase-two chain %d is bounded at two or three strikes (%d)" % [n, strikes.size()])
		check(r["finished"], "phase-two chain %d ends in a pause" % n)
		# Tidal rule: delayed strikes sit on a fixed parity: 2-strike chains [quick, delayed], 3-strike chains [delayed, quick, delayed].
		var pattern: Array = [false, true] if strikes.size() == 2 else [true, false, true]
		var expect := kinds[n]
		var total := 0
		for i in strikes.size():
			var s: Dictionary = strikes[i]
			check(s["kind"] == expect, "phase-two chain %d strike %d is %s" % [n, i + 1, expect])
			check(s["delayed"] == pattern[i], "phase-two chain %d strike %d delayed=%s" % [n, i + 1, pattern[i]])
			var scale: float = 1.25 if s["delayed"] else 0.82
			check(is_equal_approx(s["windup"], ATTACK[expect]["windup"] * scale), "phase-two chain %d strike %d warning %.3f" % [n, i + 1, s["windup"]])
			check(absf(s["windup_frames"] * FRAME - s["windup"]) < 0.04 and s["visible_whole_strike"] and s["lock_stable"], "phase-two chain %d strike %d warning is honest and locked" % [n, i + 1])
			if s["delayed"]:
				delayed_seen += 1
			else:
				quick_seen += 1
			if i < strikes.size() - 1:
				check(is_equal_approx(s["recovery"], 0.26), "phase-two interstrike reset is 0.26 s")
			else:
				check(s["final"] and is_equal_approx(s["recovery"], ATTACK[expect]["recovery"]), "phase-two final recovery is the full punish window")
			total += int(ATTACK[expect]["damage"])
			expect = NEXT_NEAR[expect]
		check(r["hp"] == 100 - total, "phase-two chain %d deals its telegraphed %d (%s, hp %d) %s" % [n, total, r["damage"], r["hp"], strikes.map(func(x): return [x["kind"], x["zone_contains"], x.get("ahead"), x["lock_poly"].size()])])
		if n == 2:
			# The roar queued by the phase change plays in the first pause that is actually waited out.
			check(r["pause_frames"] * FRAME > 0.45 + 0.5, "the phase change roar delays the next attack (%d frames)" % r["pause_frames"])
		elif n == 4:
			check(absf(r["pause_frames"] * FRAME - 0.45) < 0.06, "pause after a phase-two chain is 0.45 s (%d frames)" % r["pause_frames"])
	check(lengths.has(2) and lengths.has(3), "phase two alternates two- and three-strike chains (%s)" % [lengths])
	check(delayed_seen > 0 and quick_seen > 0, "phase two exposes both quick and delayed warnings")


# ===================================================================================================== cancel / retry / win

func _test_cancellation_and_retry() -> void:
	_suite = "retry"
	# 1) The player is killed by an actual pending strike.
	check(await until(func(): return boss.get_attack_state() == &"pause", 12.0), "ready for the lethal chain")
	player.get_health().restore_full()
	player.stamina = player.max_stamina
	player.receive_damage(79)  # 21 HP left: the sweep (22) is lethal through the real damage callback
	player.potion_count = 0
	stand(3.0)
	check(boss.force_attack(&"sweep", true), "retry: lethal chain begins")
	for tick in 240:
		if boss.get_mode_name() == &"player_down":
			break
		stand(3.0)
		await physics_frame
	check(boss.get_mode_name() == &"player_down" and player.is_dead(), "a real lethal hit sends the encounter to player_down")
	check(not boss.is_telegraph_visible() and boss.get_attack_state() == &"pause" and boss.get_attack_timing()["chain_index"] == 0, "player death clears the warning and the pending chain")
	await retried_cleanly("lethal strike")

	# 2) Death from an outside source in the middle of a LOCKED phase-two warning.
	boss.get_boss_health().apply_damage(210)
	check(boss.get_hud_state()["phase"] == 2, "second attempt reaches phase two through real damage")
	check(await until(func(): return boss.get_attack_state() == &"pause", 12.0), "phase two ready for the cancelled warning")
	player.stamina = player.max_stamina
	stand(3.0)
	check(boss.force_attack(&"slam", true), "retry: phase-two chain begins")
	check(await until(func(): return boss.get_attack_state() == &"windup" and boss.get_attack_timing()["locked"], 4.0), "warning reaches its lock")
	check(boss.is_telegraph_visible(), "locked warning is visible before the cancel")
	player.receive_damage(100000)
	await physics_frame
	check(boss.get_mode_name() == &"player_down" and not boss.is_telegraph_visible(), "death during a locked warning hides it immediately")
	await retried_cleanly("locked warning")

	# 3) Victory cuts a visible warning permanently.
	check(await until(func(): return boss.get_attack_state() == &"pause", 12.0), "ready for the victory chain")
	stand(3.0)
	check(boss.force_attack(&"slam", true), "victory: chain begins")
	check(await until(func(): return boss.get_attack_state() == &"windup", 2.0) and boss.is_telegraph_visible(), "victory: a warning is on screen")
	var hp_before: int = player.get_health().current_health
	boss.get_boss_health().apply_damage(boss.get_boss_health().current_health)
	for tick in 360:
		stand(3.0)
		await physics_frame
	check(boss.is_won() and boss.get_attack_state() == &"pause" and not boss.is_telegraph_visible(), "boss death permanently cuts its chain and warning")
	check(player.get_health().current_health == hp_before and boss.get_attack_timing()["chain_index"] == 0, "no pending strike damages the player after victory")
	check(not game.session.puzzle_progress.has(&"gatekeeper_snapshot") and game.session.puzzle_progress.get(&"gatekeeper_defeated", false), "victory clears the retry snapshot and records the defeat")
	check(await until(func(): return boss.get_status().contains("terbuka"), 9.0), "victory opens the dock gate")


## A real death + retry: puts the boss back at its home (open floor around it), phase one, full health.
func reset_fight() -> void:
	Input.action_release(&"block")
	check(await until(func(): return boss.get_attack_state() == &"pause" and boss.get_mode_name() == &"fighting", 14.0), "reset: ready")
	player.receive_damage(100000)
	check(await until(func(): return boss.get_mode_name() == &"rearmed", 12.0), "reset: boss rearmed after the real death")
	check(await use(game, arena.altar, ALTAR_OFFSETS), "reset: altar restarts the fight")
	check(await until(func(): return boss.get_mode_name() == &"fighting", 8.0), "reset: fighting again")


## After a death: respawn at the altar with the exact altar resources, a fresh full-health phase-one boss and a clean first chain.
func retried_cleanly(label: String) -> void:
	check(await until(func(): return boss.get_mode_name() == &"rearmed", 12.0), "%s: respawn returns the boss to the retry altar" % label)
	check(not player.is_dead() and resources_match(resources(player), snapshot_hp, 49.0, 2), "%s: retry restores the original resource snapshot, not a heal" % label)
	var hud: Dictionary = boss.get_hud_state()
	check(hud["phase"] == 1 and hud["hp"] == 420 and boss.get_attack_state() == &"pause" and not boss.is_telegraph_visible(), "%s: boss is whole, phase one and idle" % label)
	check(boss.get_attack_timing()["chain_index"] == 0 and not boss.get_attack_timing()["locked"], "%s: no chain progress survives" % label)
	var hp: int = player.get_health().current_health
	await frames(150)
	check(player.get_health().current_health == hp and boss.get_attack_state() == &"pause", "%s: no stale strike reaches the rearmed player" % label)
	check(await use(game, arena.altar, ALTAR_OFFSETS), "%s: retry altar restarts the fight" % label)
	check(await until(func(): return boss.get_mode_name() == &"fighting", 8.0), "%s: wake enters combat again" % label)
	check(snapshot_is(boss.get_snapshot(), snapshot_hp, 49.0, 2), "%s: the retry keeps the original snapshot" % label)
	player.stamina = player.max_stamina
	var fresh := await drive(&"sweep", true, {})
	check(fresh["strikes"].size() == 2 and is_equal_approx(fresh["strikes"][0]["windup"], 0.95) and is_equal_approx(fresh["strikes"][1]["windup"], 1.7 * 0.86), "%s: the first chain is a clean phase-one chain" % label)


# ===================================================================================================== chain driver

## Teleports onto the real floor under `pos` (a dodge is only accepted while grounded).
func put(pos: Vector3) -> void:
	var body: Node3D = boss.get_boss()
	var query := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 3.0, pos + Vector3.DOWN * 3.0, 1, [body.get_rid(), player.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	pos.y = (hit["position"].y + 0.03) if not hit.is_empty() else body.global_position.y + 0.1
	player.global_position = pos
	player.velocity = Vector3.ZERO


func place(ahead: float, right_offset: float) -> void:
	var body: Node3D = boss.get_boss()
	var forward: Vector3 = body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := forward.cross(Vector3.UP).normalized()
	put(body.global_position + forward * ahead + right * right_offset)


## Player stance. The arena is 36 m wide and 30 m deep with the altar in front of the boss's home, and the boss turns at a
## limited rate. The player stands where the boss needs the smallest turn that still has free space (its heading, then
## either side, then the arena centre), so zones are never clipped by the altar or a wall and no strike misses through
## turn lag. `reach` is the free distance required along that direction (a charge lane needs far more than a sweep).
func stand(distance: float, reach := 0.0) -> void:
	var body: Node3D = boss.get_boss()
	var heading: Vector3 = body.global_basis.z
	heading.y = 0.0
	heading = heading.normalized()
	var center: Vector3 = boss.global_basis.x
	center.y = 0.0
	center = center.normalized()
	if boss.to_local(body.global_position).x > 0.5:
		center = -center
	var side := heading.cross(Vector3.UP).normalized()
	var space := body.get_world_3d().direct_space_state
	var need := maxf(reach, distance + 3.0)
	var dir := center
	for candidate: Vector3 in [heading, side, -side, center]:
		if lane_free(space, body, candidate, need):
			dir = candidate
			break
	put(body.global_position + dir * distance)


## Same probes as the boss's own lane: chest and knee height, centre and both edges of the 3.8 m lane.
func lane_free(space: PhysicsDirectSpaceState3D, body: Node3D, dir: Vector3, length: float) -> bool:
	var right := dir.cross(Vector3.UP).normalized()
	for height in [1.2, 0.45]:
		for lateral in [-1.9, 0.0, 1.9]:
			var from: Vector3 = body.global_position + Vector3.UP * height + right * lateral
			var query := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1, [body.get_rid(), player.get_rid()])
			if not space.intersect_ray(query).is_empty():
				return false
	return true


func place_rel(offset: Vector2) -> void:
	place(offset.x, offset.y)


func press(action: StringName, pressed: bool) -> void:
	var event: InputEvent = InputMap.action_get_events(action)[0].duplicate()
	if event is InputEventKey or event is InputEventMouseButton:
		event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()  # deliver now, so the press is queued before the next physics tick reads it


## Runs one forced attack (or chain) against the real player.
## spec: offset (ahead,right at lock), retarget, block, stamina, dodge[idx], early[idx], recovery_stand, measure_pause,
## damage_at_recovery{idx: amount}. Returns strikes[], damage[[amount, blocked, strike, stamina]], hp, dodges, finished, ...
func drive(kind: StringName, chain: bool, spec: Dictionary) -> Dictionary:
	Input.action_release(&"block")
	press(&"dodge", false)
	await physics_frame
	var guard: bool = spec.get("block", false)
	var strikes: Array[Dictionary] = []
	var damage: Array = []
	var current := [0]
	var before := [player.stamina]
	var received := func(amount: int, blocked: bool):
		damage.append([amount, blocked, current[0], player.stamina, Engine.get_physics_frames(), before[0]])
	player.damage_taken.connect(received)
	# The autonomous pause can lapse while the guard rises, so retry until a force lands at a pause.
	var forced := false
	for attempt in 4:
		if guard:
			Input.action_press(&"block")  # held through the wait; drained stamina is restored below
		check(await until(func(): return boss.get_attack_state() == &"pause", 14.0), "%s: ready for a forced attack" % kind)
		player.get_health().restore_full()
		player.stamina = float(spec.get("stamina", player.max_stamina))
		stand(3.0)
		damage.clear()
		if guard:
			await until(func(): return player.is_blocking(), 0.3)
		if boss.force_attack(kind, chain):
			forced = true
			break
	check(forced, "%s: force_attack accepted" % kind)
	var seen := 0
	var dodges := 0
	var prev := &"pause"
	var s: Dictionary = {}
	var rec: Dictionary = {}
	var fixed := Vector3.ZERO
	var press_tick := -10
	var finished := false
	var ticks_in_windup := 0
	var result := {"pause_frames": 0}
	for tick in 1800:
		var state: StringName = boss.get_attack_state()
		var timing: Dictionary = boss.get_attack_timing()
		var index: int = timing["chain_index"]
		var tele: Node = boss.get_telegraph()
		var frame := Engine.get_physics_frames()
		before[0] = player.stamina
		if state == &"windup" and index != seen:
			seen = index
			current[0] = index
			ticks_in_windup = 0
			s = {"kind": boss.get_attack_kind(), "windup": float(timing["duration"]), "delayed": bool(timing["delayed"]),
				"windup_start": frame, "windup_frames": 0, "visible_whole_strike": boss.is_telegraph_visible(), "poly_size": 0,
				"locked": false, "lock_stable": true, "lock_poly": PackedVector2Array(), "lock_yaw": 0.0, "leak": false,
				"recovery": 0.0, "recovery_frames": 0, "recovery_start": 0, "final": false, "zone_contains": false,
				"first_yaw": boss.get_boss().global_rotation.y, "yaw_swing": 0.0}
			strikes.append(s)
		if not s.is_empty() and state == &"windup":
			ticks_in_windup += 1
			s["visible_whole_strike"] = s["visible_whole_strike"] and boss.is_telegraph_visible()
			s["poly_size"] = (tele.polygon as PackedVector2Array).size()
			if not bool(timing["locked"]):
				if spec.get("retarget", false) and ticks_in_windup > 3:
					place(1.5, 5.0)  # step well off the original aim while the warning still tracks
				else:
					stand(float(STAND[s["kind"]]), 9.0 if s["kind"] == &"charge" else 0.0)
				s["yaw_swing"] = absf(angle_difference(s["first_yaw"], boss.get_boss().global_rotation.y))
		if not s.is_empty() and (state == &"windup" or state == &"active") and bool(timing["locked"]):
			var body: Node3D = boss.get_boss()
			if not s["locked"]:
				s["locked"] = true
				s["lock_poly"] = (tele.polygon as PackedVector2Array).duplicate()
				s["lock_yaw"] = body.global_rotation.y
				# Stand inside the displayed zone relative to where the boss really locked (turn lag may leave it short of
				# the stance point); only an explicit offset changes that.
				if seen == 1 and spec.has("offset"):
					place_rel(spec["offset"])
				else:
					var ahead := float(STAND[s["kind"]])
					if s["kind"] == &"charge":
						# A lane near a wall or the altar is shorter than 6 m: stand inside the lane that was displayed.
						var heading := Vector2(body.global_basis.z.x, body.global_basis.z.z).normalized()
						var reach := 0.0
						for vertex: Vector2 in s["lock_poly"]:
							reach = maxf(reach, (vertex - Vector2(body.global_position.x, body.global_position.z)).dot(heading))
						ahead = minf(ahead, reach - 1.0)
					s["ahead"] = ahead
					place_rel(Vector2(ahead, 0.0))
				fixed = player.global_position
				s["zone_contains"] = tele.contains_circle(fixed)
			else:
				s["lock_stable"] = s["lock_stable"] and s["lock_poly"] == tele.polygon and is_equal_approx(s["lock_yaw"], body.global_rotation.y)
			put(fixed)
		if state == &"windup" and index in spec.get("early", []) and not s.get("early_done", false):
			if float(timing["elapsed"]) >= float(timing["duration"]) - 0.42:
				s["early_done"] = true
				press(&"dodge", true)
				press_tick = tick
				dodges += 1
		if state == &"active" and prev != &"active" and spec.has("stamina_at_active"):
			player.stamina = float(spec["stamina_at_active"])  # still guarding, but the impact is unaffordable
		if state == &"active" and not s.is_empty():
			s["visible_whole_strike"] = s["visible_whole_strike"] and boss.is_telegraph_visible()
			if index in spec.get("dodge", []) and not s.get("dodged", false):
				var hit_time := 0.08 if s["kind"] == &"sweep" else (0.125 if s["kind"] == &"slam" else maxf(float(s.get("ahead", STAND[&"charge"])) - 2.0, 0.0) / 17.0)
				if player.is_dodging():
					s["dodged"] = true
				elif float(timing["elapsed"]) >= hit_time - 0.09 and float(timing["elapsed"]) <= hit_time - 0.01 and tick >= press_tick + 2:
					# Press again while still inside the safe window: one dropped press must not decide the case.
					press(&"dodge", true)
					press_tick = tick
					if not s.get("pressed", false):
						s["pressed"] = true
						dodges += 1
		if tick == press_tick + 2:
			press(&"dodge", false)
		if state == &"active" and prev == &"windup" and not s.is_empty():
			s["windup_frames"] = frame - int(s["windup_start"])
		if state == &"recovery":
			if not s.is_empty() and boss.is_telegraph_visible():
				s["leak"] = true
			if prev != &"recovery":
				s["recovery"] = float(timing["duration"])
				s["final"] = bool(timing["final_recovery"])
				s["recovery_start"] = frame
				rec = s
				var cut: Dictionary = spec.get("damage_at_recovery", {})
				if cut.has(index):
					boss.get_boss_health().apply_damage(int(cut[index]))
			stand(float(spec.get("recovery_stand", 3.0)))
		elif prev == &"recovery" and not rec.is_empty():
			rec["recovery_frames"] = frame - int(rec["recovery_start"])
			rec = {}
		if state == &"pause" and seen > 0:
			finished = true
			break
		prev = state
		await physics_frame
	press(&"dodge", false)
	var hp_after: int = player.get_health().current_health
	if finished and spec.get("measure_pause", false):
		stand(3.0)
		var started := Engine.get_physics_frames()
		for tick in 200:
			await physics_frame
			stand(3.0)
			if boss.get_attack_state() != &"pause":
				break
		result["pause_frames"] = Engine.get_physics_frames() - started
		player.get_health().restore_full()  # the autonomous chain that ended the pause must not finish a wounded player
	player.damage_taken.disconnect(received)
	Input.action_release(&"block")
	var total := 0
	var apart := 99999
	for i in damage.size():
		total += int(damage[i][0])
		if i > 0:
			apart = mini(apart, int(damage[i][4]) - int(damage[i - 1][4]))
	result.merge({"strikes": strikes, "damage": damage, "damage_total": total, "damage_frames_apart": apart,
		"hp": hp_after, "dodges": dodges, "finished": finished})
	return result
