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
var flash: PointLight2D
var light_on := true
var weapon := "pistol"  # "pistol" | "shotgun" | "bat"
var goto_path := PackedVector2Array()
var stance := 0  # 0 standing, 1 crouched, 2 crawling (prone)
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
	flash.texture_scale = 1.5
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
	hurt_t -= delta
	fire_cd -= delta
	spr.modulate = Color(1, 0.45, 0.45) if hurt_t > 0.15 else Color.WHITE

	var ctl: Dictionary = main.demo_input() if main.demo else _player_input()
	var mv: Vector2 = ctl.move
	var aiming: bool = ctl.fire and weapon != "bat" and not main.place_mode
	# stance: running stands Rook up; fighting from prone brings him up to a crouch
	if ctl.get("crouch", false):
		stance = 0 if stance == 1 else 1
	if ctl.get("crawl", false):
		stance = 0 if stance == 2 else 2
	if ctl.run and mv != Vector2.ZERO:
		stance = 0
	if stance == 2 and (ctl.fire or ctl.melee or ctl.reload):
		stance = 1
	var running: bool = ctl.run and mv != Vector2.ZERO and not aiming and action == ""
	var to_aim: Vector2 = ctl.aim - wpos
	if to_aim.length() > 2.0:
		aim = to_aim.normalized()

	if action != "":
		action_t += delta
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
		_start("reload")
		main.sfx("reload", wpos, -4.0)
	elif ctl.melee:
		_start("melee")
		melee_hit = false
		main.sfx("swing", wpos, -6.0)
	elif aiming and fire_cd <= 0.0:
		if ammo > 0:
			_shoot()
		elif reserve > 0:
			_start("reload")
			main.sfx("reload", wpos, -4.0)
		else:
			fire_cd = 0.35
			main.sfx("dry", wpos, -6.0)

	var speed: float = 62.0 if running else (minf(26.0, STANCE_SPEED[stance] * 0.75) if aiming or action != "" else STANCE_SPEED[stance])
	if mv != Vector2.ZERO:
		move(mv * speed * delta)

	if aiming or action == "melee" or (main.lock_target != null and is_instance_valid(main.lock_target) and not running):
		facing = facing_from(aim)
	elif mv != Vector2.ZERO:
		facing = facing_from(mv)
	if stance == 2 and facing % 4 == 0:
		facing = posmod(facing + 1, 8)  # head-on prone frames foreshorten into a blob: use the diagonal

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
	if ctl.interact and spot != null:
		search_t += delta
		if search_t >= 1.5:
			search_t = 0.0
			main.collect(spot)
	else:
		search_t = 0.0

	if ctl.heal and main.meds > 0 and hp < max_hp:
		main.meds -= 1
		hp = minf(max_hp, hp + 40.0)

	# flashlight points where Rook faces (8 directions), turning smoothly; the cursor doesn't steer it
	var face_dir := Vector2.from_angle(PI / 4 + facing * PI / 4)
	flash.rotation = lerp_angle(flash.rotation, main.iso(face_dir).angle(), minf(1.0, delta * 12.0))
	# the beam starts at Rook's hand: chest height, a little out in front of the body
	flash.position = Vector2(0, STANCE_HAND_Y[stance]) + Vector2.from_angle(flash.rotation) * HAND_REACH
	sync()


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
	if not hit.is_empty():
		hit.z.damage(BULLET_DMG * hit.z.t.bullet, dir)
	main.noise(wpos, 130.0)


func walk_to(p: Vector2) -> void:
	goto_path = main.find_path(wpos, p)
	if goto_path.is_empty():
		goto_path = PackedVector2Array([p])  # no route from here (hugging a wall): walk straight
	else:
		goto_path[goto_path.size() - 1] = p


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
		if not hit.is_empty():
			hit.z.damage(16.0 * hit.z.t.bullet, dir)
	main.sfx("shotgun", wpos, 0.0)
	main.noise(wpos, 220.0)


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
	var mv: Vector2 = main.screen_dir_to_world(v)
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
		"melee": Input.is_action_just_pressed("melee") or (weapon == "bat" and Input.is_action_pressed("fire") and not main.place_mode),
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


func stealth() -> float:
	# how far zombies notice Rook, as a share of the normal distance
	return [1.0, 0.6, 0.35][stance]


func hurt(d: float) -> void:
	if dead:
		return
	hp -= d
	hurt_t = 0.3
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
		main.end_game("Rook is down.")
