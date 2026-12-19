extends "res://scripts/actor.gd"
# Zombie: wanders by day, hunts the hero when close, marches on the base core at night.
# Paths on the A* grid; attacks barricades that stand in its way.

var kind := "walker"
var t: Dictionary
var state := "move"  # move, attack, hit, dead
var target = null  # null (wander), "hero", "core", or a barricade Dictionary
var path := PackedVector2Array()
var path_i := 0
var repath := 0.0
var think := 0.0
var atk_t := 0.0
var atk_cd := 0.0
var hit_done := false
var dead_t := 0.0
var frenzy := 0.0
var scream_cd := 0.0
var wander_to := Vector2.ZERO
var phase := 0.0
var spd_mult := 1.0
var voice := 1.0
var groan_cd := 0.0
var last_hit := -99.0


func init(k: String) -> void:
	kind = k
	t = main.ZT[k]
	hp = t.hp
	max_hp = hp
	radius = 5.5 if k == "bloater" else 4.0
	phase = randf() * 3.0
	voice = {"bloater": 0.7, "riot": 0.85, "runner": 1.2, "crawler": 0.9, "screamer": 1.35}.get(k, 1.0) * randf_range(0.9, 1.1)
	groan_cd = randf_range(1.0, 8.0)
	wander_to = wpos
	setup_sprite(k)
	sync()


func tick(delta: float) -> void:
	if state == "dead":
		dead_t += delta
		play("death", 9.0, false)
		if dead_t > 8.0:
			modulate.a = 1.0 - (dead_t - 8.0)
			if dead_t > 9.0:
				main.remove_zombie(self)
				return
		update_anim(delta)
		return

	atk_cd -= delta
	frenzy -= delta
	scream_cd -= delta
	think -= delta
	repath -= delta
	groan_cd -= delta
	if groan_cd <= 0.0:
		groan_cd = randf_range(3.0, 7.0) if main.is_night else randf_range(6.0, 12.0)
		if wpos.distance_to(main.hero.wpos) < 260.0:
			main.groan(wpos, voice)

	if state == "hit":
		atk_t += delta
		play("hit", 12.0, false)
		if atk_t >= 0.3:
			state = "move"
		update_anim(delta)
		sync()
		return

	if think <= 0.0:
		_choose_target()
		think = 0.4

	var goal := _goal()
	var d := wpos.distance_to(goal)
	var reach := radius + _target_radius() + 5.0

	if state == "attack":
		atk_t += delta
		play("attack", 10.0, false)
		if d > 1.0:
			facing = facing_from(goal - wpos)
		if atk_t >= 0.3 and not hit_done:
			hit_done = true
			if d <= reach + 4.0:
				_deal_damage()
		if atk_t >= 0.6:
			state = "move"
			atk_cd = 0.5
	elif target != null and d <= reach and atk_cd <= 0.0:
		_start_attack()
	else:
		var dir := _steer(goal)
		var spd: float = t.speed * spd_mult * (1.35 if frenzy > 0.0 else 1.0)
		if kind == "runner" and fmod(main.time + phase, 3.0) > 2.0:
			spd *= 0.3
		var moving := dir != Vector2.ZERO and (target != null or d > 6.0)
		if moving:
			move(dir * spd * delta)
			facing = facing_from(dir)
			if kind == "runner" and spd > 20.0:
				play("run", 0.0, true, 4.0)
			else:
				play("walk", 0.0, true, 2.5)
			var b = main.barricade_blocking(wpos, radius, dir)
			if b != null:
				target = b
				think = 2.0
				_start_attack()
		else:
			play("idle", 6.0)

	if kind == "screamer" and target is String and target == "hero" and scream_cd <= 0.0 and d < 100.0:
		scream_cd = 9.0
		main.scream(wpos)
		_start_attack()
		hit_done = true

	update_anim(delta)
	sync()


func _start_attack() -> void:
	state = "attack"
	atk_t = 0.0
	hit_done = false
	if kind != "screamer" or target is not String:
		main.sfx("attack", wpos, -7.0, voice)
	play("attack", 10.0, false)
	restart_anim()


func _choose_target() -> void:
	var h = main.hero
	var aggro := 400.0 if frenzy > 0.0 else (170.0 if main.is_night else 80.0)
	if frenzy <= 0.0:
		aggro *= h.stealth()  # crouching and crawling keep Rook unseen from further away
	if not h.dead and wpos.distance_to(h.wpos) < aggro:
		target = "hero"
	elif target is Dictionary and main.barricades.has(target):
		pass
	elif main.is_night:
		target = "core"
	else:
		target = null
		if wpos.distance_to(wander_to) < 8.0 or randf() < 0.05:
			wander_to = main.random_open_point(wpos, 70.0)


func _goal() -> Vector2:
	if target is String:
		return main.hero.wpos if target == "hero" else main.CORE
	if target is Dictionary:
		var r: Rect2 = target.rect
		return Vector2(clampf(wpos.x, r.position.x, r.end.x), clampf(wpos.y, r.position.y, r.end.y))
	return wander_to


func _target_radius() -> float:
	if target is String:
		return 4.0 if target == "hero" else 12.0
	return 0.0


func _deal_damage() -> void:
	if target is String:
		if target == "hero":
			main.hero.hurt(t.dmg)
		else:
			main.damage_core(t.dmg)
	elif target is Dictionary:
		main.damage_barricade(target, t.dmg * 1.5)


func _steer(goal: Vector2) -> Vector2:
	if repath <= 0.0:
		repath = 0.6 + randf() * 0.4
		path = main.find_path(wpos, goal)
		path_i = 0
	while path_i < path.size() and wpos.distance_to(path[path_i]) < 5.0:
		path_i += 1
	var p := goal if path_i >= path.size() or wpos.distance_to(goal) < 14.0 else path[path_i]
	var v := p - wpos
	return v.normalized() if v.length() > 0.5 else Vector2.ZERO


func damage(amount: float, dir: Vector2) -> void:
	if state == "dead":
		return
	hp -= amount
	last_hit = main.time
	main.blood(wpos, 2)
	if hp <= 0.0:
		state = "dead"
		dead = true
		anim = ""
		main.on_zombie_died(self)
		return
	move(dir * 2.5)
	target = "hero"
	think = 1.5
	if kind != "riot" or amount > 30.0:
		state = "hit"
		atk_t = 0.0
		anim = ""


func facing_from(v: Vector2) -> int:
	var f := super(v)
	if kind == "crawler" and f % 4 == 0:
		# head-on (S) and away (N) crawler frames foreshorten into what looks like a short standing
		# zombie; use the nearest diagonal so it always reads as crawling
		var a := (v.angle() - PI / 4) / (PI / 4)
		f = posmod(f + (1 if a >= roundf(a) else -1), 8)
	return f
