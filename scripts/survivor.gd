extends "res://scripts/actor.gd"
# A survivor hiding in a building. Crouches in the dark until Rook finds them (E), then follows him,
# through the door and across town to the base. The dead hurt them like they hurt Rook.

const SPEED := 42.0
const RUN := 68.0
const KEEP := 12.0  # how close they stay behind Rook

var state := "hiding"  # hiding | follow | home
var path := PackedVector2Array()
var path_i := 0
var repath := 0.0
var hurt_cd := 0.0


func init() -> void:
	radius = 4.0
	hp = 60.0
	max_hp = 60.0
	setup_sprite("hero")
	# same build as Rook, other clothes: swap the colour channels of anything saturated
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ vec4 c = texture(TEXTURE, UV); float mx = max(c.r, max(c.g, c.b)); float mn = min(c.r, min(c.g, c.b));\n if (mx - mn > 0.12) { c.rgb = c.gbr * 0.9; } COLOR = c * COLOR; }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	spr.material = mat
	facing = randi() % 8
	play("crouch", 4.0)
	sync()


func tick(delta: float) -> void:
	if dead:
		return
	hurt_cd -= delta
	if state != "home":
		for z in main.zombies:
			if not z.dead and z.wpos.distance_to(wpos) < z.radius + radius + 3.0 and hurt_cd <= 0.0:
				hurt_cd = 1.0
				hp -= z.t.dmg
				spr.modulate = Color(1, 0.45, 0.45)
				main.blood(wpos, 2)
		if hurt_cd < 0.7:
			spr.modulate = Color.WHITE
		if hp <= 0.0:
			dead = true
			main.survivor_died()
			return
	var goal: Vector2 = main.hero.wpos
	var d := wpos.distance_to(goal)
	if state == "follow" and d > KEEP:
		repath -= delta
		if repath <= 0.0:
			repath = 0.4
			path = main.find_path(wpos, goal)
			path_i = 0
		while path_i < path.size() and wpos.distance_to(path[path_i]) < 4.0:
			path_i += 1
		var p := goal if path_i >= path.size() or d < 20.0 else path[path_i]
		var v := (p - wpos).normalized()
		var spd := RUN if d > 40.0 else SPEED
		move(v * spd * delta)
		facing = facing_from(v)
		play("run" if spd == RUN else "walk", 0.0, true, 4.0 if spd == RUN else 3.0)
	elif state == "hiding":
		play("crouch", 4.0)
	else:
		play("idle", 6.0)
	update_anim(delta)
	sync()
