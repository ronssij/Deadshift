extends SceneTree
# Guns that reload themselves, and holding N to jump to nightfall, in the real game:
# godot --headless --path . -s res://tests/smoke_fight.gd
# Uses save slot 3 and removes its files; puts the profile back as it was.

const PROFILE := "user://profile.cfg"

var m
var fails := 0


func check(ok: bool, name: String, info = "") -> void:
	print("PASS " + name if ok else "FAIL %s %s" % [name, info])
	if not ok:
		fails += 1


func game() -> void:
	if m != null:
		m.queue_free()
		await process_frame
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	m = load("res://scripts/main.gd").new()
	root.add_child(m)
	for i in 5:
		await process_frame
	for z in m.zombies.duplicate():
		m.remove_zombie(z)
	m.set_process(false)  # stepped by hand from here


func press(a: String) -> void:
	Input.action_press(a)
	m._process(0.016)  # in the same frame: "just pressed" lasts only that long
	Input.action_release(a)
	await process_frame


func ticks(sec: float) -> void:
	for i in int(sec / 0.05):
		m.hero.tick(0.05)


func hold(a: String, sec: float) -> void:
	Input.action_press(a)
	for i in int(sec / 0.05):
		m._process(0.05)
	Input.action_release(a)
	await process_frame


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	await game()
	var h = m.hero
	h.wpos = m.BASE_OFS + Vector2(110, 420)  # open ground inside the base

	# ---- the last bullet starts a reload by itself
	h.ammo = 2
	h.reserve = 20
	h._shoot()
	ticks(0.5)
	check(h.action == "" and h.ammo == 1, "not_while_rounds_are_left", [h.action, h.ammo])
	h._shoot()
	ticks(0.5)
	check(h.action == "reload", "last_bullet_reloads", h.action)
	ticks(1.4)
	check(h.ammo == 12 and h.reserve == 8 and h.action == "", "reload_fills_the_gun", [h.ammo, h.reserve])
	h.ammo = 0
	h.reserve = 0
	ticks(0.5)
	check(h.action == "", "nothing_to_load")

	# the shotgun too
	h.has_shotgun = true
	h.stash["shotgun"] = [1, 5]
	h.reserve = 8
	h.ammo = 12
	m._equip("shotgun")
	ticks(0.5)
	h._shoot()
	ticks(1.0)
	check(h.weapon == "shotgun" and h.action == "reload", "shotgun_reloads", [h.weapon, h.action])
	ticks(1.4)
	m._equip("pistol")
	ticks(0.5)

	# never while he crawls, runs or holds the bat
	h.ammo = 0
	h.reserve = 20
	h.stance = 2
	ticks(0.3)
	check(h.action == "" and h.stance == 2, "not_while_crawling", [h.action, h.stance])
	h.stance = 0
	Input.action_press("run")
	Input.action_press("right")
	ticks(0.3)
	check(h.action == "", "not_while_running", h.action)
	Input.action_release("run")
	Input.action_release("right")
	m._equip("bat")
	ticks(0.3)
	check(h.action == "", "not_with_the_bat", h.action)
	m._equip("pistol")
	ticks(0.3)
	check(h.action == "reload", "empty_gun_in_hand_reloads", h.action)

	# a zombie in his face: the bat doesn't wait for the reload
	await process_frame
	Input.action_press("melee")
	h.tick(0.05)
	Input.action_release("melee")
	check(h.action == "melee" and h.ammo == 0 and h.reserve == 20, "swing_breaks_off_the_reload", h.action)
	await process_frame
	ticks(1.0)
	check(h.action == "reload", "then_reloads_again", h.action)
	ticks(1.4)

	# ---- jump to nightfall: only in the last 5 minutes, and only when held
	m.phase_t = m.DAY_LEN - 330.0
	await hold("skip", 1.5)
	check(not m.is_night and m.phase_t < m.DAY_LEN - 320.0, "too_early", m.phase_t)
	m.phase_t = m.DAY_LEN - 290.0
	await hold("skip", 0.3)
	check(not m.is_night, "a_tap_does_nothing")
	m._process(0.05)
	await hold("skip", 0.6)
	check(not m.is_night, "holds_dont_add_up")
	m._process(0.05)
	m.place_mode = true
	await hold("skip", 1.5)
	check(not m.is_night, "not_while_building")
	m.place_mode = false
	await hold("skip", 1.2)
	check(m.is_night and m.phase_t < 5.0 and m.day == 1, "held_brings_the_night", [m.is_night, m.phase_t, m.day])
	var t: float = m.phase_t
	await hold("skip", 1.2)
	check(m.is_night and m.phase_t < t + 2.0, "cant_skip_the_night_itself", m.phase_t)

	for f in ["user://save3.json", "user://quests3.json"]:
		DirAccess.remove_absolute(f)
	if had:
		var f := FileAccess.open(PROFILE, FileAccess.WRITE)
		f.store_buffer(was)
		f.close()
	else:
		DirAccess.remove_absolute(PROFILE)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)
