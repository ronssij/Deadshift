extends SceneTree
# Riot armor (finding it, patching it, saving it) and how armor looks on Rook, in the real game:
# godot --headless --path . -s res://tests/smoke_armor.gd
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


func cache(kind: String, items = null) -> Dictionary:
	var l: Dictionary = {"pos": m.hero.wpos, "searched": false, "kind": kind}
	if items != null:
		l["items"] = items
	m.loot.append(l)
	return l


# how many of n fresh spots of this kind hold riot armor
func found(kind: String, n: int) -> int:
	var hits := 0
	for i in n:
		hits += int(m.loot_items({"kind": kind}).get("riot", false))
	return hits


func looks(id: String) -> bool:
	m.hero.tick(0.016)
	return m.hero.spr.texture == m.tex("res://assets/chars/%s_%s.png" % [id, m.hero.anim]) and m.hero.ghost.texture == m.hero.spr.texture


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	await game()
	var h = m.hero
	m.auto_heal = 0
	m.quests.diff = "normal"
	h.wpos = m.CORE_APPROACH

	# ---- how he looks
	check(looks("hero"), "plain_clothes")
	m.scrap = 40
	m._bench_pick("vest")
	check(looks("hero_vest") and m.armor_max() == 50.0, "vest_shows")
	for a in h.sheets:
		check(h.sheets[a] != null and h.sheets[a].get_size() == m.tex("res://assets/chars/hero_%s.png" % a).get_size(), "vest_drawn_" + a)
	h.hurt(60.0)
	check(h.armor == 0.0 and looks("hero"), "torn_vest_is_gone_from_sight")

	# ---- making the vest better at the workbench
	h.armor = 40.0
	m.bench_tab = 0
	m.panel = "bench"
	m.quests.points = 24
	m.scrap = 59
	m._bench_pick("vest1")
	check(m.armor_max() == 50.0 and m.scrap == 59, "reinforced_needs_60_scrap")
	m.scrap = 300
	m._bench_pick("vest2")
	check(m.armor_max() == 50.0 and m.scrap == 300, "reinforced_comes_first")
	m._bench_pick("vest1")
	check(m.armor_max() == 65.0 and h.armor == 55.0 and m.scrap == 240, "reinforced", [m.armor_max(), h.armor, m.scrap])
	m._bench_pick("vest1")
	check(m.scrap == 240, "reinforced_once")
	m._bench_pick("vest2")
	check(m.armor_max() == 65.0 and m.scrap == 240, "plated_needs_25_points")
	m.quests.points = 25
	check(m.panel_items().any(func(i): return i.id == "vest2" and i.ok), "plated_opens")
	m._bench_pick("vest2")
	check(m.armor_max() == 80.0 and h.armor == 70.0 and m.scrap == 140, "plated", [m.armor_max(), h.armor, m.scrap])
	m._bench_pick("vest")
	check(h.armor == 80.0 and m.scrap == 135, "patched_to_80", [h.armor, m.scrap])
	m.panel = ""
	m.save_game()
	m.vest_lv = 0
	m.load_game()
	check(m.armor_max() == 80.0 and h.armor == 80.0, "vest_level_saved", [m.armor_max(), h.armor])

	# ---- only police stations have it, now and then
	seed(7)
	var n := found("police", 1000)
	check(n > 110 and n < 190, "police_sometimes", n)
	check(found("", 300) + found("gun", 300) + found("jail", 300) == 0, "nowhere_else")

	# ---- taking it: worn at once, no bag slot, even with a full bag
	m.scrap = m.bag_slots() * 25
	h.reserve = 0
	var l := cache("police", {"ammo": 0, "scrap": 3, "meds": 0, "shells": 0, "shotgun": false, "riot": true})
	m.open_loot(l)
	check(m.panel_items().any(func(i): return i.id == "riot" and i.ok), "listed")
	m._loot_pick("all")
	check(m.riot and m.vest and h.armor == 100.0 and m.armor_max() == 100.0, "worn_and_whole", [m.riot, h.armor])
	check(not l.items.riot and l.items.scrap == 3 and m.panel == "loot", "the_rest_stays")
	m.panel = ""
	check(looks("hero_riot"), "riot_shows")
	m.panel = "bench"
	check(not m.panel_items().any(func(i): return i.id in ["vest1", "vest2"]), "no_vest_upgrades_with_riot")
	m.scrap = 500
	m._bench_pick("vest1")
	check(m.scrap == 500, "riot_isnt_upgraded")
	m.panel = ""
	for a in h.sheets:
		check(h.sheets[a] != null and h.sheets[a].get_size() == m.tex("res://assets/chars/hero_%s.png" % a).get_size(), "riot_drawn_" + a)
	check(found("police", 300) == 0, "only_one")
	# one seen before he had it is no use now
	l = cache("police", {"ammo": 0, "scrap": 0, "meds": 1, "shells": 0, "shotgun": false, "riot": true})
	m.scrap = 0
	m.open_loot(l)
	check(not m.panel_items().any(func(i): return i.id == "riot"), "second_one_not_offered")
	m._loot_pick("all")
	check(l.searched and m.panel == "", "second_one_doesnt_hold_the_cache_open")

	# ---- it takes the hits, and the workbench patches it
	h.hp = 100.0
	h.hurt(30.0)
	check(h.hp == 100.0 and h.armor == 70.0, "takes_the_hit", [h.hp, h.armor])
	m.scrap = 100
	m._bench_pick("vest")
	check(h.armor == 100.0 and m.scrap == 85, "patched_to_100", [h.armor, m.scrap])

	# ---- saved with the run
	h.armor = 64.0
	m.loot[0]["items"] = {"ammo": 1, "scrap": 0, "meds": 0, "shells": 0, "shotgun": false, "riot": true}
	m.loot[0].searched = false
	m.loot.resize(m.town_loot_n)
	m.save_game()
	Engine.set_meta("ds_load_save", true)
	await game()
	check(m.riot and m.hero.armor == 64.0 and looks("hero_riot"), "saved", [m.riot, m.hero.armor])
	check(m.loot[0].items.riot == true, "unopened_find_is_saved")
	var d: Dictionary = m.save_info.duplicate(true)
	d.erase("riot")
	d.erase("vest_lv")
	d.loot[0][1].erase("riot")
	m.save_info = d
	m.load_game()
	check(not m.riot and m.vest and m.armor_max() == 50.0 and m.hero.armor == 50.0, "older_save_is_just_a_vest", [m.riot, m.hero.armor])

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
