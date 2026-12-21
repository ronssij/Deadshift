class_name Quests
extends RefCounted
# Quest rules: the written quests, the task pool, dealing, rolling and progress.
# Pure logic, no nodes: main.gd feeds it events and draws it. Tests: tests/test_quests.gd.

const POINTS := {"easy": 10, "medium": 25, "hard": 50}
const REACH := 40.0  # how close Rook must get to a place's supply spot to count as there

# Each quest: a written backbone. {"pool": true} slots are filled from POOL at the quest's level.
# "n" is a [min, max] range rolled when the quest starts.
const QUESTS := [
	{"id": "first_light", "name": "First light", "level": "easy", "tasks": [
		{"type": "reach", "kinds": ["civic"]},
		{"type": "search", "kinds": [""], "n": [2, 2]},
		{"pool": true},
		{"type": "kill", "zombie": "walker", "n": [3, 3]},
		{"type": "home"}]},
	{"id": "running_on_empty", "name": "Running on empty", "level": "easy", "tasks": [
		{"type": "ride", "kinds": ["gas"]},
		{"type": "search", "kinds": ["gas"], "n": [1, 1]},
		{"pool": true},
		{"pool": true},
		{"type": "home"}]},
	{"id": "medicine_run", "name": "Medicine run", "level": "medium", "tasks": [
		{"type": "reach", "kinds": ["fire"]},
		{"type": "search", "kinds": ["pharmacy"], "n": [1, 1]},
		{"pool": true},
		{"type": "search", "kinds": ["pharmacy", "fire"], "n": [1, 1]},
		{"pool": true},
		{"type": "home"}]},
	{"id": "hold_the_line", "name": "Hold the line", "level": "medium", "tasks": [
		{"type": "search", "kinds": ["hardware", "garage"], "n": [1, 1]},
		{"type": "collect", "res": "scrap", "n": [8, 8]},
		{"type": "build", "n": [3, 3]},
		{"pool": true},
		{"pool": true},
		{"type": "survive", "core_half": true}]},
	{"id": "armoury", "name": "The armoury", "level": "hard", "tasks": [
		{"type": "reach_unseen", "kinds": ["police"]},
		{"type": "search", "kinds": ["police"], "n": [1, 1]},
		{"type": "search", "kinds": ["jail"], "n": [1, 1]},
		{"type": "kill_with", "zombie": "riot", "weapon": "bat", "n": [1, 1]},
		{"pool": true},
		{"pool": true},
		{"type": "survive"}]},
]

# Places pool tasks may send Rook to ("" = houses), when the map has them.
const POOL_KINDS := ["", "gas", "police", "fire", "pharmacy", "garage", "hardware", "school", "cemetery", "grocery", "gun", "liquor", "mall", "park"]

const POOL := [
	{"type": "reach", "levels": ["easy", "medium"]},
	{"type": "ride", "levels": ["easy", "medium"]},
	{"type": "search", "levels": ["easy", "medium", "hard"], "n": [1, 3]},
	# runners and bloaters only come out at night, so they're asked for in smaller numbers
	{"type": "kill", "levels": ["easy", "medium", "hard"], "zombies": {"walker": [3, 8], "crawler": [3, 8], "runner": [2, 4], "bloater": [1, 2]}},
	{"type": "kill_with", "levels": ["medium", "hard"], "weapons": ["bat", "pistol", "shotgun"], "n": [3, 6]},
	{"type": "collect", "levels": ["easy", "medium"], "n": [6, 12]},
	{"type": "build", "levels": ["medium", "hard"], "n": [2, 4]},
	{"type": "reach_unseen", "levels": ["hard"]},
]

const KIND_NAME := {"": "house", "civic": "city hall", "jail": "jail", "police": "police station", "fire": "fire station",
	"gas": "gas station", "hardware": "hardware store", "gun": "gun shop", "pharmacy": "pharmacy", "garage": "garage",
	"grocery": "grocery store", "liquor": "liquor store", "school": "school", "cemetery": "cemetery", "mall": "mall", "park": "park"}

var order: Array = []  # quest ids in the dealt order
var done := 0
var points := 0
var seed_val := 0  # the deal's seed, so rolls after a restart can be reproduced
var cur: Dictionary = {}  # {"id","name","level","tasks","step","prog","spoiled"}


func deal(rng: RandomNumberGenerator) -> void:
	seed_val = rng.seed
	var rest: Array = []
	for q in QUESTS:
		if q.id != "first_light":
			rest.append(q.id)
	for i in range(rest.size() - 1, 0, -1):  # Fisher-Yates with the given rng
		var j := rng.randi_range(0, i)
		var tmp = rest[i]
		rest[i] = rest[j]
		rest[j] = tmp
	order = ["first_light"] + rest
	done = 0
	points = 0
	cur = {}


func _quest_def(id: String) -> Dictionary:
	for q in QUESTS:
		if q.id == id:
			return q
	return {}


func start_next(world: Dictionary, rng: RandomNumberGenerator) -> void:
	cur = {}
	if done >= order.size():
		return
	var qd := _quest_def(order[done])
	var used: Array = []
	for tpl in qd.tasks:
		if not tpl.get("pool", false):
			used.append(tpl.type)
	var tasks: Array = []
	for tpl in qd.tasks:
		if tpl.get("pool", false):
			var picks: Array = POOL.filter(func(p): return qd.level in p.levels and not p.type in used)
			if picks.is_empty():
				picks = POOL.filter(func(p): return qd.level in p.levels)
			var p: Dictionary = picks[rng.randi_range(0, picks.size() - 1)]
			used.append(p.type)
			tasks.append(roll_task(p, world, rng))
		else:
			tasks.append(roll_task(tpl, world, rng))
	cur = {"id": qd.id, "name": qd.name, "level": qd.level, "tasks": tasks, "step": 0, "prog": 0, "spoiled": false}


func _pick_kind(tpl: Dictionary, world: Dictionary, rng: RandomNumberGenerator) -> Array:
	var places: Dictionary = world.get("places", {})
	if tpl.has("kinds"):
		return tpl.kinds
	if tpl.has("kind"):
		return [tpl.kind]
	var ok: Array = POOL_KINDS.filter(func(k): return places.has(k) and not places[k].is_empty())
	return [ok[rng.randi_range(0, ok.size() - 1)]] if not ok.is_empty() else [""]


func roll_task(tpl: Dictionary, world: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var places: Dictionary = world.get("places", {})
	var t := {"type": tpl.type, "n": 1}
	if tpl.has("n"):
		t.n = rng.randi_range(tpl.n[0], tpl.n[1])
	match tpl.type:
		"reach", "ride", "reach_unseen":
			t.kinds = _pick_kind(tpl, world, rng)
			t.kind = t.kinds[0]
			var spots: Array = places.get(t.kind, [])
			t.pos = spots[rng.randi_range(0, spots.size() - 1)] if not spots.is_empty() else Vector2.ZERO
		"search":
			t.kinds = _pick_kind(tpl, world, rng)
			t.kind = t.kinds[0]
			var total := 0
			for k in t.kinds:
				total += places.get(k, []).size()
			t.n = clampi(t.n, 1, maxi(total, 1))  # never ask for more spots than the town has
		"kill":
			if tpl.has("zombie"):
				t.zombie = tpl.zombie
			else:
				var types: Array = tpl.zombies.keys()
				t.zombie = types[rng.randi_range(0, types.size() - 1)]
				t.n = rng.randi_range(tpl.zombies[t.zombie][0], tpl.zombies[t.zombie][1])
		"kill_with":
			t.zombie = tpl.get("zombie", "")
			t.weapon = tpl.weapon if tpl.has("weapon") else tpl.weapons[rng.randi_range(0, tpl.weapons.size() - 1)]
		"collect":
			t.res = tpl.get("res", "scrap" if rng.randf() < 0.7 else "meds")
			if t.res == "meds":
				t.n = 2
		"survive":
			t.core_half = tpl.get("core_half", false)
	t.text = task_text(t)
	return t


static func kind_name(k: String, plural := false) -> String:
	var s: String = KIND_NAME.get(k, k)
	if not plural:
		return s
	if s == "pharmacy":
		return "pharmacies"
	return s + "s"


static func task_text(t: Dictionary) -> String:
	var n: int = t.get("n", 1)
	var kinds: Array = t.get("kinds", [])
	var place := " or ".join(kinds.map(func(k): return kind_name(k, n > 1)))
	match t.type:
		"reach":
			return "Go to the %s" % kind_name(t.kind) if t.kind == "civic" else "Go to the marked %s" % kind_name(t.kind)
		"ride":
			return "Ride a bike to the marked %s" % kind_name(t.kind)
		"reach_unseen":
			return "Reach the marked %s without being chased" % kind_name(t.kind)
		"search":
			return "Search %s %s" % [str(n) if n > 1 else ("the" if t.kind == "jail" else "a"), place]
		"kill":
			return "Kill %d %ss" % [n, t.zombie] if n > 1 else "Kill a %s" % t.zombie
		"kill_with":
			var who: String = (t.zombie + "s" if n > 1 else t.zombie) if t.zombie != "" else ("zombies" if n > 1 else "zombie")
			var w: String = "the " + t.weapon
			return "Kill %d %s with %s" % [n, who, w] if n > 1 else "Kill a %s with %s" % [who, w]
		"collect":
			return "Carry %d %s" % [n, t.res]
		"build":
			return "Build %d barricades" % n
		"home":
			return "Get back to the base before dark"
		"survive":
			return "Survive the night (generator above half)" if t.get("core_half", false) else "Survive the night"
	return t.type


func task() -> Dictionary:
	if cur.is_empty():
		return {}
	return cur.tasks[cur.step]


func all_done() -> bool:
	return not order.is_empty() and done >= order.size()


func restart_quest() -> void:
	if cur.is_empty():
		return
	cur.step = 0
	cur.prog = 0
	cur.spoiled = false


func _advance() -> String:
	cur.step += 1
	cur.prog = 0
	cur.spoiled = false
	cur.erase("core_dusk")
	if cur.step < cur.tasks.size():
		return "task"
	points += POINTS[cur.level]
	done += 1
	cur = {}
	return "quest"


func _count() -> String:
	cur.prog += 1
	return _advance() if cur.prog >= task().n else ""


func event(kind: String, d: Dictionary) -> String:
	var t := task()
	if t.is_empty():
		return ""
	match [kind, t.type]:
		["tick", "reach"]:
			if d.pos.distance_to(t.pos) < REACH:
				return _advance()
		["tick", "ride"]:
			if d.riding and d.pos.distance_to(t.pos) < REACH:
				return _advance()
		["tick", "reach_unseen"]:
			var there: bool = d.pos.distance_to(t.pos) < REACH
			if d.chased:
				cur.spoiled = true  # spotted: shake them off, then come back unseen
			elif cur.spoiled:
				if not there:
					cur.spoiled = false
			elif there:
				return _advance()
		["tick", "home"]:
			if d.get("in_base", false):  # done the moment he is inside the walls; dusk outside still fails
				return _advance()
		["tick", "collect"]:
			if int(d.get(t.res, 0)) >= t.n:
				return _advance()
		["search", "search"]:
			if d.kind in t.kinds:
				return _count()
		["kill", "kill"]:
			if d.zombie == t.zombie:
				return _count()
		["kill", "kill_with"]:
			if d.weapon == t.weapon and (t.zombie == "" or d.zombie == t.zombie):
				return _count()
		["build", "build"]:
			return _count()
		["dusk", "home"]:
			return _advance() if d.in_base else "fail"
		["dusk", "survive"]:
			cur.core_dusk = float(d.get("core_frac", 1.0))
		["dawn", "survive"]:
			# "above half" is judged against the night itself: half of max, or half of what the generator had at dusk if that was lower
			var need := minf(0.5, 0.5 * float(cur.get("core_dusk", 1.0)))
			return "fail" if t.get("core_half", false) and d.core_frac < need else _advance()
	return ""


func to_dict() -> Dictionary:
	var c := {}
	if not cur.is_empty():
		c = cur.duplicate(true)
		for t in c.tasks:
			if t.has("pos"):
				t.pos = [t.pos.x, t.pos.y]
	return {"order": order, "done": done, "points": points, "seed": seed_val, "cur": c}


static func from_dict(d: Dictionary) -> Quests:
	var q := Quests.new()
	q.order = Array(d.get("order", []))
	q.done = int(d.get("done", 0))
	q.points = int(d.get("points", 0))
	q.seed_val = int(d.get("seed", 0))
	var c: Dictionary = d.get("cur", {})
	if not c.is_empty():
		c = c.duplicate(true)
		c.step = int(c.get("step", 0))
		c.prog = int(c.get("prog", 0))
		c.spoiled = bool(c.get("spoiled", false))
		for t in c.tasks:
			if t.has("pos"):
				t.pos = Vector2(t.pos[0], t.pos[1])
			t.n = int(t.get("n", 1))
	q.cur = c
	return q
