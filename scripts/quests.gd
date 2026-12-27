class_name Quests
extends RefCounted
# Quest rules: the written quests, the task pool, dealing, rolling and progress.
# Pure logic, no nodes: main.gd feeds it events and draws it. Tests: tests/test_quests.gd.

const POINTS := {"easy": 10, "medium": 25, "hard": 50}
const DIFF_POINTS := {"easy": 1.0, "normal": 1.5, "hard": 2.0}  # what the slot's difficulty multiplies them by
const REACH := 40.0  # how close Rook must get to a place's supply spot to count as there

# Each quest: a written backbone. {"pool": true} slots are filled from POOL at the quest's level.
# "n" is a [min, max] range rolled when the quest starts.
const RESCUE_KINDS := ["hospital", "school", "police", "grocery", "pharmacy", "fire", "mall"]  # where people may hide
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
		{"type": "search", "kinds": ["hospital", "fire"], "n": [1, 1]},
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
	{"id": "still_inside", "name": "Still inside", "level": "medium", "tasks": [
		{"type": "enter", "kinds": RESCUE_KINDS},
		{"type": "rescue"},
		{"type": "escort"},
		{"pool": true},
		{"pool": true},
		{"type": "survive"}]},
	{"id": "dead_letters", "name": "Dead letters", "level": "easy", "tasks": [
		{"type": "reach", "kinds": ["school"]},
		{"type": "search", "kinds": ["school"], "n": [1, 1]},
		{"pool": true},
		{"type": "kill", "zombie": "crawler", "n": [4, 4]},
		{"type": "home"}]},
	{"id": "corner_store", "name": "Corner store", "level": "easy", "tasks": [
		{"type": "reach", "kinds": ["grocery"]},
		{"type": "search", "kinds": ["grocery"], "n": [1, 1]},
		{"type": "search", "kinds": [""], "n": [2, 2]},
		{"pool": true},
		{"type": "home"}]},
	{"id": "quiet_streets", "name": "Quiet streets", "level": "easy", "tasks": [
		{"type": "ride", "kinds": ["park"]},
		{"type": "kill_with", "zombie": "walker", "weapon": "bat", "n": [5, 5]},
		{"pool": true},
		{"pool": true},
		{"type": "home"}]},
	{"id": "last_orders", "name": "Last orders", "level": "medium", "tasks": [
		{"type": "reach_unseen", "kinds": ["liquor"]},
		{"type": "search", "kinds": ["liquor"], "n": [1, 1]},
		{"pool": true},
		{"type": "kill", "zombie": "runner", "n": [3, 3]},
		{"pool": true},
		{"type": "home"}]},
	{"id": "iron_and_stone", "name": "Iron and stone", "level": "medium", "tasks": [
		{"type": "reach", "kinds": ["cemetery"]},
		{"type": "search", "kinds": ["cemetery"], "n": [1, 1]},
		{"type": "kill", "zombie": "bloater", "n": [1, 1]},
		{"pool": true},
		{"type": "build", "n": [2, 2]},
		{"type": "survive"}]},
	{"id": "mall_rats", "name": "Mall rats", "level": "medium", "tasks": [
		{"type": "reach", "kinds": ["mall"]},
		{"type": "search", "kinds": ["mall"], "n": [2, 2]},
		{"type": "kill", "zombie": "walker", "n": [6, 6]},
		{"pool": true},
		{"pool": true},
		{"type": "home"}]},
	{"id": "open_season", "name": "Open season", "level": "medium", "tasks": [
		{"type": "search", "kinds": ["gun"], "n": [1, 1]},
		{"type": "collect", "res": "meds", "n": [2, 2]},
		{"type": "kill_with", "zombie": "", "weapon": "shotgun", "n": [4, 4]},
		{"pool": true},
		{"pool": true},
		{"type": "survive"}]},
	{"id": "siren_song", "name": "Siren song", "level": "hard", "tasks": [
		{"type": "reach_unseen", "kinds": ["fire"]},
		{"type": "search", "kinds": ["fire"], "n": [1, 1]},
		{"type": "kill", "zombie": "screamer", "n": [1, 1], "silent": true},
		{"pool": true},
		{"pool": true},
		{"type": "build", "n": [3, 3]},
		{"type": "survive"}]},
	{"id": "lockdown", "name": "Lockdown", "level": "hard", "tasks": [
		{"type": "reach_unseen", "kinds": ["jail"]},
		{"type": "search", "kinds": ["jail"], "n": [1, 1]},
		{"type": "kill_with", "zombie": "riot", "weapon": "bat", "n": [2, 2]},
		{"pool": true},
		{"pool": true},
		{"type": "collect", "res": "scrap", "n": [12, 12]},
		{"type": "survive", "core_half": true}]},
	{"id": "long_way_round", "name": "Long way round", "level": "hard", "tasks": [
		{"type": "ride", "kinds": ["gas"], "far": true},
		{"type": "search", "kinds": ["gas"], "n": [1, 1]},
		{"type": "ride", "kinds": ["police"]},
		{"type": "search", "kinds": ["police"], "n": [1, 1]},
		{"pool": true},
		{"pool": true},
		{"type": "home"}]},
	{"id": "the_fair", "name": "The fair", "level": "medium", "tasks": [
		{"type": "reach", "kinds": ["fair"]},
		{"type": "search", "kinds": ["fair"], "n": [1, 1]},
		{"pool": true},
		{"type": "kill", "zombie": "crawler", "n": [5, 5]},
		{"pool": true},
		{"type": "home"}]},
	{"id": "town_hall_meeting", "name": "Town hall meeting", "level": "medium", "tasks": [
		{"type": "reach", "kinds": ["civic"]},
		{"type": "search", "kinds": ["civic"], "n": [1, 1]},
		{"type": "search", "kinds": ["school"], "n": [1, 1]},
		{"pool": true},
		{"pool": true},
		{"type": "survive"}]},
	{"id": "night_shift", "name": "Night shift", "level": "hard", "tasks": [
		{"type": "search", "kinds": ["police"], "n": [1, 1], "when": "dusk"},
		{"type": "kill", "zombie": "", "n": [8, 8], "when": "night"},
		{"type": "survive", "core_half": true},
		{"pool": true},
		{"pool": true},
		{"type": "build", "n": [4, 4]},
		{"type": "survive"}]},
	{"id": "clean_sweep", "name": "Clean sweep", "level": "hard", "tasks": [
		{"type": "kill_each"},
		{"pool": true},
		{"pool": true},
		{"type": "search", "kinds": [""], "n": [3, 3]},
		{"type": "collect", "res": "meds", "n": [2, 2]},
		{"type": "build", "n": [2, 2]},
		{"type": "survive"}]},
	{"id": "last_light", "name": "Last light", "level": "hard", "tasks": [
		{"type": "reach_all", "kinds": ["police"]},
		{"type": "search", "kinds": ["gun"], "n": [1, 1]},
		{"type": "kill_with", "zombie": "riot", "weapon": "shotgun", "n": [1, 1]},
		{"pool": true},
		{"pool": true},
		{"pool": true},
		{"type": "survive", "core_half": true}]},
]

# every type of the dead, for "one of each" tasks
const ZOMBIES := ["walker", "crawler", "runner", "bloater", "screamer", "riot"]
const SAME_PLACE := 200.0  # supply spots of one kind closer than this belong to one place ("visit every ...")

# Places pool tasks may send Rook to ("" = houses), when the map has them.
const POOL_KINDS := ["", "gas", "hospital", "police", "fire", "pharmacy", "garage", "hardware", "school", "cemetery", "grocery", "gun", "liquor", "mall", "park", "fair"]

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
	{"type": "enter", "levels": ["medium", "hard"], "kinds": RESCUE_KINDS, "then": ["rescue", "escort"]},  # one draw, three tasks
]

const KIND_NAME := {"": "house", "civic": "city hall", "jail": "jail", "police": "police station", "fire": "fire station",
	"gas": "gas station", "hardware": "hardware store", "gun": "gun shop", "pharmacy": "pharmacy", "hospital": "hospital", "garage": "garage",
	"grocery": "grocery store", "liquor": "liquor store", "school": "school", "cemetery": "cemetery", "mall": "mall", "park": "park", "fair": "amusement park"}

var order: Array = []  # quest ids in the dealt order
var done := 0
var points := 0
var diff := "normal"  # the slot's difficulty (main.gd DIFF), picked when the slot starts, changed from the pause menu
var seed_val := 0  # the deal's seed, so rolls after a restart can be reproduced
var cur: Dictionary = {}  # {"id","name","level","tasks","step","prog","spoiled","seen"}; seen: what "each"/"every" tasks have ticked off


func deal(rng: RandomNumberGenerator) -> void:
	seed_val = rng.seed
	order = ["first_light"] + _shuffled(QUESTS.map(func(q): return q.id).filter(func(id): return id != "first_light"), rng)
	done = 0
	points = 0
	cur = {}


static func _shuffled(rest: Array, rng: RandomNumberGenerator) -> Array:
	for i in range(rest.size() - 1, 0, -1):  # Fisher-Yates with the given rng
		var j := rng.randi_range(0, i)
		var tmp = rest[i]
		rest[i] = rest[j]
		rest[j] = tmp
	return rest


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
	var hideout: bool = RESCUE_KINDS.any(func(k): return not world.get("places", {}).get(k, []).is_empty())
	for tpl in qd.tasks:
		if tpl.get("pool", false):
			# a rescue comes once a quest at most, and only when the town has somewhere to hide
			var can: Array = POOL.filter(func(p): return qd.level in p.levels and (not p.has("then") or (hideout and not p.type in used)))
			var picks: Array = can.filter(func(p): return not p.type in used)
			if picks.is_empty():
				picks = can
			var p: Dictionary = picks[rng.randi_range(0, picks.size() - 1)]
			used.append(p.type)
			tasks.append(roll_task(p, world, rng))
			for more in p.get("then", []):
				tasks.append(roll_task({"type": more}, world, rng))
		else:
			tasks.append(roll_task(tpl, world, rng))
	cur = {"id": qd.id, "name": qd.name, "level": qd.level, "tasks": tasks, "step": 0, "prog": 0, "spoiled": false, "seen": []}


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
		"enter":  # one marked building of those kinds the town has
			var ok: Array = tpl.kinds.filter(func(k): return not places.get(k, []).is_empty())
			t.kind = ok[rng.randi_range(0, ok.size() - 1)] if not ok.is_empty() else tpl.kinds[0]
			t.kinds = [t.kind]
			var spots: Array = places.get(t.kind, [])
			t.pos = spots[rng.randi_range(0, spots.size() - 1)] if not spots.is_empty() else Vector2.ZERO
		"reach", "ride", "reach_unseen":
			t.kinds = _pick_kind(tpl, world, rng)
			t.kind = t.kinds[0]
			var spots: Array = places.get(t.kind, [])
			t.pos = spots[rng.randi_range(0, spots.size() - 1)] if not spots.is_empty() else Vector2.ZERO
			if tpl.get("far", false):  # the one farthest from the base
				t.far = true
				var base: Vector2 = world.get("base", Vector2.ZERO)
				for p in spots:
					if p.distance_to(base) > t.pos.distance_to(base):
						t.pos = p
		"reach_all":  # every place of that kind, one spot each
			t.kinds = tpl.kinds
			t.kind = t.kinds[0]
			t.spots = []
			for p in places.get(t.kind, []):
				if t.spots.all(func(o): return o.distance_to(p) > SAME_PLACE):
					t.spots.append(p)
			t.n = maxi(t.spots.size(), 1)
		"kill_each":
			t.n = ZOMBIES.size()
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
	if tpl.has("when"):
		t.when = tpl.when
	if tpl.has("silent"):
		t.silent = tpl.silent
	t.text = task_text(t)
	return t


static func kind_name(k: String, plural := false) -> String:
	var s: String = KIND_NAME.get(k, k)
	if not plural:
		return s
	if s == "pharmacy":
		return "pharmacies"
	return s + "s"


static func zombie_name(z: String) -> String:
	return {"": "zombie", "riot": "riot zombie"}.get(z, z)


static func task_text(t: Dictionary) -> String:
	var n: int = t.get("n", 1)
	var kinds: Array = t.get("kinds", [])
	var place := " or ".join(kinds.map(func(k): return kind_name(k, n > 1)))
	match t.type:
		"reach":
			return "Go to the %s" % kind_name(t.kind) if t.kind == "civic" else "Go to the marked %s" % kind_name(t.kind)
		"enter":
			return "Get inside the marked %s" % kind_name(t.kind)
		"rescue":
			return "Find the survivor hiding inside"
		"escort":
			return "Bring the survivor back to the base"
		"ride":
			return "Ride a bike to the %s %s" % ["farthest" if t.get("far", false) else "marked", kind_name(t.kind)]
		"reach_all":
			return "Go to every %s in town" % kind_name(t.kind)
		"kill_each":
			return "Kill one of every kind of zombie"
		"reach_unseen":
			return "Reach the marked %s without being chased" % kind_name(t.kind)
		"search":
			return "Search %s %s" % [str(n) if n > 1 else ("the" if t.kind == "jail" else "a"), place] + (" at dusk or later" if t.get("when", "") == "dusk" else "")
		"kill":
			var what := zombie_name(t.zombie)
			return ("Kill %d %ss" % [n, what] if n > 1 else "Kill a %s" % what) + (" at night" if t.get("when", "") == "night" else "") + (" before it shrieks" if t.get("silent", false) else "")
		"kill_with":
			var who := zombie_name(t.zombie) + ("s" if n > 1 else "")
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


func reward(level: String) -> int:
	return roundi(POINTS[level] * DIFF_POINTS[pays_at()])


# A quest pays at the easiest level it was played on ("pay", noted by every event), so switching up just before
# the end earns nothing extra. Flipping through the levels in the pause menu doesn't count.
func pays_at() -> String:
	var was: String = cur.get("pay", diff)
	return diff if DIFF_POINTS[diff] < DIFF_POINTS[was] else was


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
	cur.seen = []
	cur.erase("pay")


# What a "one of each" task still needs.
func missing() -> Array:
	return ZOMBIES.filter(func(z): return not z in cur.get("seen", []))


# The places a "visit every" task still needs.
func unvisited() -> Array:
	var spots: Array = task().get("spots", [])
	return range(spots.size()).filter(func(i): return not str(i) in cur.seen).map(func(i): return spots[i])


func _tick_off(what: String) -> String:
	if what in cur.seen:
		return ""
	cur.seen.append(what)
	return _count()


func _advance() -> String:
	cur.step += 1
	cur.prog = 0
	cur.spoiled = false
	cur.seen = []
	if cur.step < cur.tasks.size():
		return "task"
	points += reward(cur.level)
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
	cur["pay"] = pays_at()
	if kind == "dusk":  # kept whatever the task is: "survive" may only come up later that night
		cur.core_dusk = float(d.get("core_frac", 1.0))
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
		["tick", "reach_all"]:
			for i in t.spots.size():
				if d.pos.distance_to(t.spots[i]) < REACH:
					return _tick_off(str(i))
		["enter", "enter"]:
			if d.pos.distance_to(t.pos) < 4.0:
				return _advance()
		["rescue", "rescue"]:
			return _advance()
		["tick", "escort"]:
			if d.get("survivor_home", false):
				return _advance()
		["survivor_dead", "rescue"], ["survivor_dead", "escort"]:
			return "fail"
		["tick", "home"]:
			if d.get("in_base", false):  # done the moment he is inside the walls; dusk outside still fails
				return _advance()
		["tick", "collect"]:
			if int(d.get(t.res, 0)) >= t.n:
				return _advance()
		["search", "search"]:
			if d.kind in t.kinds and (t.get("when", "") != "dusk" or d.get("dusk", false)):
				return _count()
		["kill", "kill"]:
			if t.get("when", "") == "night" and not d.get("night", false):
				return ""
			if t.get("silent", false) and d.get("shrieked", false):
				return ""
			if t.zombie == "" or d.zombie == t.zombie:
				return _count()
		["kill", "kill_each"]:
			if d.zombie in ZOMBIES:
				return _tick_off(d.zombie)
		["kill", "kill_with"]:
			if d.weapon == t.weapon and (t.zombie == "" or d.zombie == t.zombie):
				return _count()
		["build", "build"]:
			return _count()
		["dusk", "home"]:
			return _advance() if d.in_base else "fail"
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
			if t.has("spots"):
				t.spots = t.spots.map(func(p): return [p.x, p.y])
	return {"order": order, "done": done, "points": points, "diff": diff, "seed": seed_val, "cur": c}


static func from_dict(d: Dictionary) -> Quests:
	var q := Quests.new()
	q.order = Array(d.get("order", []))
	q.done = int(d.get("done", 0))
	q.points = int(d.get("points", 0))
	if DIFF_POINTS.has(d.get("diff")):  # slots from before difficulty existed stay on normal
		q.diff = d.diff
	q.seed_val = int(d.get("seed", 0))
	if not q.order.is_empty():  # a slot from before some quests existed: they join the end, in this slot's own order
		var rng := RandomNumberGenerator.new()
		rng.seed = q.seed_val
		q.order += _shuffled(QUESTS.map(func(x): return x.id).filter(func(id): return not id in q.order), rng)
	var c: Dictionary = d.get("cur", {})
	if not c.is_empty():
		c = c.duplicate(true)
		c.step = int(c.get("step", 0))
		c.prog = int(c.get("prog", 0))
		c.spoiled = bool(c.get("spoiled", false))
		c.seen = Array(c.get("seen", []))
		for t in c.tasks:
			if t.has("pos"):
				t.pos = Vector2(t.pos[0], t.pos[1])
			if t.has("spots"):
				t.spots = t.spots.map(func(p): return Vector2(p[0], p[1]))
			t.n = int(t.get("n", 1))
	q.cur = c
	return q
