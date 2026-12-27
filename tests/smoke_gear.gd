extends SceneTree
# Auto heal, the workbench (vest, backpack) and picking loot, in the real game:
# godot --headless --path . -s res://tests/smoke_gear.gd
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


func cache(it: Dictionary) -> Dictionary:
	var l: Dictionary = {"pos": m.hero.wpos, "searched": false, "kind": "", "items": it}
	m.loot.append(l)
	return l


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	await game()
	var h = m.hero

	# ---- auto heal
	m.auto_heal = 0
	m.meds = 2
	h.hp = 30.0
	h.tick(0.016)
	check(h.hp == 30.0 and m.meds == 2, "auto_heal_off_does_nothing")
	m.auto_heal = 5
	h.hp = 51.0
	h.tick(0.016)
	check(m.meds == 2, "auto_heal_waits_for_half")
	h.hp = 50.0
	h.tick(0.016)
	check(h.hp == 90.0 and m.meds == 1, "auto_heal_at_half", [h.hp, m.meds])
	h.hp = 5.0
	m.meds = 3
	h.heal_cd = 0.0
	h.tick(0.016)
	h.tick(0.016)
	check(h.hp == 45.0 and m.meds == 2, "auto_heal_one_at_a_time", [h.hp, m.meds])
	h.tick(1.1)
	h.tick(0.016)
	check(h.hp == 85.0 and m.meds == 1, "auto_heal_again_after_a_second", [h.hp, m.meds])
	var cur: Dictionary = m.quests.cur
	m.quests.cur = {"id": "x", "name": "x", "level": "easy", "step": 0, "prog": 0, "seen": [], "spoiled": false, "tasks": [{"type": "collect", "res": "meds", "n": 2, "text": ""}]}
	h.hp = 20.0
	h.heal_cd = 0.0
	h.tick(0.016)
	check(m.meds == 1, "auto_heal_keeps_quest_meds")
	m._use_meds()
	check(m.meds == 0 and h.hp == 60.0, "healing_by_hand_still_works")
	m.quests.cur = cur
	# nothing picked yet: 50%
	var cf := ConfigFile.new()
	cf.load(PROFILE)
	if cf.has_section_key("game", "auto_heal_at"):
		cf.erase_section_key("game", "auto_heal_at")
	cf.set_value("audio", "music", 7)
	cf.save(PROFILE)
	m._load_profile()
	check(m.auto_heal == 5, "auto_heal_starts_at_half", m.auto_heal)
	# the player picks the level: 30% waits until 30 health
	m._set_auto_heal(3)
	m.meds = 1
	h.heal_cd = 0.0
	h.hp = 31.0
	h.tick(0.016)
	check(m.meds == 1, "auto_heal_waits_for_picked_level")
	h.hp = 30.0
	h.tick(0.016)
	check(m.meds == 0 and h.hp == 70.0, "auto_heal_at_picked_level", [m.meds, h.hp])
	m.auto_heal = 0
	m._load_profile()
	check(m.auto_heal == 3, "auto_heal_is_kept", m.auto_heal)
	m.show_help = true
	m.set_tab = 0
	m.set_sel = 3
	await press("nav_right")
	check(m.auto_heal == 4, "right_raises_it", m.auto_heal)
	await press("nav_left")
	check(m.auto_heal == 3, "left_lowers_it", m.auto_heal)
	await press("nav_ok")
	check(m.auto_heal == 0, "enter_switches_off", m.auto_heal)
	await press("nav_ok")
	check(m.auto_heal == 5, "enter_switches_on_at_half", m.auto_heal)
	m._set_auto_heal(12)
	check(m.auto_heal == 9, "auto_heal_tops_out_at_90", m.auto_heal)
	m.show_help = false

	# ---- the vest
	h.hp = 100.0
	m.auto_heal = 0
	m.quests.diff = "normal"
	h.hurt(10.0)
	check(h.hp == 90.0, "no_vest_full_hit")
	h.wpos = m.CORE_APPROACH
	check(m.bench_near(h.wpos), "workbench_by_generator")
	check(not m.bench_near(h.wpos + Vector2(80, 0)), "no_workbench_elsewhere")
	m.scrap = 39
	m._bench_pick("vest")
	check(not m.vest and m.scrap == 39, "vest_needs_scrap")
	m.scrap = 45
	m._bench_pick("vest")
	check(m.vest and h.armor == 50.0 and m.scrap == 5, "vest_built", [h.armor, m.scrap])
	m._bench_pick("vest")
	check(m.scrap == 5, "full_vest_costs_nothing")
	h.hp = 100.0
	h.hurt(10.0)
	check(h.hp == 100.0 and h.armor == 40.0, "armor_goes_before_health", [h.hp, h.armor])
	h.armor = 2.0
	h.hurt(10.0)
	check(h.hp == 92.0 and h.armor == 0.0, "worn_vest_takes_what_it_can", [h.hp, h.armor])
	h.hurt(10.0)
	check(h.hp == 82.0, "torn_vest_does_nothing")
	m.scrap = 10
	m._bench_pick("vest")
	check(h.armor == 20.0 and m.scrap == 0, "part_repair", [h.armor, m.scrap])
	m.scrap = 100
	m._bench_pick("vest")
	check(h.armor == 50.0 and m.scrap == 85, "full_repair", [h.armor, m.scrap])

	# ---- the backpack
	check(m.bag_slots() == 15, "plain_bag")
	m.scrap = 60
	m._bench_pick("pack")
	check(m.bag_slots() == 20 and m.scrap == 0, "bigger_backpack", [m.bag_slots(), m.scrap])
	m.scrap = 100
	m._bench_pick("pack")
	check(m.bag_slots() == 20 and m.scrap == 100, "backpack_once")

	# ---- picking loot
	m.scrap = 0
	m.meds = 0
	var rounds: int = h.ammo_of("pistol")[1]
	var l := cache({"ammo": 10, "scrap": 7, "meds": 1, "shells": 0, "shotgun": false})
	var seen: int = m.searches_done
	m.open_loot(l)
	check(m.panel == "loot" and m.scrap == 0 and m.meds == 0, "loot_asks_first")
	check(m.searches_done == seen + 1, "opening_counts_as_a_search")
	check(m.panel_items()[0].id == "all", "take_all_comes_first")
	m._loot_pick("meds")
	check(m.meds == 1 and m.scrap == 0 and h.ammo_of("pistol")[1] == rounds and m.panel == "loot", "takes_only_what_is_picked")
	m._loot_pick("close")
	check(m.panel == "" and not l.searched and l.items.scrap == 7 and l.items.meds == 0, "the_rest_stays", str(l))
	m.open_loot(l)
	check(m.searches_done == seen + 1, "second_look_is_no_new_search")
	m._loot_pick("all")
	check(m.scrap == 7 and h.ammo_of("pistol")[1] == rounds + 10 and l.searched and m.panel == "", "take_all_empties_and_closes")

	# a full bag: what fits comes out
	m.scrap = m.bag_slots() * 25
	l = cache({"ammo": 10, "scrap": 7, "meds": 1, "shells": 0, "shotgun": false})
	m.open_loot(l)
	m._loot_pick("all")
	check(l.items.scrap == 7 and not l.searched, "full_bag_leaves_it", str(l))
	m.panel = ""
	m.scrap = 0

	# the shotgun is a pick of its own
	h.has_shotgun = false
	l = cache({"ammo": 1, "scrap": 0, "meds": 0, "shells": 0, "shotgun": true})
	m.open_loot(l)
	l.items.shells = 2
	check(m.panel_items().any(func(i): return i.id == "shells" and i.sub == "needs a shotgun"), "shells_say_why")
	l.items.shells = 0
	m._loot_pick("ammo")
	check(not h.has_shotgun and not l.searched, "shotgun_waits")
	m._loot_pick("shotgun")
	check(h.has_shotgun and l.searched and m.panel == "", "shotgun_taken")

	# a cache that was opened already doesn't count for a search task, so the marker skips it
	m.quests.cur = {"id": "x", "name": "x", "level": "easy", "step": 0, "prog": 0, "seen": [], "spoiled": false, "tasks": [{"type": "search", "kinds": ["zz"], "n": 2, "text": ""}]}
	var a := cache({"ammo": 1, "scrap": 1, "meds": 0, "shells": 0, "shotgun": false})
	a.kind = "zz"
	a["opened"] = true
	var b := cache({"ammo": 1, "scrap": 1, "meds": 0, "shells": 0, "shotgun": false})
	b.kind = "zz"
	b.pos = h.wpos + Vector2(300, 0)
	check(m._quest_target() == b.pos, "marker_skips_opened")
	m.quests.cur = cur
	m.loot.resize(m.town_loot_n)

	# ---- the panel with real presses: E opens it, the world stands still, Esc and the close row shut it
	h.riding = null
	await press("interact")
	check(m.panel == "bench", "e_opens_workbench", m.panel)
	var t: float = m.phase_t
	m._process(0.5)
	check(m.phase_t == t, "world_stands_still")
	m.hud.ctl.queue_redraw()
	await process_frame
	await process_frame
	check(m.panel_rows.size() == m.panel_items().size() and m.panel_rows.size() == 5, "rows_can_be_clicked", m.panel_rows.size())
	await press("back")
	check(m.panel == "", "back_closes")
	await press("interact")
	check(m.panel == "bench", "e_opens_it_again", m.panel)
	await press("pause")
	check(m.panel == "" and not m.paused, "esc_closes_without_pausing")
	m.panel = "bench"
	m.panel_sel = m.panel_items().size() - 1
	Input.action_press("interact")
	await press("nav_ok")
	check(m.panel == "", "close_row_stays_closed", m.panel)
	Input.action_release("interact")

	# ---- saved with the run
	h.armor = 30.0
	m.auto_heal = 0
	m.loot[0].searched = false
	m.loot[0]["items"] = {"ammo": 3, "scrap": 0, "meds": 0, "shells": 0, "shotgun": false}
	m.loot[0]["opened"] = true
	m.save_game()
	Engine.set_meta("ds_load_save", true)
	await game()
	check(m.vest and m.backpack and m.hero.armor == 30.0, "gear_is_saved", [m.vest, m.backpack, m.hero.armor])
	check(m.loot[0].get("opened", false), "opened_is_saved")
	# a save from before the vest
	var d: Dictionary = m.save_info.duplicate(true)
	d.erase("vest")
	d.erase("backpack")
	d.hero.erase("armor")
	d.loot = d.loot.map(func(x): return [x[0], x[1]])
	m.save_info = d
	m.load_game()
	check(not m.vest and not m.backpack and m.hero.armor == 0.0, "old_save_loads")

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
