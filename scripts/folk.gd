class_name Folk
extends RefCounted
# The people who live at the base: beds, jobs, going down and dying. main.gd owns one and draws it;
# each person is a survivor.gd node. Tests: tests/smoke_folk.gd.

const NAMES := ["Mara", "Odell", "Priya", "Wren", "Tomas", "Inez", "Cole", "Dara", "Felix", "Juno",
	"Hollis", "Nadia", "Corin", "Ruben", "Vera", "Arlo", "Esme", "Idris", "Petra", "Linus"]
const LOOKS := 6  # folk0..5 sheets
const MAX_BEDS := 3
const BED_COST := 40
const JOBS := {
	"guard": ["GUARD", "Shoots at the dead near the gate at night."],
	"mechanic": ["MECHANIC", "Fixes up the base a bit every dawn."],
	"scavenger": ["SCAVENGER", "Brings supplies every day. May not return."]}
const TALK := 16.0  # how close Rook must be to talk or to help
const PREY := 60.0  # night zombies this close to somebody go for them
const DOWN_LEN := 20.0  # seconds to reach somebody who is down
const HELP_LEN := 2.0  # seconds E is held to help them
const BURY_LEN := 3.0  # seconds E is held to bury somebody
const HEAL := 30.0  # health a night's rest gives back, and what they get up with
const REPAIR := 60.0  # generator health a mechanic restores at dawn
const MEND := 100.0  # barricade health, all of them together
const LEAVE_AT := 30.0  # seconds into the day a scavenger sets off; not later than half the day
const BACK_BEFORE := 180.0  # seconds before night they return
const LOST := 0.05  # chance a trip is the last one
const HURT := 0.15  # chance they come back hurt
# where they stand, in base coordinates; clear of the workbench so E never has to choose
const GUARD_POSTS := [Vector2(150, 425), Vector2(172, 425), Vector2(130, 430), Vector2(190, 430)]
const DAY_POSTS := [Vector2(140, 500), Vector2(162, 490), Vector2(184, 480), Vector2(140, 475)]
const NIGHT_POSTS := [Vector2(204, 474), Vector2(186, 490), Vector2(182, 464), Vector2(222, 468)]
const BEDS := [Vector2(232, 418), Vector2(232, 432), Vector2(232, 446)]  # in the open: the fences hide what stands close to them
const SACK := Vector2(205, 428)  # where a scavenger leaves what they brought
const GATE := Vector2(150, 345)

var main
var beds := 1
var people: Array = []
var graves: Array = []  # {name, day}, and pos when it lies out in town instead of by the wall
var bodies: Array = []  # {name, day, look, facing, pos: [x, y]}: the dead lie where they fell until Rook buries them
var bury_t := 0.0
var talk = null  # who Rook is talking to (the open job box)
var props: Array = []  # sprites of the beds, bodies and graves


func setup(m) -> void:
	main = m
	_show_props()


func newcomer():
	var p = main.SurvivorScript.new()
	p.main = main
	var names := NAMES.filter(func(n): return people.all(func(o): return o.who != n) and (graves + bodies).all(func(g): return g.name != n))
	p.who = names.pick_random() if not names.is_empty() else NAMES.pick_random()
	p.look = range(LOOKS).filter(func(l): return people.all(func(o): return o.look != l)).pick_random() if people.size() < LOOKS else randi() % LOOKS
	main.world_node.add_child(p)
	p.init()
	return p


# those with a bed; anyone else moves on at dawn
func residents() -> Array:
	return people.filter(func(p): return not p.guest)


func join(p) -> void:
	p.guest = residents().size() >= beds
	p.state = "home"
	people.append(p)
	main.show_msg("No free bed. %s will rest here and move on at dawn." % p.who if p.guest else "%s takes the free bed. Talk to them to give them a job." % p.who)


func post(p) -> Vector2:
	var i: int = people.find(p) % 4
	return main.BASE_OFS + (GUARD_POSTS if p.job == "guard" and not p.guest else (NIGHT_POSTS if main.is_night else DAY_POSTS))[i]


# whoever Rook can talk to or help here
func near(p: Vector2):
	var best = null
	for o in people:
		if o.state in ["home", "down"] and o.wpos.distance_to(p) < TALK and (best == null or o.wpos.distance_to(p) < best.wpos.distance_to(p)):
			best = o
	return best


# who a zombie at p goes for at night
func prey(p: Vector2):
	var best = null
	for o in people:
		if o.state == "home" and o.wpos.distance_to(p) < PREY and (best == null or o.wpos.distance_to(p) < best.wpos.distance_to(p)):
			best = o
	return best


# the dead lose interest in somebody who fell, left or died
func forget(p) -> void:
	for z in main.zombies:
		if typeof(z.target) == TYPE_OBJECT and z.target == p:
			z.target = null
			z.think = 0.0


# whose body Rook can bury here; the living, doors and things to pick up come first
func body_near(p: Vector2):
	if main.hero.riding != null or near(p) != null or main.door_near(p) != null or main.loot_near(p) != null:
		return null
	for b in bodies:
		if _at(b).distance_to(p) < TALK:
			return b
	return null


func _at(o: Dictionary) -> Vector2:
	return Vector2(o.pos[0], o.pos[1])


func _bury(b: Dictionary) -> void:
	bury_t = 0.0
	bodies.erase(b)
	var g := {"name": b.name, "day": b.day}
	if not main.in_base(_at(b)):
		g["pos"] = b.pos
	graves.append(g)
	_show_props()
	main.sfx("loot1", main.hero.wpos, -4.0, 0.7)
	main.show_msg("You buried %s." % b.name)


# somebody died: they lie here till they're buried
func leave_body(p) -> void:
	bodies.append({"name": p.who, "day": main.day, "look": p.look, "facing": p.facing, "pos": [p.wpos.x, p.wpos.y]})
	main.blood(p.wpos, 6)
	_show_props()


func tick(delta: float) -> void:
	var h = main.hero
	var dead = null if h.dead or not Input.is_action_pressed("interact") else body_near(h.wpos)
	bury_t = bury_t + delta if dead != null else 0.0
	if bury_t >= BURY_LEN:
		_bury(dead)
	for p in people.duplicate():
		if p.state == "down":
			if not h.dead and h.riding == null and main.meds > 0 and near(h.wpos) == p and Input.is_action_pressed("interact"):
				p.help_t += delta  # the clock stops while he helps
				if p.help_t >= HELP_LEN:
					main.meds -= 1
					p.hp = HEAL
					p.state = "home"
					main.sfx("reload", p.wpos, -4.0)
					main.show_msg("%s is back on their feet." % p.who)
			else:
				p.help_t = 0.0
				p.down_t -= delta
				if p.down_t <= 0.0:
					die(p, "%s is dead. Hold %s next to them to bury them." % [p.who, main.by_device("Bury", "A", "E")])
					continue
		elif p.job == "scavenger" and not p.guest and not main.is_night:
			if p.state == "home" and p.trip != main.day and main.phase_t >= LEAVE_AT and main.phase_t < main.DAY_LEN / 2.0:
				p.state = "leave"
				p.trip = main.day
				p.leave_t = 15.0
			elif p.state == "out" and main.phase_t >= main.DAY_LEN - BACK_BEFORE:
				come_back(p, randf())
				continue
		p.tick(delta)


func went_down(p) -> void:
	p.state = "down"
	p.down_t = DOWN_LEN
	p.help_t = 0.0
	forget(p)
	main.show_msg("%s is down! %d seconds: hold %s next to them. It takes one meds." % [p.who, int(DOWN_LEN), main.by_device("Help", "A", "E")])
	main.sfx("hit", p.wpos, 2.0, 0.7)


func come_back(p, roll: float) -> void:
	if roll < LOST:
		die(p, "%s never came back." % p.who, false)
		return
	p.state = "home"
	p.wpos = main.BASE_OFS + Vector2(150, 385)
	p.path = PackedVector2Array()
	var got := {"ammo": randi_range(4, 8) if randf() < 0.6 else 0, "scrap": randi_range(10, 20), "meds": 1 if randf() < 0.25 else 0, "shells": 0, "shotgun": false}
	var at: Vector2 = main.BASE_OFS + SACK
	var pile = null
	for l in main.drops:
		if l.pos == at:
			pile = l
	if pile == null:
		main._add_drop(at, got, -1)
	else:
		for k in ["ammo", "scrap", "meds"]:
			pile.items[k] += got[k]
	if roll < LOST + HURT:
		p.hp = maxf(10.0, p.hp - 30.0)
	main.show_msg("%s is back%s. The sack is by the beds." % [p.who, ", hurt" if roll < LOST + HURT else ""])


# without a body (lost in town) a cross goes up by itself
func die(p, msg: String, body := true) -> void:
	forget(p)
	people.erase(p)
	_free(p)
	if body:
		leave_body(p)
	else:
		graves.append({"name": p.who, "day": main.day})
		_show_props()
	main.show_msg(msg)
	# for good: taken out of the last save too, and nothing else in it changes
	var d = main.save_info
	if d is Dictionary and d.has("folk"):
		var left: Array = d.folk.people.filter(func(o): return o.name != p.who)
		if left.size() < d.folk.people.size():
			d.folk.people = left
			if body:
				d.folk["bodies"] = d.folk.get("bodies", []) + [bodies[-1].duplicate(true)]
			else:
				d.folk.graves.append(graves[-1].duplicate())
			main._write_save(d)


func _free(p) -> void:
	p.ghost.queue_free()
	p.queue_free()


func dusk() -> void:
	for p in people.duplicate():
		if p.state == "out":
			come_back(p, randf())
		elif p.state == "leave":
			p.state = "home"


func dawn() -> void:
	for p in people.duplicate():
		if p.guest:
			forget(p)
			people.erase(p)
			_free(p)
		elif p.state == "home":
			p.hp = minf(p.max_hp, p.hp + HEAL)
			if p.job == "mechanic":
				main.core_hp = minf(main.CORE_MAX, main.core_hp + REPAIR)
				main.mend(MEND)


func grave_spot(i: int) -> Vector2:
	if graves[i].has("pos"):
		return _at(graves[i])
	return main.BASE_OFS + Vector2(40 + 12 * ((i / 6) % 2), 420 + 17 * (i % 6))  # along the west wall; past twelve they share


func grave_near(p: Vector2):
	for i in graves.size():
		if grave_spot(i).distance_to(p) < 10.0:
			return graves[i]
	return null


func _show_props() -> void:
	for s in props:
		s.queue_free()
	props.clear()
	for b in bodies:
		var id := "folk%d" % b.look
		var s := Sprite2D.new()
		s.texture = main.tex("res://assets/chars/%s_crawl.png" % id)
		s.hframes = int(main.char_meta.chars[id].crawl)
		s.vframes = 8
		s.frame = int(b.facing) * s.hframes
		s.offset = Vector2(main.char_meta.cell[0] / 2.0 - main.char_meta.anchor[0], main.char_meta.cell[1] / 2.0 - main.char_meta.anchor[1])
		s.position = main.iso(_at(b))
		s.modulate = Color(0.72, 0.68, 0.7)
		main.world_node.add_child(s)
		props.append(s)
	var at: Array = range(beds).map(func(i): return ["bed", main.BASE_OFS + BEDS[i]]) + range(graves.size()).map(func(i): return ["grave", grave_spot(i)])
	for a in at:
		var s: Sprite2D = main._build_sprite(a[0], a[1])
		if a[0] == "bed":  # low: people stand in front of it, never behind
			s.position.y -= 8.0
			s.offset.y += 8.0
		s.light_mask = 2
		main.world_node.add_child(s)
		var sh: Sprite2D = main._build_sprite(a[0], a[1], "_sh")
		main.shadow_node.add_child(sh)
		props.append_array([s, sh])


func add_bed() -> void:
	beds += 1
	_show_props()


func to_dict() -> Dictionary:
	return {"beds": beds, "graves": graves.duplicate(true), "bodies": bodies.duplicate(true), "people": residents().map(func(p): return {"name": p.who, "look": p.look, "job": p.job, "hp": p.hp,
		"trip": p.trip, "out": p.state in ["out", "leave"], "down": p.down_t if p.state == "down" else 0.0})}


# morning: the run is picked up at 6:00, so everyone is home and on their feet
func from_dict(d: Dictionary, morning: bool) -> void:
	for p in people:
		forget(p)
		_free(p)
	people.clear()
	beds = int(d.get("beds", 1))
	bodies = d.get("bodies", []).map(func(b): return {"name": str(b.name), "day": int(b.day), "look": int(b.look), "facing": int(b.facing), "pos": b.pos})
	graves = d.get("graves", []).map(func(g): return {"name": str(g.name), "day": int(g.day)}.merged({"pos": g.pos} if g.has("pos") else {}))
	for o in d.get("people", []):
		var p = newcomer()
		p.who = str(o.name)
		p.look = int(o.look)
		p.wear("folk%d" % p.look)
		p.job = str(o.job)
		p.hp = float(o.hp)
		p.trip = int(o.trip)
		p.state = "home"
		if o.out:
			p.state = "home" if morning else "out"
			p.trip = 0 if morning else p.trip
		elif o.down > 0.0:
			p.state = "home" if morning else "down"
			p.hp = HEAL if morning else 0.0
			p.down_t = float(o.down)
		people.append(p)
	for p in people:
		p.wpos = post(p)
		p.visible = p.state != "out"
		p.sync()
	_show_props()
