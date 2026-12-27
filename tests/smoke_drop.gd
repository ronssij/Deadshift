extends SceneTree
# Dropping things from the bag and picking them up again, in the real game:
# godot --headless --path . -s res://tests/smoke_drop.gd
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


func bag() -> Array:
	return [m.scrap, m.meds, m.hero.ammo_of("pistol")[1]]


# the inventory, open with the focus on the bag slot that holds this kind
func focus(kind: String) -> void:
	m.inv_open = true
	m.hud.ctl.queue_redraw()
	await process_frame
	await process_frame
	m.inv_sel = 3 + m._bag_stacks().map(func(x): return x[0]).find(kind)


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	await game()
	var h = m.hero
	m.auto_heal = 0
	h.wpos = m.BASE_OFS + Vector2(110, 420)  # open ground inside the base
	m.scrap = 60
	m.meds = 2
	var rounds: int = h.ammo_of("pistol")[1]

	# ---- one slot at a time
	await focus("scrap")
	await press("reload")
	check(m.scrap == 35 and m.drops.size() == 1 and m.drops[0].items.scrap == 25, "drops_one_slot", bag())
	check(m.inv_open and h.action != "reload", "bag_stays_open", h.action)
	await focus("meds")
	await press("reload")
	check(m.meds == 0 and m.drops.size() == 1 and m.drops[0].items.meds == 2, "same_pile", m.drops.size())
	m.inv_sel = 2 + m.bag_slots()
	await press("reload")
	m.inv_sel = 0
	await press("reload")
	check(bag() == [35, 0, rounds] and m.drops.size() == 1, "empty_slot_and_weapon_stay", bag())
	m.inv_open = false

	# ---- picking it up again: no quest search, day or night
	var seen: int = m.searches_done
	check(m.loot_near(h.wpos) == m.drops[0], "pile_is_found")
	m.is_night = true
	check(m.loot_near(h.wpos) == m.drops[0], "pile_is_found_at_night")
	m.is_night = false
	m.open_loot(m.drops[0])
	m._loot_pick("scrap")
	check(m.scrap == 60 and m.drops.size() == 1, "takes_one_kind", bag())
	m._loot_pick("all")
	check(bag() == [60, 2, rounds] and m.drops.is_empty() and m.panel == "", "empty_pile_goes", bag())
	check(m.searches_done == seen, "no_search_counted")

	# ---- making room with a cache open
	m.scrap = m.bag_slots() * 25
	m.meds = 0
	h.reserve = 0
	var l := {"pos": h.wpos, "searched": false, "kind": "", "items": {"ammo": 10, "scrap": 7, "meds": 0, "shells": 0, "shotgun": false}}
	m.loot.append(l)
	m.open_loot(l)
	await press("inventory")
	check(m.inv_open and m.panel == "loot", "bag_opens_over_a_cache", [m.inv_open, m.panel])
	await focus("scrap")
	await press("reload")
	await press("back")
	check(not m.inv_open and m.panel == "loot", "back_to_the_cache", [m.inv_open, m.panel])
	m._loot_pick("ammo")
	check(h.reserve == 10 and l.items.ammo == 0, "now_it_fits", h.reserve)
	check(m.loot_near(h.wpos) == l, "cache_comes_before_the_pile")
	m.panel = ""
	m.open_loot(l)
	await press("inventory")
	m.inv_sel = 2
	Input.action_press("interact")
	await press("nav_ok")
	Input.action_release("interact")
	check(m.panel == "loot" and not l.searched, "picking_a_weapon_leaves_the_cache_alone", m.panel)
	m.inv_open = false
	m.panel = ""
	m.loot.erase(l)
	m._clear_drops()

	# ---- never where it would hide the workbench or a door, and those still work
	m.scrap = 50
	for spot in [m.CORE + Vector2(-20, 0), m.loot.filter(func(x): return x.get("door", false))[0].pos + Vector2(0, 6)]:
		h.wpos = m.push_out(spot, h.radius)
		m._drop("scrap", 25)
		var p: Vector2 = m.drops[-1].pos
		check(m.door_near(p) == null and not m.bench_near(p) and m.loot_near(p) == m.drops[-1], "pile_is_clear_of_uses", p - h.wpos)
		check(m.loot_near(h.wpos) == null, "use_still_works_here")
		check(p.distance_to(h.wpos) < 60.0, "pile_is_close", p.distance_to(h.wpos))
	m._clear_drops()

	# ---- inside a building the pile stays with that building
	var d: Dictionary = m.loot.filter(func(x): return x.get("door", false))[0]
	m.scrap = 25
	h.wpos = d.pos
	m.enter(d)
	m._drop("scrap", 25)
	var pile: Dictionary = m.drops[0]
	check(m.loot_near(pile.pos) == pile and pile.spr.visible, "pile_indoors")
	m.leave()
	check(m.loot_near(pile.pos) == null and not pile.spr.visible, "not_seen_from_outside")
	m.enter(d)
	check(pile.spr.visible and m.loot_near(pile.pos) == pile, "still_there_later")
	m.leave()

	# ---- saved with the run
	m.save_game()
	Engine.set_meta("ds_load_save", true)
	await game()
	check(m.drops.size() == 1 and m.drops[0].items.scrap == 25 and m.drops[0].at == pile.at and m.drops[0].items.scrap is int, "pile_is_saved", m.drops)
	var old: Dictionary = m.save_info.duplicate(true)
	old.erase("drops")
	m.save_info = old
	m.load_game()
	check(m.drops.is_empty(), "old_save_loads")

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
