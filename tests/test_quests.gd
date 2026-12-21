extends SceneTree
# Headless tests for the quest rules (scripts/quests.gd).
# Run: godot --headless --path . -s res://tests/test_quests.gd

const Q := preload("res://scripts/quests.gd")

var fails := 0
var world := {"places": {
	"": [Vector2(100, 100), Vector2(300, 100)],
	"civic": [Vector2(1380, 543)],
	"pharmacy": [Vector2(500, 500)],
	"fire": [Vector2(600, 600), Vector2(700, 700)],
	"jail": [Vector2(2100, 900), Vector2(2200, 950)],
	"police": [Vector2(800, 200), Vector2(900, 1800)],
	"gas": [Vector2(10, 10), Vector2(20, 20), Vector2(30, 30), Vector2(40, 40), Vector2(50, 50)],
	"hardware": [Vector2(1000, 1000)],
	"garage": [Vector2(1100, 1100), Vector2(1200, 1200)],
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
				res = q.event("search", {"kind": t.kind})
		"kill":
			for i in t.n:
				res = q.event("kill", {"zombie": t.zombie, "weapon": "pistol"})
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
	check(q.order.size() == 5 and q.order[0] == "first_light" and uniq.size() == 5, "deal_first_light_first", str(q.order))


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
		if q.cur.tasks.size() != want[qd.level]:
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
	check(res == "quest" and q.points == 10 and q.done == 1, "quest_completes_with_points", "res=%s points=%d done=%d" % [res, q.points, q.done])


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


func test_all_done_after_five() -> void:
	var q := dealt()
	var r := rng()
	for i in 5:
		finish_quest(q)
		q.start_next(world, r)
	check(q.all_done() and q.cur.is_empty() and q.points == 10 + 10 + 25 + 25 + 50, "all_done_after_five", "done=%d points=%d" % [q.done, q.points])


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
