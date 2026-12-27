extends "res://scripts/actor.gd"
# Rook: LMB walk to point, WASD move, Shift run, RMB attack with equipped weapon, F bat, R reload, E search, H heal.

const MAG := 12
const FIRE_CD := 0.22
const RANGE := 210.0
const BULLET_DMG := 20.0
const MELEE_DMG := 35.0
const HAND_Y := Vector2(0, -12)
const HAND_REACH := 2.0

var ammo := MAG  # rounds of the loaded gun (`gun`); the other gun's rounds wait in `stash`
var reserve := 36
var mag := MAG
var gun := "pistol"
var stash := {"pistol": [MAG, 36], "shotgun": [0, 0]}
var has_shotgun := false
const SG_MAG := 6
var fire_cd := 0.0
var action := ""  # "", "reload", "melee"
var action_t := 0.0
var melee_hit := false
var aim := Vector2(1, 1).normalized()
var search_t := 0.0
var hurt_t := 0.0
var armor := 0.0  # what his armor can still take (main.armor_max() when whole)
var heal_cd := 0.0  # wait before the next automatic med
var flash: PointLight2D
var light_on := false  # starts off: the beam gives Rook away, so switching it on is the player's call
var weapon := "pistol"  # "pistol" | "shotgun" | "bat"
var goto_path := PackedVector2Array()
var stance := 0  # 0 standing, 1 crouched, 2 crawling (prone)
var low_before_run := false
var stance_hold := 0.0  # how long L3 has been held: a long hold goes prone
const STANCE_SPEED := [40.0, 24.0, 12.0]
const STANCE_HAND_Y := [-12.0, -8.0, -3.0]


func init() -> void:
	radius = 4.0
	hp = 100.0
	max_hp = 100.0
	setup_sprite("hero")
	flash = PointLight2D.new()
	flash.texture = main.cone_tex()
	flash.texture_scale = 1.5 * main.WS
	flash.offset = Vector2(64, 0) * flash.texture_scale  # the offset isn't scaled with the texture: keep the cone's tip on the light's position
	flash.color = Color(1, 0.95, 0.82)
	flash.position = Vector2(0, -4)
	flash.shadow_enabled = true
	flash.shadow_filter = Light2D.SHADOW_FILTER_PCF5
	flash.range_item_cull_mask = 3
	flash.shadow_item_cull_mask = 1
	add_child(flash)
	sync()


func tick(delta: float) -> void:
	if dead:
		return
	wear(main.hero_look())
	hurt_t -= delta
	fire_cd -= delta
	heal_cd -= delta
	if main.auto_heal > 0 and heal_cd <= 0.0 and hp * 10.0 <= max_hp * main.auto_heal and main.meds > 0 and not main.meds_wanted():
		heal_cd = 1.0
		main._use_meds()
		main.show_msg("Auto heal: used a med, %d left." % main.meds)
	spr.modulate = Color(1, 0.45, 0.45) if hurt_t > 0.15 else Color.WHITE

	var ctl: Dictionary = main.demo_input() if main.demo else _player_input()
	var mv: Vector2 = ctl.move
	# bikes: interact gets on (when there's no loot right here) and off again
	if not main.demo and Input.is_action_just_pressed("interact"):
		if riding != null:
			main.dismount()
		elif main.loot_near(wpos) == null and main.try_use(wpos):
			pass  # went through a door, found a survivor, or talks to or helps somebody at the base
		elif main.loot_near(wpos) == null and main.bike_near(wpos) != null:
			main.mount(main.bike_near(wpos))
		elif main.loot_near(wpos) == null and main.bench_near(wpos):
			main.open_panel("bench")
			return
	if riding != null:
		_ride(mv, delta)
		return
	var aiming: bool = ctl.fire and weapon != "bat" and not main.place_mode
	# stance: running stands Rook up; fighting from prone brings him up to a crouch
	if ctl.get("crouch", false):
		stance = 0 if stance == 1 else 1
	if ctl.get("crawl", false):
		stance = 0 if stance == 2 else 2
	if ctl.run and mv != Vector2.ZERO:
		if stance != 0:
			low_before_run = true  # ran from a crouch or a crawl: drop back to a crouch on stopping
		stance = 0
	elif low_before_run:
		low_before_run = false
		stance = 1
	if stance == 2 and (ctl.fire or ctl.melee or ctl.reload):
		stance = 1
	var running: bool = ctl.run and mv != Vector2.ZERO and not aiming and action == ""
	var to_aim: Vector2 = ctl.aim - wpos
	if to_aim.length() > 2.0:
		aim = to_aim.normalized()

	if action == "reload" and ctl.melee:
		action = ""  # a swing breaks off the reload; it starts over after
	if action != "":
		action_t += delta
		if action == "reload":
			_reload_sounds()
		if action == "reload" and action_t >= 1.2:
			var n := mini(mag - ammo, reserve)
			ammo += n
			reserve -= n
			action = ""
		elif action == "melee":
			if action_t >= 0.2 and not melee_hit:
				melee_hit = true
				main.melee(wpos, aim, 22.0, MELEE_DMG)
			if action_t >= 0.55:
				action = ""
	elif ctl.reload and weapon != "bat" and ammo < mag and reserve > 0:
		_start_reload()
	elif ctl.melee:
		_start("melee")
		melee_hit = false
		main.sfx("swing", wpos, -6.0)
		main.noise(wpos, 35.0)
	elif ammo == 0 and reserve > 0 and weapon != "bat" and fire_cd <= 0.0 and stance < 2 and not running:
		_start_reload()  # empty: reloads by itself, but not while he crawls or runs (it would slow him down)
	elif aiming and fire_cd <= 0.0:
		if ammo > 0:
			_shoot()
		else:
			fire_cd = 0.35
			main.sfx("dry", wpos, -6.0)

	# walking is silent; running feet slap the ground: you hear each step and zombies close by hear it too
	step_noise -= delta
	step_snd -= delta
	if running and step_snd <= 0.0:
		step_snd = 0.27
		main.sfx("step%d" % randi_range(1, 2), wpos, -14.0, randf_range(0.9, 1.1))
	if running and step_noise <= 0.0:
		step_noise = 0.5
		main.noise(wpos, 110.0)  # running is loud: zombies this close hear it and give chase
	var speed: float = 62.0 if running else (minf(26.0, STANCE_SPEED[stance] * 0.75) if aiming or action != "" else STANCE_SPEED[stance])
	if mv != Vector2.ZERO:
		move(mv * speed * delta)

	if aiming or action == "melee" or (main.lock_target != null and is_instance_valid(main.lock_target) and not running):
		facing = facing_from(aim)
	elif mv != Vector2.ZERO:
		facing = facing_from(mv)

	var c := "crouch_" if stance == 1 else ""

	if action == "reload":
		play(c + "reload", 5.0, false)
	elif action == "melee":
		play("melee", 11.0, false)
	elif aiming:
		if fire_cd > 0.0 and anim == c + "shoot":
			play(c + "shoot", 22.0, false)
		else:
			play(c + "aim", 14.0, false)
	elif stance == 2:
		play("crawl", 0.0, true, 1.5 if mv != Vector2.ZERO else 1e9)  # holds still when not moving
	elif mv != Vector2.ZERO:
		if running:
			play("run", 0.0, true, 4.0)
		elif stance == 1:
			play("crouch_walk", 0.0, true, 2.5)
		else:
			play("walk", 0.0, true, 3.0)
	else:
		play("crouch" if stance == 1 else "idle", 6.0)
	update_anim(delta)

	# search loot
	var spot = main.loot_near(wpos)
	if ctl.interact and spot != null and not main.place_mode:
		# rummaging makes noise every half second while searching, as loud as the spot is
		if int(search_t / 0.5) != int((search_t + delta) / 0.5) or search_t == 0.0:
			main.loot_rummage(spot)
		search_t += delta
		if search_t >= 1.5:
			search_t = 0.0
			main.open_loot(spot)
	else:
		search_t = 0.0

	if ctl.heal:
		main._use_meds()

	_aim_flash(delta)
	sync()


# riding: fast and fairly quiet (the chain rattles a little), but no fighting, searching or crouching
var riding = null  # the bike Dictionary Rook is on, or null
const BIKE_SPEED := 80.0  # about 36 km/h at 8 units a metre; Rook sprints at 62


func _ride(mv: Vector2, delta: float) -> void:
	stance = 0
	low_before_run = false
	search_t = 0.0
	action = ""
	step_noise -= delta
	if mv != Vector2.ZERO:
		move(mv * BIKE_SPEED * delta)
		facing = facing_from(mv)
		play("ride", 0.0, true, 5.0)
		if step_noise <= 0.0:
			step_noise = 0.5
			main.noise(wpos, 30.0)
	else:
		play("ride_idle", 2.0)
	update_anim(delta)
	_aim_flash(delta)
	sync()


func _aim_flash(delta: float) -> void:
	# flashlight points where Rook faces (8 directions), turning smoothly; the cursor doesn't steer it
	var face_dir := Vector2.from_angle(PI / 4 + facing * PI / 4)
	flash.rotation = lerp_angle(flash.rotation, main.iso(face_dir).angle(), minf(1.0, delta * 12.0))
	# the beam starts at Rook's hand: chest height, a little out in front of the body
	flash.position = Vector2(0, STANCE_HAND_Y[stance] - sort_dy) + Vector2.from_angle(flash.rotation) * HAND_REACH


func equip(w: String) -> void:
	weapon = w
	if w != "bat" and w != gun:
		stash[gun] = [ammo, reserve]
		ammo = stash[w][0]
		reserve = stash[w][1]
		gun = w
		mag = MAG if w == "pistol" else SG_MAG
		fire_cd = 0.3


func ammo_of(g: String) -> Array:
	return [ammo, reserve] if g == gun else stash[g]


func add_reserve(g: String, n: int) -> void:
	if g == gun:
		reserve += n
	else:
		stash[g][1] += n


func _start(a: String) -> void:
	action = a
	action_t = 0.0
	anim = ""  # force restart even if same animation


func _shoot() -> void:
	if weapon == "shotgun":
		_shotgun()
		return
	ammo -= 1
	fire_cd = FIRE_CD
	var c := "crouch_" if stance == 1 else ""
	if anim == c + "shoot":
		restart_anim()
	play(c + "shoot", 22.0, false)
	var dir := aim.rotated(randf_range(-0.04, 0.04))
	var hit: Dictionary = main.raycast_zombie(wpos, dir, RANGE)
	var end: Vector2 = wpos + dir * (RANGE if hit.is_empty() else float(hit.t))
	main.add_tracer(wpos, end)
	main.sfx("shot", wpos, -3.0)
	if hit.has("z"):
		hit.z.damage(BULLET_DMG * hit.z.t.bullet, dir, "pistol")
	main.noise(wpos, 130.0, true)


func walk_to(p: Vector2) -> void:
	goto_path = main.find_path(wpos, p)
	if goto_path.is_empty():
		goto_path = PackedVector2Array([p])  # no route from here (hugging a wall): walk straight
	elif goto_path[-1].distance_to(p) < 8.0:
		goto_path[-1] = p  # (farther off, p is somewhere he can't stand, like inside a building: stop beside it)
	# the grid only knows 8 directions: cut its corners into straight lines wherever the way is clear
	var out := PackedVector2Array()
	var from := wpos
	var direct: bool = main.straight_clear(from, goto_path[-1])
	for i in goto_path.size() - 1:
		if direct:
			break
		if not main.straight_clear(from, goto_path[i + 1]):
			from = goto_path[i]
			out.append(from)
			direct = main.straight_clear(from, goto_path[-1])
	out.append(goto_path[-1])
	goto_path = out


func _shotgun() -> void:
	# 7 pellets in a wide cone: devastating up close, useless far away, and loud
	ammo -= 1
	fire_cd = 0.85
	var c := "crouch_" if stance == 1 else ""
	if anim == c + "shoot":
		restart_anim()
	play(c + "shoot", 14.0, false)
	for i in 7:
		var dir := aim.rotated(randf_range(-0.26, 0.26))
		var hit: Dictionary = main.raycast_zombie(wpos, dir, 120.0)
		main.add_tracer(wpos, wpos + dir * (120.0 if hit.is_empty() else float(hit.t)))
		if hit.has("z"):
			hit.z.damage(16.0 * hit.z.t.bullet, dir, "shotgun")
	main.sfx("shotgun", wpos, 0.0)
	main.noise(wpos, 220.0, true)


func _aim_point(mv := Vector2.ZERO) -> Vector2:
	if main.lock_target != null and is_instance_valid(main.lock_target):
		return main.lock_target.wpos  # selected: lock onto the nearest zombie
	if not main.pad_active:
		return main.mouse_world()
	if not main.xhair_parked():
		# crosshair out: aim at it, snapping to a zombie right under it
		var z = main._nearest_zombie(main.xhair_world(), 18.0)
		return z.wpos if z != null else main.xhair_world()
	# parked: shoot the way he's walking, or where he already faces when standing still
	var d := mv.normalized() if mv != Vector2.ZERO else Vector2.from_angle(PI / 4 + facing * PI / 4)
	return wpos + d * 60.0


func _player_input() -> Dictionary:
	var v := Input.get_vector("left", "right", "up", "down")
	# two keys at once follow the roads, which run at 2:1 on screen, not 45 degrees; a stick points where it's pushed
	var mv: Vector2 = main.screen_dir_to_world(v if main.pad_active else Vector2(v.x, v.y * 0.5))
	if not goto_path.is_empty() and v.length() < 0.35:
		mv = Vector2.ZERO  # a worn stick resting off-centre mustn't cancel a walk (to a click, or to a build spot)
	if mv != Vector2.ZERO:
		goto_path.clear()
	elif not goto_path.is_empty():
		while not goto_path.is_empty() and wpos.distance_to(goto_path[0]) < 3.0:
			goto_path.remove_at(0)
		if not goto_path.is_empty():
			mv = (goto_path[0] - wpos).normalized()
	return {
		"move": mv,
		"aim": _aim_point(mv),
		"fire": Input.is_action_pressed("fire"),
		"run": Input.is_action_pressed("run"),
		"reload": Input.is_action_just_pressed("reload"),
		"melee": (Input.is_action_just_pressed("melee") and not main.melee_block) or (weapon == "bat" and Input.is_action_pressed("fire") and not main.place_mode),
		"interact": Input.is_action_pressed("interact"),
		"heal": Input.is_action_just_pressed("heal"),
		"crouch": Input.is_action_just_pressed("crouch") or _l3_tap(),
		"crawl": Input.is_action_just_pressed("crawl") or _l3_hold(),
	}


# controller L3: tap to crouch, hold to go prone
var _l3_fired := false
func _l3_tap() -> bool:
	if Input.is_action_pressed("stance_pad"):
		stance_hold += get_process_delta_time()
		return false
	var tap := Input.is_action_just_released("stance_pad") and not _l3_fired
	stance_hold = 0.0
	_l3_fired = false
	return tap


func _l3_hold() -> bool:
	if stance_hold >= 0.4 and not _l3_fired:
		_l3_fired = true
		return true
	return false


# true while the flashlight beam is actually on screen (switched on and dark enough to show)
func light_shown() -> bool:
	return flash.visible


var step_noise := 0.0
var step_snd := 0.0


func stealth() -> float:
	# how far zombies notice Rook, as a share of the normal distance
	return [1.0, 0.6, 0.35][stance]


func hurt(d: float) -> void:
	if dead:
		return
	d *= main.df("dmg")
	if armor > 0.0:  # armor takes the whole hit until it's torn up
		var a := minf(armor, d)
		armor -= a
		d -= a
		if armor <= 0.0:
			main.show_msg("Your %s is torn up. Patch it at the base generator." % ("riot armor" if main.riot else "vest"))
	hp -= d
	hurt_t = 0.3
	if riding != null:
		main.dismount()  # a hit knocks Rook off the bike
	# controller rumble: harder hits shake harder; a long heavy one if this hit kills Rook
	var k := clampf(d / 20.0, 0.3, 1.0)
	main.shake = maxf(main.shake, k)
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, k * 0.6, k, 0.6 if hp <= 0.0 else 0.18 + 0.12 * k)
	main.blood(wpos, 3)
	main.sfx("hurt", wpos, -4.0)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		spr.modulate = Color(0.6, 0.2, 0.2)
		spr.rotation = PI / 2
		main.end_game(main.player_name + " is down.")


# Pistol: one recorded-style mag swap. Shotgun: a click per shell pushed into the tube, then the pump.
var reload_cues: Array = []  # [time, sound], played as the reload reaches each time


func _start_reload() -> void:
	_start("reload")
	main.noise(wpos, 40.0)
	reload_cues.clear()
	if weapon == "shotgun":
		var shells := mini(mag - ammo, reserve)
		for i in shells:
			reload_cues.append([0.08 + i * 0.8 / shells, "shell_in"])
		reload_cues.append([0.95, "pump"])
	else:
		reload_cues.append([0.0, "reload"])


func _reload_sounds() -> void:
	while not reload_cues.is_empty() and action_t >= reload_cues[0][0]:
		main.sfx(reload_cues.pop_front()[1], wpos, -4.0)
