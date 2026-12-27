extends SceneTree
# Generator repair, mending, steel barricades, spike strips, the floodlight and their unlocks, in the real game:
# godot --headless --path . -s res://tests/smoke_base.gd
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


# a zombie that stays where it's put
func zombie(p: Vector2, kind := "walker"):
	m.spawn_zombie(p, kind)
	var z = m.zombies[-1]
	z.hp = 1000.0
	return z


func clear() -> void:
	for z in m.zombies.duplicate():
		m.remove_zombie(z)


func item(id: String) -> Dictionary:
	for it in m.panel_items():
		if it.id == id:
			return it
	return {}


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	await game()
	var h = m.hero
	var gate: Vector2 = Vector2(150, 330) + m.BASE_OFS

	# ---- repairing the generator
	h.wpos = m.CORE + Vector2(-20, 12)
	m.open_panel("bench")
	m.bench_tab = 1
	m.scrap = 200
	check(not item("repair").ok, "nothing_to_repair")
	m.core_hp = 330.0
	m._bench_pick("repair")
	check(m.core_hp == 500.0 and m.scrap == 166, "repair_costs_1_per_5", [m.core_hp, m.scrap])
	m.core_hp = 498.0
	m._bench_pick("repair")
	check(m.core_hp == 500.0 and m.scrap == 165, "repair_never_over_full", [m.core_hp, m.scrap])
	m.core_hp = 100.0
	m.scrap = 10
	m._bench_pick("repair")
	check(m.core_hp == 150.0 and m.scrap == 0, "repair_as_far_as_scrap_goes", [m.core_hp, m.scrap])
	m._bench_pick("repair")
	check(m.core_hp == 150.0 and m.scrap == 0, "no_scrap_no_repair")
	m.scrap = 50
	m.is_night = true
	check(not item("repair").ok and "daylight" in item("repair").note, "no_repair_at_night", item("repair"))
	m._bench_pick("repair")
	check(m.core_hp == 150.0 and m.scrap == 50, "night_repair_takes_nothing")

	# ---- mending barricades
	m._add_barricade(gate, false, 75.0)
	m._add_barricade(gate + Vector2(0, -40), false, 30.0)
	m._add_barricade(gate + Vector2(600, 600), false, 30.0)  # far from the base
	m._bench_pick("mend")
	check(m.barricades[0].hp == 75.0, "no_mending_at_night")
	m.is_night = false
	m._bench_pick("mend")
	check(m.barricades[0].hp == 150.0 and m.barricades[1].hp == 150.0 and m.scrap == 37, "mend_1_per_15", [m.barricades[0].hp, m.barricades[1].hp, m.scrap])
	check(m.barricades[2].hp == 30.0, "mend_only_round_the_base")
	check(not item("mend").ok, "nothing_to_mend")
	m.barricades[0].hp = 10.0
	m.scrap = 2
	m._bench_pick("mend")
	check(m.barricades[0].hp == 40.0 and m.scrap == 0, "mend_as_far_as_scrap_goes", [m.barricades[0].hp, m.scrap])
	for b in m.barricades.duplicate():
		m.damage_barricade(b, 9999.0)

	# ---- unlocks come from the points
	for u in [["steel", 50], ["spikes", 100], ["flood", 200]]:
		m.quests.points = u[1] - 1
		var before: bool = m.unlocked(u[0])
		m.quests.points = u[1]
		check(not before and m.unlocked(u[0]), "unlock_%s_at_%d" % u)
	check(m.unlocked("wood"), "barricade_always_open")
	m.quests.points = 0

	# ---- picking what to build
	m.panel = ""
	m.place_mode = true
	await press("slot2")
	check(m.place_kind == "wood" and h.weapon == "pistol", "locked_cant_be_picked", m.place_kind)
	m.quests.points = 100
	await press("slot2")
	check(m.place_kind == "steel" and h.weapon == "pistol", "key_2_picks_steel", [m.place_kind, h.weapon])
	await press("build_alt")
	check(m.place_kind == "spikes" and m.place_mode, "dpad_right_picks_the_next", m.place_kind)
	await press("build_alt")
	check(m.place_kind == "wood" and m.place_mode, "dpad_right_goes_round", m.place_kind)
	m.quests.points = 0
	await press("build_alt")
	check(m.place_kind == "wood" and m.place_mode, "dpad_right_skips_locked")
	m.hud.ctl.queue_redraw()
	await process_frame
	await process_frame
	check(m.build_rows.size() == 3, "build_row_shows_three", m.build_rows.size())
	# B again turns it; Esc or the controller's B closes, and does nothing else
	m.place_vertical = false
	await press("build")
	check(m.place_mode and m.place_vertical, "build_again_rotates")
	await press("build")
	check(m.place_mode and not m.place_vertical, "and_back")
	await press("pause")
	check(not m.place_mode and not m.paused, "esc_closes_without_pausing", [m.place_mode, m.paused])
	await press("build")
	check(m.place_mode and not m.place_vertical, "opening_doesnt_rotate")
	Input.action_press("melee")  # the same button on a controller
	await press("back")
	check(not m.place_mode and h.action != "melee", "pad_b_closes_without_a_swing", [m.place_mode, h.action])
	Input.action_release("melee")
	m._process(0.016)
	await press("pause")
	check(m.paused, "esc_pauses_again")
	await press("pause")
	await press("build_alt")
	check(m.place_mode, "dpad_right_opens")

	# ---- anything Rook does closes build mode, and a barricade he was on his way to put up is dropped
	m.pad_active = false
	for act in ["fire", "melee", "reload", "interact", "heal", "crouch", "crawl", "stance_pad", "flashlight", "next_weapon", "inventory"]:
		m.place_mode = true
		m.build_order = {"c": h.wpos + Vector2(300, 0), "v": false, "stand": h.wpos + Vector2(300, 8), "kind": "wood"}
		h.goto_path = PackedVector2Array([h.wpos + Vector2(300, 8)])
		await press(act)
		check(not m.place_mode and m.build_order == null and h.goto_path.is_empty(), "%s_closes_build_mode" % act, [m.place_mode, m.build_order])
		m.inv_open = false
		m.panel = ""
		h.stance = 0
		h.action = ""
		h.riding = null
	h.equip("pistol")
	h.light_on = false
	for act in ["run", "up", "left", "minimap", "rotate"]:
		m.place_mode = true
		await press(act)
		check(m.place_mode, "%s_keeps_build_mode" % act)
	m.place_vertical = false
	m.minimap_on = true
	m.pad_active = true
	await press("fire")
	check(m.place_mode, "pad_trigger_still_builds")
	m.pad_active = false
	m.build_order = null
	h.goto_path.clear()

	# ---- steel barricades
	m.quests.points = 100
	var cur: Dictionary = m.quests.cur
	m.quests.cur = {"id": "x", "name": "x", "level": "easy", "step": 0, "prog": 0, "seen": [], "spoiled": false, "tasks": [{"type": "build", "n": 9, "text": ""}]}
	h.wpos = gate + Vector2(0, 20)
	m.scrap = 24
	m.place_kind = "steel"
	check("25" in m._place_why(m._place_rect(gate, false), false), "steel_needs_25", m._place_why(m._place_rect(gate, false), false))
	m.scrap = 60
	m._try_place(gate)
	check(m.barricades.size() == 1 and m.barricades[0].hp == 400.0 and m.scrap == 35, "steel_400_for_25", m.scrap)
	check(m.quests.cur.prog == 1, "steel_counts_as_building")
	m.damage_barricade(m.barricades[0], 100.0)
	m._bench_pick("mend")
	check(m.barricades[0].hp == 400.0 and m.scrap == 28, "steel_mends_to_400", [m.barricades[0].hp, m.scrap])

	# ---- spike strips
	m.place_kind = "spikes"
	check(m._place_rect(gate, false).size == Vector2(40, 16) and m._place_rect(gate, true).size == Vector2(16, 40), "strip_size")
	m._try_place(gate)
	check(m.spikes.is_empty(), "strip_not_on_a_barricade")
	var at: Vector2 = gate + Vector2(0, -24)
	m._try_place(at)
	check(m.spikes.size() == 1 and m.scrap == 8, "strip_costs_20", [m.spikes.size(), m.scrap])
	check(m.quests.cur.prog == 1, "strip_is_no_barricade")
	m.scrap = 100
	m._try_place(at)
	m.place_kind = "wood"
	m._try_place(at)
	check(m.spikes.size() == 1 and m.barricades.size() == 1, "nothing_on_a_strip")
	check(m.push_out(at, 4.0) == at, "strip_can_be_walked_over")
	var z = zombie(at)
	z.target = null
	m._tick_spikes(0.5)
	check(z.hp == 985.0, "spikes_hurt_15", z.hp)
	check(z.state != "hit" and z.target == null, "spikes_dont_call_it_to_rook", [z.state, z.target])
	check(m.spikes[0].hits == 29, "spikes_wear", m.spikes[0].hits)
	var hp: float = h.hp
	h.wpos = at
	m._tick_spikes(0.5)
	check(h.hp == hp, "spikes_spare_rook")
	h.wpos = gate + Vector2(0, 60)
	# half speed on the strip
	var gone := []
	for p in [at + Vector2(-10, 0), at + Vector2(-10, -60)]:
		clear()
		m.hugging = true  # nothing to chase
		var w = zombie(p)
		w.think = 99.0
		w.target = p + Vector2(200, 0)
		w.path = PackedVector2Array([p + Vector2(200, 0)])
		w.repath = 99.0
		w.tick(0.1)
		gone.append(w.wpos.distance_to(p))
	check(gone[1] > 0.5 and absf(gone[0] / gone[1] - 0.5) < 0.05, "spikes_halve_speed", gone)
	# a kill on the strip counts as a kill, but not with a weapon
	clear()
	for q in [["kill", 1], ["kill_with", 0]]:
		m.quests.cur.tasks = [{"type": q[0], "zombie": "walker", "weapon": "bat", "n": 9, "text": ""}]
		m.quests.cur.prog = 0
		z = zombie(at)
		z.hp = 5.0
		m._tick_spikes(0.5)
		check(z.dead and m.quests.cur.prog == q[1], "spike_kill_" + q[0], m.quests.cur.prog)
	clear()
	m.spikes[0].hits = 1
	zombie(at)
	zombie(at + Vector2(3, 0))
	m._tick_spikes(0.5)
	check(m.spikes.is_empty(), "worn_out_strip_breaks")
	clear()

	# ---- the floodlight
	m.quests.points = 199
	m.scrap = 100
	check(not item("flood").ok and "199" in item("flood").note, "flood_locked", item("flood"))
	m._bench_pick("flood")
	check(not m.floodlight and m.scrap == 100, "flood_locked_cant_be_bought")
	m.quests.points = 200
	m._bench_pick("flood")
	check(m.floodlight and m.scrap == 20, "flood_costs_80", m.scrap)
	m.scrap = 100
	m._bench_pick("flood")
	check(m.scrap == 100, "flood_only_once")
	h.wpos = m.FLOOD_SPOT + Vector2(0, 110)
	m.hero_selected = true
	z = zombie(m.FLOOD_SPOT)
	m.is_night = true
	m.light_ok = true
	m._update_lock()
	check(m.lock_target == z, "flood_aims_from_farther")
	h.wpos = m.FLOOD_SPOT + Vector2(0, 170)
	m.lock_target = null
	m._update_lock()
	check(m.lock_target == null, "flood_aim_has_a_limit")
	h.wpos = m.FLOOD_SPOT + Vector2(0, 110)
	m.is_night = false
	m.light_ok = false
	m._update_lock()
	check(m.lock_target == null, "flood_off_by_day")
	z.wpos = h.wpos + Vector2(110, 0)
	m.is_night = true
	m.light_ok = true
	m._update_lock()
	check(m.lock_target == null, "dark_stays_dark")
	m.is_night = false
	m.light_ok = false
	clear()

	# ---- the workbench's tabs, with real presses
	h.wpos = m.CORE + Vector2(-20, 12)
	m.place_mode = false
	m.bench_tab = 0
	await press("interact")
	check(m.panel == "bench" and item("vest") != {} and item("repair") == {}, "opens_on_gear")
	await press("nav_right")
	check(item("repair") != {} and item("mend") != {} and item("flood") != {} and item("vest") == {}, "right_shows_base")
	await press("nav_left")
	check(item("vest") != {}, "left_shows_gear")
	m.hud.ctl.queue_redraw()
	await process_frame
	await process_frame
	check(m.bench_tabs.size() == 2, "tabs_can_be_clicked")
	await press("back")

	# ---- nothing is drawn over the build row or the quick bar
	var spot := {"pos": h.wpos, "searched": false, "kind": "", "items": {"ammo": 8, "scrap": 11, "meds": 0, "shells": 0, "shotgun": false}}
	m.loot.append(spot)
	m.is_night = false
	m.place_mode = false
	m.hud.ctl.queue_redraw()
	await process_frame
	await process_frame
	check(m.peek_r.has_area(), "supply_box_shows")
	var vp: Vector2 = m.hud.ctl.size
	for building in [false, true]:
		m.place_mode = building
		m.hud.ctl.queue_redraw()
		await process_frame
		await process_frame
		var hit := 0
		for x in range(20, int(vp.x) - 20, 10):
			var b: Vector2 = m._clear_of_bars(Vector2(x, vp.y - 42), vp)
			for r in m._bars(vp):
				hit += int(r.intersects(Rect2(b - Vector2(14, 14), Vector2(28, 40))))
		check(hit == 0, "marker_clear_of_bars_%s" % ("building" if building else "walking"), hit)
	check(not m.peek_r.has_area(), "no_supply_box_while_building")
	Input.action_press("interact")
	for i in 3:
		h.tick(0.1)
	check(h.search_t == 0.0, "no_searching_while_building", h.search_t)
	m.place_mode = false
	for i in 3:
		h.tick(0.1)
	check(h.search_t > 0.0, "searching_works_again", h.search_t)
	Input.action_release("interact")
	h.search_t = 0.0
	m.loot.erase(spot)

	# ---- a quest that passes a limit says what it opened
	m.quests.points = 45
	m.quests.cur = {"id": "x", "name": "x", "level": "easy", "step": 0, "prog": 0, "seen": [], "spoiled": false, "tasks": [{"type": "build", "n": 1, "text": ""}]}
	m._quest_event("build", {})
	check("steel barricade" in m.cheer.get("unlock", "").to_lower(), "unlock_is_announced", m.cheer)
	m.quests.cur = {"id": "x", "name": "x", "level": "easy", "step": 0, "prog": 0, "seen": [], "spoiled": false, "tasks": [{"type": "build", "n": 1, "text": ""}]}
	m._quest_event("build", {})
	check(m.cheer.unlock == "", "no_unlock_no_line", m.cheer)
	m.quests.cur = cur

	# ---- saved with the run
	m._add_spikes(at, true, 12)
	m.save_game()
	Engine.set_meta("ds_load_save", true)
	await game()
	check(m.barricades.size() == 1 and m.barricades[0].steel and m.barricades[0].hp == 400.0, "steel_is_saved")
	check(m.spikes.size() == 1 and m.spikes[0].hits == 12 and m.spikes[0].v, "strips_are_saved")
	check(m.floodlight, "floodlight_is_saved")
	# a save from before these
	var d: Dictionary = m.save_info.duplicate(true)
	d.erase("spikes")
	d.erase("floodlight")
	d.barricades = [[gate.x, gate.y, false, 90.0]]
	if Engine.has_meta("ds_load_save"):
		Engine.remove_meta("ds_load_save")
	await game()
	m.save_info = d
	m.load_game()
	check(m.barricades.size() == 1 and not m.barricades[0].steel and m.barricades[0].hp == 90.0 and m.spikes.is_empty() and not m.floodlight, "old_save_loads")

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
