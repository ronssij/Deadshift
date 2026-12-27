extends SceneTree
# People living at the base: beds, jobs, going down, death, saving:
# godot --headless --path . -s res://tests/smoke_folk.gd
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


func newcomer(job := "guard"):
	var p = m.folk.newcomer()
	p.wpos = m.CORE_APPROACH
	m.folk.join(p)
	p.job = job
	p.wpos = m.folk.post(p)
	return p


func steps(seconds: float, dt := 0.1) -> void:
	for i in int(seconds / dt):
		m._process(dt)


func night() -> void:
	m._start_night()
	m.spawn_left = 0
	m.hero.wpos = m.CORE_APPROACH


func file() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(m._slot_path(3)))


func test_beds() -> void:
	await game()
	var a = newcomer()
	var b = newcomer()
	check(a.who != "" and a.who != b.who and a.look != b.look, "people_differ", [a.who, b.who, a.look, b.look])
	check(not a.guest and b.guest and m.folk.residents() == [a], "one_bed_to_start")
	m.scrap = 200
	for want in [2, 3, 3]:
		m._bench_pick("bed")
		check(m.folk.beds == want, "beds_%d" % want, m.folk.beds)
	check(m.scrap == 120, "bed_costs_40", m.scrap)
	check(b.guest, "a_guest_stays_a_guest")
	m.scrap = 39
	m.folk.beds = 1
	m._bench_pick("bed")
	check(m.folk.beds == 1 and m.scrap == 39, "bed_needs_the_scrap")
	night()
	m._start_day()
	check(m.folk.people == [a], "guest_moves_on_at_dawn", m.folk.people.size())


func test_panel() -> void:
	await game()
	var a = newcomer()
	m.hero.wpos = a.wpos
	check(m._use_prompt() == ["Talk to " + a.who, true], "prompt", m._use_prompt())
	await press("interact")
	check(m.panel == "folk", "e_opens_panel", m.panel)
	m.pad_active = false
	await press("nav_down")
	await press("nav_ok")
	check(a.job == "mechanic", "keys_pick_a_job", a.job)
	await press("nav_down")
	await press("nav_ok")
	check(a.job == "scavenger" and "may not" in m.panel_note, "scavenger_warns", m.panel_note)
	m._draw_hud.call_deferred()
	await press("back")
	check(m.panel == "", "b_closes_it")
	night()
	m.hero.wpos = a.wpos
	m.try_use(a.wpos)
	m._folk_pick("guard")
	check(a.job == "scavenger", "no_job_change_at_night", a.job)
	m.panel = ""


func test_guard() -> void:
	await game()
	var a = newcomer()
	m.spawn_zombie(a.wpos + Vector2(0, -90), "walker")
	var z = m.zombies[-1]
	z.set_meta("k", 1)
	a.tick(0.1)
	check(z.hp == 55.0, "guard_holds_fire_by_day")
	night()
	for i in 10:
		a.tick(0.1)
	check(z.hp == 43.0, "guard_hits_for_12", z.hp)
	for i in 38:
		a.tick(0.1)
	check(z.hp == 31.0, "guard_fires_every_4s", z.hp)
	z.wpos = a.wpos + Vector2(0, -115)
	for i in 50:
		a.tick(0.1)
	check(z.hp == 31.0, "guard_reaches_110", z.hp)
	a.job = "mechanic"
	z.wpos = a.wpos + Vector2(0, -60)
	for i in 50:
		a.tick(0.1)
	check(z.hp == 31.0, "only_guards_shoot", z.hp)
	m.quests.cur = {"id": "medicine_run", "name": "T", "level": "medium", "step": 0, "prog": 0, "spoiled": false, "seen": [], "tasks": [{"type": "kill", "zombie": "walker", "n": 3, "text": ""}]}
	z.damage(99.0, Vector2.UP, "guard")
	check(z.dead and m.quests.cur.prog == 1, "guard_kills_count")


func test_mechanic() -> void:
	await game()
	newcomer("mechanic")
	m.core_hp = 300.0
	m._add_barricade(m.CORE + Vector2(-100, -80), false, 100.0)
	m._add_barricade(m.CORE + Vector2(-60, -80), false, 20.0)
	night()
	m._start_day()
	check(m.core_hp == 360.0, "mechanic_repairs_60", m.core_hp)
	check(m.barricades[0].hp + m.barricades[1].hp == 220.0 and m.barricades[0].hp == 150.0, "mechanic_mends_100", [m.barricades[0].hp, m.barricades[1].hp])
	m.core_hp = 480.0
	night()
	m._start_day()
	check(m.core_hp == 500.0, "never_past_full", m.core_hp)


func test_scavenger() -> void:
	await game()
	var a = newcomer("scavenger")
	m.phase_t = 40.0
	steps(20.0)
	check(a.state == "out" and not a.visible, "leaves_in_the_morning", a.state)
	check(m.folk.near(a.wpos) == null, "nobody_to_talk_to_while_out")
	m.phase_t = m.DAY_LEN - 100.0
	seed(3)
	m.folk.come_back(a, 0.9)
	m._process(0.1)
	check(a.state == "home" and a.visible and a.hp == 60.0, "back_before_dusk", a.state)
	check(m.drops.size() == 1 and m.drops[0].items.scrap >= 10 and m.drops[0].items.scrap <= 20, "brings_10_to_20_scrap", m.drops)
	m.phase_t = 100.0
	steps(20.0)
	check(a.state == "home", "one_trip_a_day", a.state)
	m.folk.come_back(a, 0.1)
	check(a.state == "home" and a.hp == 30.0, "may_come_back_hurt", a.hp)
	check(m.drops.size() == 1 and m.drops[0].items.scrap >= 20, "one_sack_for_all")
	var left := [true, false]
	while not left.is_empty():
		var early: bool = left[0]  # on time, or when Rook jumps to nightfall
		m.day += 1
		m.phase_t = 40.0
		steps(20.0)
		check(a.state == "out", "out_again", a.state)
		m.phase_t = m.DAY_LEN - 170.0 if early else m.DAY_LEN
		m._process(0.1)
		if m.folk.people.is_empty():
			a = newcomer("scavenger")  # the 1 in 20: try again with somebody else
			m.is_night = false
			continue
		left.pop_front()
		check(a.state == "home", "back_by_itself_%s" % early, a.state)
		m.is_night = false
	m.folk.graves.clear()
	m.folk.come_back(a, 0.01)
	check(m.folk.people.is_empty() and m.folk.graves.size() == 1, "may_not_come_back", m.folk.graves)


func test_down() -> void:
	await game()
	var a = newcomer()
	night()
	m.hero.wpos = m.CORE + Vector2(400, 400)  # nobody else to go for
	m.spawn_zombie(a.wpos + Vector2(0, -20), "walker")
	var z = m.zombies[-1]
	z._choose_target()
	check(typeof(z.target) == TYPE_OBJECT and z.target == a, "dead_go_for_people", z.target)
	a.shot_cd = 99.0
	steps(4.0)
	check(a.hp < 60.0, "they_get_hurt", a.hp)
	a.hurt(200.0)
	check(a.state == "down", "goes_down_first", a.state)
	z._choose_target()
	check(z.target is String, "dead_leave_the_fallen", z.target)
	m.remove_zombie(z)
	m.meds = 0
	m.hero.wpos = a.wpos
	check(m._use_prompt()[1] == false, "needs_meds", m._use_prompt())
	m.meds = 1
	Input.action_press("interact")
	steps(1.5)
	check(a.state == "down" and m.panel == "", "takes_2_seconds", a.state)
	steps(0.8)
	Input.action_release("interact")
	check(a.state == "home" and a.hp == 30.0 and m.meds == 0, "helped_up", [a.state, a.hp, m.meds])
	m._start_day()
	check(a.hp == 60.0, "heals_30_a_night", a.hp)
	m.quests.diff = "hard"
	a.hurt(10.0)
	check(is_equal_approx(a.hp, 46.0), "difficulty_counts", a.hp)


func test_death() -> void:
	await game()
	m.scrap = 77
	var a = newcomer()
	m.save_game()
	check(file().folk.people.size() == 1 and file().folk.people[0].name == a.who, "saved")
	var name: String = a.who
	night()
	m.scrap = 5
	a.hurt(200.0)
	m.spawn_zombie(a.wpos + Vector2(9, 0), "walker")
	m.zombies[-1].target = a
	m.hero.wpos = m.CORE + Vector2(400, 400)
	steps(19.0)
	check(m.folk.people == [a], "twenty_seconds")
	steps(2.0)
	check(m.folk.people.is_empty() and m.folk.graves.is_empty() and m.folk.bodies[0].name == name, "body_stays", m.folk.bodies)
	check(file().folk.people.is_empty() and file().folk.bodies[0].name == name, "death_is_in_the_save")
	check(int(file().scrap) == 77 and not file().night, "rest_of_the_save_untouched")
	for z in m.zombies.duplicate():
		m.remove_zombie(z)
	var at := Vector2(m.folk.bodies[0].pos[0], m.folk.bodies[0].pos[1])
	m.hero.wpos = at + Vector2(6, 0)
	check(m._use_prompt() == ["Hold to bury " + name, true], "bury_prompt", m._use_prompt())
	Input.action_press("interact")
	steps(2.0)
	Input.action_release("interact")
	steps(0.2)
	check(m.folk.bodies.size() == 1 and m.folk.bury_t == 0.0, "letting_go_starts_over")
	Input.action_press("interact")
	steps(3.3)
	Input.action_release("interact")
	check(m.folk.bodies.is_empty() and m.folk.graves[0].name == name and m.panel == "", "buried", m.folk.graves)
	check(m.in_base(m.folk.grave_spot(0)) and m.folk.grave_spot(0).distance_to(at) > 30.0, "grave_by_the_wall")
	# somebody who dies on the way home is buried where they fell
	var c = m.folk.newcomer()
	c.state = "follow"
	c.wpos = m.CORE + Vector2(400, 400)
	m.survivor = c
	c.hurt(200.0)
	check(m.survivor == null and m.folk.bodies.size() == 1, "body_in_town", m.folk.bodies)
	m.hero.wpos = m.CORE + Vector2(404, 400)
	m.save_game()
	m.save_info = file()
	m.load_game()
	check(m.folk.bodies.size() == 1, "bodies_are_saved")
	m.hero.wpos = m.CORE + Vector2(404, 400)
	Input.action_press("interact")
	steps(3.3)
	Input.action_release("interact")
	check(m.folk.graves.size() == 2 and m.folk.grave_spot(1).distance_to(m.CORE + Vector2(400, 400)) < 1.0, "grave_in_town", m.folk.graves)
	m.save_info = JSON.parse_string(JSON.stringify(m.folk.to_dict()))
	m.folk.from_dict(m.save_info, false)
	check(m.folk.grave_spot(1).distance_to(m.CORE + Vector2(400, 400)) < 1.0, "town_grave_is_saved")
	m.save_info = null
	m.hero.wpos = m.folk.grave_spot(0)
	check(name in str(m._use_prompt()), "grave_has_the_name", m._use_prompt())
	var b = newcomer()
	check(b.who != name, "names_are_not_reused")


func test_saving() -> void:
	await game()
	m.folk.beds = 3
	var a = newcomer("scavenger")
	var b = newcomer("mechanic")
	b.hp = 25.0
	a.trip = 1
	a.state = "out"
	m.folk.graves = [{"name": "Nobody", "day": 2}]
	m.save_game()
	var names := [a.who, b.who]
	var looks := [a.look, b.look]
	m.save_info = file()
	m.load_game()
	var p: Array = m.folk.people
	check(m.folk.beds == 3 and p.size() == 2 and [p[0].who, p[1].who] == names and [p[0].look, p[1].look] == looks, "load_people", p.size())
	check(p[0].job == "scavenger" and p[0].state == "out" and p[1].job == "mechanic" and p[1].hp == 25.0, "load_state", [p[0].state, p[1].hp])
	check(m.folk.graves.size() == 1 and m.folk.graves[0].name == "Nobody", "load_graves")
	m.save_info = file()
	m.load_game(true)
	check(m.folk.people[0].state == "home" and m.folk.people[0].trip == 0, "morning_load_brings_them_home", m.folk.people[0].state)
	var old := file()
	old.erase("folk")
	m.save_info = old
	m.load_game()
	check(m.folk.people.is_empty() and m.folk.beds == 1 and m.folk.graves.is_empty(), "old_save_loads")


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	for t in [test_beds, test_panel, test_guard, test_mechanic, test_scavenger, test_down, test_death, test_saving]:
		await t.call()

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
