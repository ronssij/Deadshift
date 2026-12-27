extends SceneTree
# Headless tests for the quest rules (scripts/quests.gd).
# Run: godot --headless --path . -s res://tests/test_quests.gd

const Q := preload("res://scripts/quests.gd")

var fails := 0
var world := {"base": Vector2(0, 0), "places": {
	"": [Vector2(100, 100), Vector2(300, 100)],
	"civic": [Vector2(1380, 543)],
	"pharmacy": [Vector2(500, 500)],
	"fire": [Vector2(600, 600), Vector2(700, 700)],
	"jail": [Vector2(2100, 900), Vector2(2200, 950)],
	"police": [Vector2(800, 200), Vector2(900, 1800)],
	"gas": [Vector2(10, 10), Vector2(20, 20), Vector2(30, 30), Vector2(40, 40), Vector2(50, 50)],
	"hardware": [Vector2(1000, 1000)],
	"garage": [Vector2(1100, 1100), Vector2(1200, 1200)],
	"school": [Vector2(1300, 200)],
	"grocery": [Vector2(1300, 400)],
	"park": [Vector2(1300, 600)],
	"liquor": [Vector2(1300, 800)],
	"cemetery": [Vector2(1300, 1000)],
	"mall": [Vector2(1300, 1200), Vector2(1400, 1200)],
	"gun": [Vector2(1300, 1400)],
	"fair": [Vector2(1300, 1600), Vector2(1350, 1600)],
}}


func _init() -> void:
	for m in get_method_list():
		var n: String = m.name
		if n.begins_with("test_"):
			call(n)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)


func check(ok: bool, name: String, why := "") -> void:
	if ok:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, ": ", why)


func rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	return r


func dealt() -> Q:
	var q := Q.new()
	var r := rng()
	q.deal(r)
	q.start_next(world, r)
	return q


func start(id: String) -> Q:
	var q := Q.new()
	var r := rng()
	q.deal(r)
	q.order.erase(id)
	q.order.insert(0, id)
	q.start_next(world, r)
	return q


# Feed whatever completes the current task; returns the last event result.
func satisfy(q: Q) -> String:
	var t: Dictionary = q.task()
	var res := ""
	match t.type:
		"reach", "reach_unseen":
			res = q.event("tick", {"pos": t.pos, "riding": false, "chased": false, "scrap": 0, "meds": 0})
		"ride":
			res = q.event("tick", {"pos": t.pos, "riding": true, "chased": false, "scrap": 0, "meds": 0})
		"search":
			for i in t.n:
				res = q.event("search", {"kind": t.kind, "dusk": true})
		"kill":
			for i in t.n:
				res = q.event("kill", {"zombie": t.zombie, "weapon": "pistol", "night": true, "shrieked": false})
		"kill_each":
			for z in Q.ZOMBIES:
				res = q.event("kill", {"zombie": z, "weapon": "pistol"})
		"reach_all":
			for p in t.spots:
				res = q.event("tick", {"pos": p, "riding": false, "chased": false, "scrap": 0, "meds": 0})
		"kill_with":
			for i in t.n:
				res = q.event("kill", {"zombie": t.get("zombie", "walker"), "weapon": t.weapon})
		"collect":
			res = q.event("tick", {"pos": Vector2(-999, -999), "riding": false, "chased": false, "scrap": 99, "meds": 99})
		"build":
			for i in t.n:
				res = q.event("build", {})
		"home":
			res = q.event("dusk", {"in_base": true})
		"survive":
			res = q.event("dawn", {"core_frac": 1.0})
		"enter":
			res = q.event("enter", {"pos": t.pos})
		"rescue":
			res = q.event("rescue", {})
		"escort":
			res = q.event("tick", {"pos": Vector2(-999, -999), "survivor_home": true, "riding": false, "chased": false, "scrap": 0, "meds": 0})
	return res


func finish_quest(q: Q) -> String:
	var res := ""
	for i in 20:
		if q.cur.is_empty():
			break
		res = satisfy(q)
		if res == "quest":
			break
	return res


func test_deal_first_light_first() -> void:
	var q := Q.new()
	q.deal(rng())
	var uniq := {}
	for id in q.order:
		uniq[id] = true
	check(q.order.size() == 21 and q.order[0] == "first_light" and uniq.size() == 21, "deal_first_light_first", str(q.order))


func test_same_seed_same_deal() -> void:
	var a := Q.new()
	var b := Q.new()
	a.deal(rng())
	b.deal(rng())
	check(a.order == b.order, "same_seed_same_deal")


func test_task_counts_by_level() -> void:
	var want := {"easy": 5, "medium": 6, "hard": 7}
	var ok := true
	var why := ""
	for qd in Q.QUESTS:
		var q := start(qd.id)
		# a random rescue is one draw that makes three tasks
		var extra := 2 if q.cur.tasks.any(func(t): return t.type == "rescue") and not qd.tasks.any(func(t): return t.get("type", "") == "rescue") else 0
		if q.cur.tasks.size() != want[qd.level] + extra:
			ok = false
			why += "%s has %d tasks; " % [qd.id, q.cur.tasks.size()]
		var last_tpl: Dictionary = qd.tasks[-1]
		if last_tpl.get("type", "") in ["home", "survive"] and q.cur.tasks[-1].type != last_tpl.type:
			ok = false
			why += "%s last task moved; " % qd.id
	check(ok, "task_counts_by_level", why)


func test_search_caps_at_spots() -> void:
	var q := Q.new()
	var r := rng()
	var ok := true
	for i in 50:
		var t := q.roll_task({"type": "search", "kind": "pharmacy", "n": [1, 3]}, world, r)
		if t.n > 1:
			ok = false
	check(ok, "search_caps_at_spots")


func test_progress_only_current() -> void:
	var q := start("first_light")
	q.event("kill", {"zombie": "walker", "weapon": "bat"})
	var p0: int = q.cur.prog
	var res := q.event("tick", {"pos": world.places.civic[0], "riding": false, "chased": false, "scrap": 0, "meds": 0})
	check(p0 == 0 and res == "task" and q.cur.step == 1, "progress_only_current", "prog=%d res=%s step=%d" % [p0, res, q.cur.step])


func test_quest_completes_with_points() -> void:
	var q := start("first_light")
	var res := finish_quest(q)
	check(res == "quest" and q.points == 15 and q.done == 1, "quest_completes_with_points", "res=%s points=%d done=%d" % [res, q.points, q.done])


func test_dusk_outside_fails() -> void:
	var q := start("first_light")
	while q.task().type != "home":
		satisfy(q)
	var fail := q.event("dusk", {"in_base": false})
	var ok := q.event("dusk", {"in_base": true})
	check(fail == "fail" and ok in ["task", "quest"], "dusk_outside_fails", "%s / %s" % [fail, ok])


func test_home_done_on_arrival() -> void:
	var q := start("first_light")
	while q.task().type != "home":
		satisfy(q)
	var out := q.event("tick", {"pos": Vector2(-999, -999), "in_base": false, "riding": false, "chased": false, "scrap": 0, "meds": 0})
	var inn := q.event("tick", {"pos": Vector2(-999, -999), "in_base": true, "riding": false, "chased": false, "scrap": 0, "meds": 0})
	check(out == "" and inn in ["task", "quest"], "home_done_on_arrival", "%s / %s" % [out, inn])


func test_survive_core_half() -> void:
	var q := start("hold_the_line")
	while q.task().type != "survive":
		satisfy(q)
	var low := q.event("dawn", {"core_frac": 0.4})
	var high := q.event("dawn", {"core_frac": 0.6})
	check(low == "fail" and high in ["task", "quest"], "survive_core_half", "%s / %s" % [low, high])


func test_reach_unseen_resets() -> void:
	var q := start("armoury")
	var t: Dictionary = q.task()
	var chased := q.event("tick", {"pos": t.pos, "riding": false, "chased": true, "scrap": 0, "meds": 0})
	q.event("tick", {"pos": t.pos + Vector2(300, 0), "riding": false, "chased": false, "scrap": 0, "meds": 0})
	var later := q.event("tick", {"pos": t.pos, "riding": false, "chased": false, "scrap": 0, "meds": 0})
	check(t.type == "reach_unseen" and chased == "" and later == "task", "reach_unseen_resets", "%s %s %s" % [t.type, chased, later])


func test_search_waits_for_dawn() -> void:
	var q := start("first_light")
	satisfy(q)  # reach the city hall
	var t: Dictionary = q.task()
	q.event("search", {"kind": "police"})
	var p_other: int = q.cur.prog
	q.event("search", {"kind": t.kind})
	check(t.type == "search" and p_other == 0 and q.cur.prog == 1, "search_waits_for_dawn", "%s other=%d prog=%d" % [t.type, p_other, q.cur.prog])


func test_riot_task_waits() -> void:
	var q := start("armoury")
	while q.task().type != "kill_with":
		satisfy(q)
	var step: int = q.cur.step
	q.event("kill", {"zombie": "walker", "weapon": "bat"})
	q.event("kill", {"zombie": "riot", "weapon": "pistol"})
	var still: bool = q.cur.step == step
	var res := q.event("kill", {"zombie": "riot", "weapon": "bat"})
	check(still and res == "task", "riot_task_waits", "still=%s res=%s" % [still, res])


func test_restart_keeps_tasks() -> void:
	var q := start("medicine_run")
	var tasks: Array = q.cur.tasks.duplicate(true)
	satisfy(q)
	satisfy(q)
	q.restart_quest()
	check(q.cur.step == 0 and q.cur.prog == 0 and q.cur.tasks == tasks, "restart_keeps_tasks")


func test_round_trip() -> void:
	var q := dealt()
	satisfy(q)
	var d := q.to_dict()
	var back: Dictionary = Q.from_dict(JSON.parse_string(JSON.stringify(d))).to_dict()
	check(JSON.stringify(back) == JSON.stringify(d), "round_trip", "%s\n!=\n%s" % [JSON.stringify(back), JSON.stringify(d)])


func test_from_dict_defaults() -> void:
	var q := Q.from_dict({})
	check(q.order.is_empty() and q.done == 0 and q.points == 0, "from_dict_defaults")


func test_all_quests_can_finish() -> void:
	var q := dealt()
	var r := rng()
	var stuck := ""
	for i in q.order.size():
		if finish_quest(q) != "quest":
			stuck = str(q.cur.get("id", "")) + " at " + str(q.task())
			break
		q.start_next(world, r)
	# 5 easy, 9 medium, 7 hard
	check(stuck == "" and q.all_done() and q.points == 5 * 15 + 9 * 38 + 7 * 75, "all_quests_can_finish", "%s done=%d points=%d" % [stuck, q.done, q.points])


# Play a quest up to its first task of this type.
func until(id: String, type: String) -> Q:
	var q := start(id)
	while not q.cur.is_empty() and q.task().type != type:
		satisfy(q)
	return q


func test_silent_screamer() -> void:
	var q := until("siren_song", "kill")
	var loud := q.event("kill", {"zombie": "screamer", "weapon": "bat", "shrieked": true})
	var quiet := q.event("kill", {"zombie": "screamer", "weapon": "bat", "shrieked": false})
	check(loud == "" and quiet == "task", "silent_screamer", "%s / %s" % [loud, quiet])


func test_farthest_gas() -> void:
	var t := start("long_way_round").task()
	check(t.type == "ride" and t.pos == Vector2(50, 50), "farthest_gas", str(t))


func test_night_shift_conditions() -> void:
	var q := start("night_shift")
	var noon := q.event("search", {"kind": "police", "dusk": false})
	var dusk := q.event("search", {"kind": "police", "dusk": true})
	check(noon == "" and dusk == "task", "search_only_at_dusk", "%s / %s" % [noon, dusk])
	q.event("kill", {"zombie": "walker", "weapon": "bat", "night": false})
	var day_prog: int = q.cur.prog
	q.event("kill", {"zombie": "runner", "weapon": "bat", "night": true})
	check(day_prog == 0 and q.cur.prog == 1, "kills_only_at_night", "%d / %d" % [day_prog, q.cur.prog])


func test_dusk_level_survives_task_change() -> void:
	# the generator level at dusk counts even when "survive" only comes up later that night
	var q := start("night_shift")
	satisfy(q)
	q.event("dusk", {"in_base": true, "core_frac": 0.4})
	satisfy(q)
	var res := q.event("dawn", {"core_frac": 0.3})
	check(res == "task", "dusk_level_survives_task_change", res)


func test_one_of_each() -> void:
	var q := start("clean_sweep")
	q.event("kill", {"zombie": "walker", "weapon": "bat"})
	q.event("kill", {"zombie": "walker", "weapon": "bat"})
	var twice: int = q.cur.prog
	q = Q.from_dict(JSON.parse_string(JSON.stringify(q.to_dict())))
	q.event("kill", {"zombie": "walker", "weapon": "bat"})
	var res := ""
	for z in Q.ZOMBIES.slice(1):
		res = q.event("kill", {"zombie": z, "weapon": "bat"})
	check(twice == 1 and res == "task", "one_of_each", "prog=%d res=%s" % [twice, res])
	q.restart_quest()
	check(q.missing().size() == Q.ZOMBIES.size(), "one_of_each_restarts", str(q.missing()))


func test_reach_every_station() -> void:
	# two supply spots at one station are one stop
	var w: Dictionary = world.duplicate(true)
	w.places.police = [Vector2(800, 200), Vector2(850, 260), Vector2(900, 1800)]
	var q := Q.new()
	q.deal(rng())
	q.order = ["last_light"]
	q.start_next(w, rng())
	var t := q.task()
	var at := func(p: Vector2): return q.event("tick", {"pos": p, "riding": false, "chased": false, "scrap": 0, "meds": 0})
	at.call(t.spots[0])
	at.call(t.spots[0])
	var once: int = q.cur.prog
	var res: String = at.call(t.spots[1])
	check(t.n == 2 and once == 1 and res == "task", "reach_every_station", "n=%d once=%d res=%s" % [t.n, once, res])


func test_old_slot_gets_new_quests() -> void:
	var d := {"order": ["first_light", "armoury", "medicine_run"], "done": 3, "points": 85, "seed": 7}
	var q := Q.from_dict(d)
	var q2 := Q.from_dict(d)
	check(q.order.slice(0, 3) == d.order and q.order.size() == 21 and q.done == 3 and q.points == 85 and not q.all_done() and q.order == q2.order, "old_slot_gets_new_quests", str(q.order))


func test_random_rescue() -> void:
	var got := {}
	var why := ""
	for s in 400:
		for id in ["still_inside", "medicine_run", "clean_sweep", "running_on_empty"]:
			var q := Q.new()
			var r := RandomNumberGenerator.new()
			r.seed = s
			q.deal(r)
			q.order = [id]
			q.start_next(world, r)
			var types: Array = q.cur.tasks.map(func(t): return t.type)
			var i := types.find("rescue")
			if types.count("rescue") > 1 or (i >= 0 and types.slice(i - 1, i + 2) != ["enter", "rescue", "escort"]):
				why = "%s %s" % [id, types]
			if i >= 0:
				got[id] = got.get(id, 0) + 1
	check(why == "", "random_rescue_whole_and_once", why)
	check(got.get("still_inside") == 400 and got.get("medicine_run", 0) > 40 and got.get("clean_sweep", 0) > 40 and not got.has("running_on_empty"), "random_rescue_medium_and_hard", str(got))
	# a town with nothing to go into never asks for one
	var w := {"places": {"": [Vector2(10, 10)]}, "base": Vector2.ZERO}
	var none := true
	for s in 200:
		var q := Q.new()
		var r := RandomNumberGenerator.new()
		r.seed = s
		q.order = ["medicine_run"]
		q.start_next(w, r)
		none = none and not q.cur.tasks.any(func(t): return t.type == "rescue")
	check(none, "no_rescue_without_a_building")


func test_rescue_flow() -> void:
	var q := start("still_inside")
	var t: Dictionary = q.task()
	check(t.type == "enter" and t.kind in ["pharmacy", "police", "fire", "school", "grocery", "mall"] and t.pos in world.places[t.kind], "enter_picks_a_town_building", str(t))
	check(q.event("enter", {"pos": t.pos + Vector2(30, 0)}) == "", "enter_other_door_ignored")
	check(q.event("enter", {"pos": t.pos}) == "task" and q.task().type == "rescue", "enter_marked_door")
	check(q.event("rescue", {}) == "task" and q.task().type == "escort", "rescue_found")
	check(q.event("tick", {"pos": Vector2.ZERO, "survivor_home": false, "riding": false, "chased": false, "scrap": 0, "meds": 0}) == "", "escort_waits")
	check(q.event("survivor_dead", {}) == "fail", "escort_fails_on_death")
	check(q.event("tick", {"pos": Vector2.ZERO, "survivor_home": true, "riding": false, "chased": false, "scrap": 0, "meds": 0}) == "task", "escort_home")


func test_survive_judged_from_dusk() -> void:
	# a generator already below half at dusk must not make the task impossible:
	# it passes if it ends the night above half of what it started with
	var a := start("hold_the_line")
	while a.task().type != "survive":
		satisfy(a)
	a.event("dusk", {"in_base": true, "core_frac": 0.45})
	var ok := a.event("dawn", {"core_frac": 0.3})
	var b := start("hold_the_line")
	while b.task().type != "survive":
		satisfy(b)
	b.event("dusk", {"in_base": true, "core_frac": 0.45})
	var bad := b.event("dawn", {"core_frac": 0.2})
	check(ok in ["task", "quest"] and bad == "fail", "survive_judged_from_dusk", "%s / %s" % [ok, bad])


func test_kill_counts_by_type() -> void:
	# night-only types ask for fewer kills
	var q := Q.new()
	var r := rng()
	var tpl: Dictionary = Q.POOL.filter(func(p): return p.type == "kill")[0]
	var worst := {}
	for i in 300:
		var t := q.roll_task(tpl, world, r)
		worst[t.zombie] = maxi(worst.get(t.zombie, 0), t.n)
	check(worst.get("bloater", 0) <= 2 and worst.get("runner", 0) <= 4 and worst.get("walker", 0) >= 6, "kill_counts_by_type", str(worst))


func test_difficulty_pays_and_saves() -> void:
	var got := {}
	for m in ["easy", "normal", "hard"]:
		var q := start("first_light")
		q.diff = m
		q.points = 0
		while q.cur.size() > 0:
			satisfy(q)
		got[m] = q.points
		check(Q.from_dict(JSON.parse_string(JSON.stringify(q.to_dict()))).diff == m, "difficulty_saved_" + m)
	check(got == {"easy": 10, "normal": 15, "hard": 20}, "difficulty_scales_points", str(got))
	check(Q.from_dict({}).diff == "normal" and Q.from_dict({"diff": "??"}).diff == "normal", "old_slot_is_normal")


func test_switching_difficulty_pays_the_easiest() -> void:
	# playing on easy and flipping to hard at the last second must not pay hard's points
	var idle := func(x: Q) -> void: x.event("search", {"kind": "nowhere"})
	var q := start("first_light")
	idle.call(q)
	q.diff = "easy"  # only passing through in the menu
	q.diff = "hard"
	check(q.reward("easy") == 15, "menu_flip_costs_nothing", str(q.reward("easy")))
	q.diff = "easy"
	idle.call(q)
	q.diff = "hard"
	q = Q.from_dict(JSON.parse_string(JSON.stringify(q.to_dict())))
	check(q.diff == "hard" and q.reward("easy") == 10, "lowest_remembered_after_save", "%s %d" % [q.diff, q.reward("easy")])
	while q.cur.size() > 0:
		satisfy(q)
	check(q.points == 10, "quest_pays_lowest_played", str(q.points))
	q.start_next(world, rng())
	check(q.reward("easy") == 20, "next_quest_pays_new_level", str(q.reward("easy")))
	q.diff = "easy"
	idle.call(q)
	q.diff = "hard"
	q.restart_quest()
	check(q.reward("easy") == 20, "restarted_quest_pays_new_level", str(q.reward("easy")))
