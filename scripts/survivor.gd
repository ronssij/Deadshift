extends "res://scripts/actor.gd"
# Somebody Rook can save. Crouches in the dark of a building until he finds them (E), then follows him,
# through the door and across town to the base. There they live and work (folk.gd). The dead hurt them like they hurt Rook.

const SPEED := 42.0
const RUN := 68.0
const KEEP := 12.0  # how close they stay behind Rook
const SHOT_DMG := 12.0
const SHOT_EVERY := 4.0
const SHOT_RANGE := 110.0

var state := "hiding"  # hiding | follow, then at the base: home | down | leave (a scavenger on the way out) | out
var who := ""
var look := 0  # which folk sheets
var job := "guard"
var guest := false  # no bed: gone at dawn
var trip := 0  # the day of the last scavenging trip
var down_t := 0.0  # seconds left to help them
var help_t := 0.0
var leave_t := 0.0
var shot_cd := 0.0
var path := PackedVector2Array()
var path_i := 0
var repath := 0.0
var hurt_cd := 0.0


func init() -> void:
	radius = 4.0
	hp = 60.0
	max_hp = 60.0
	setup_sprite("folk%d" % look)
	facing = randi() % 8
	play("crouch", 4.0)
	sync()


func hurt(d: float) -> void:
	if dead or state in ["down", "leave", "out"]:
		return
	hurt_cd = 1.0
	hp -= d * main.df("dmg")
	spr.modulate = Color(1, 0.45, 0.45)
	main.blood(wpos, 2)
	if hp > 0.0:
		return
	if state == "home":
		hp = 0.0
		main.folk.went_down(self)
	else:
		dead = true
		main.survivor_died()


# towards goal along the grid, stopping stop away; false once there
func _go(goal: Vector2, delta: float, stop: float) -> bool:
	var d := wpos.distance_to(goal)
	if d <= stop:
		return false
	repath -= delta
	if repath <= 0.0:
		repath = 0.4
		path = main.find_path(wpos, goal)
		path_i = 0
	while path_i < path.size() and wpos.distance_to(path[path_i]) < 4.0:
		path_i += 1
	var p := goal if path_i >= path.size() or d < 20.0 else path[path_i]
	var v := (p - wpos).normalized()
	var run := d > 40.0 and state == "follow"
	move(v * (RUN if run else SPEED) * delta)
	facing = facing_from(v)
	play("run" if run else "walk", 0.0, true, 4.0 if run else 3.0)
	return true


func tick(delta: float) -> void:
	if dead:
		return
	hurt_cd -= delta
	if hurt_cd < 0.7:
		spr.modulate = Color.WHITE
	match state:
		"hiding", "follow":
			for z in main.zombies:
				if not z.dead and z.wpos.distance_to(wpos) < z.radius + radius + 3.0 and hurt_cd <= 0.0:
					hurt(z.t.dmg)
					if dead:
						return
			if state == "hiding":
				play("crouch", 4.0)
			elif not _go(main.hero.wpos, delta, KEEP):
				play("idle", 6.0)
		"down":
			play("crawl", 0.0, true, 1e9)  # flat on the ground, not moving
		"out":
			return
		"leave":
			leave_t -= delta
			if not _go(main.BASE_OFS + main.folk.GATE, delta, 8.0) or leave_t <= 0.0:  # (barricades may shut the gate: they climb out)
				state = "out"
				main.show_msg("%s went out for supplies." % who)
				return
		"home":
			if not _guard(delta) and not _go(main.folk.post(self), delta, 5.0):
				play("idle", 6.0)
	update_anim(delta)
	sync()


# a guard with one of the dead in range at night stands and shoots
func _guard(delta: float) -> bool:
	shot_cd -= delta
	if job != "guard" or guest or not main.is_night:
		return false
	var z = main._nearest_zombie(wpos, SHOT_RANGE)
	if z == null:
		return false
	facing = facing_from(z.wpos - wpos)
	if shot_cd <= 0.0:
		shot_cd = SHOT_EVERY
		play("shoot", 22.0, false)
		main.add_tracer(wpos, z.wpos)
		main.sfx("shot", wpos, -10.0, 1.1)
		z.damage(SHOT_DMG * z.t.bullet, (z.wpos - wpos).normalized(), "guard")
	elif anim != "shoot" or anim_done():
		play("aim", 14.0, false)
	return true
