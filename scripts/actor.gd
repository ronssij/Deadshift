extends Node2D
# Shared sprite-sheet animation and movement for the hero and zombies.
# Sheets: one PNG per animation, 8 rows (directions S,SW,W,NW,N,NE,E,SE), one column per frame.

var main
var wpos := Vector2.ZERO  # position in world units (top-down), drawn isometric
var radius := 4.0
var hp := 100.0
var max_hp := 100.0
var facing := 0
var dead := false
var dist := 0.0
var anim := ""
var anim_t := 0.0
var anim_fps := 8.0
var anim_loop := true
var anim_step := 0.0
var sheet_id := ""  # whose sheets these are
var sheets := {}
var counts := {}
var spr: Sprite2D
var ghost: Sprite2D  # flat-colour copy drawn above the world when a prop hides us


func setup_sprite(id: String) -> void:
	spr = Sprite2D.new()
	add_child(spr)
	var m: Dictionary = main.char_meta
	_load_sheets(id)
	spr.offset = Vector2(m.cell[0] / 2.0 - m.anchor[0], m.cell[1] / 2.0 - m.anchor[1])
	ghost = Sprite2D.new()
	ghost.offset = spr.offset
	ghost.visible = false
	ghost.material = main.ghost_material(id == "hero")
	main.ghost_layer.add_child(ghost)
	play("idle", 6)


func _load_sheets(id: String) -> void:
	sheet_id = id
	for a in main.char_meta.chars[id]:
		sheets[a] = main.tex("res://assets/chars/%s_%s.png" % [id, a])
		counts[a] = int(main.char_meta.chars[id][a])


# the same body in other clothes: same animations and frames, other pictures
func wear(id: String) -> void:
	if id == sheet_id:
		return
	_load_sheets(id)
	spr.texture = sheets[anim]
	ghost.texture = spr.texture


func play(a: String, fps := 8.0, loop := true, step := 0.0) -> void:
	anim_fps = fps
	anim_loop = loop
	anim_step = step
	if a == anim:
		return
	anim = a
	anim_t = 0.0
	spr.frame = 0
	spr.texture = sheets[a]
	spr.hframes = counts[a]
	spr.vframes = 8
	ghost.frame = 0
	ghost.texture = spr.texture
	ghost.hframes = spr.hframes
	ghost.vframes = 8


func restart_anim() -> void:
	anim_t = 0.0


func anim_done() -> bool:
	return anim_t * anim_fps >= counts[anim]


func update_anim(delta: float) -> void:
	anim_t += delta
	var n: int = counts[anim]
	var f: int
	if anim_step > 0.0:
		f = int(dist / anim_step) % n
	else:
		f = int(anim_t * anim_fps)
		f = f % n if anim_loop else mini(f, n - 1)
	spr.frame = facing * n + f
	ghost.frame = spr.frame


func facing_from(v: Vector2) -> int:
	return posmod(roundi((v.angle() - PI / 4) / (PI / 4)), 8)


func move(v: Vector2) -> void:
	var old := wpos
	wpos = main.push_out(wpos + v, radius)
	dist += wpos.distance_to(old)


var sort_dy := 0.0  # draw-order nudge past long walls and fences; the sprite is moved back by the same amount


func sync() -> void:
	var p: Vector2 = main.iso(wpos)
	sort_dy = main.sort_y(wpos) - p.y
	position = p + Vector2(0, sort_dy)
	spr.position.y = -sort_dy
	if ghost:
		ghost.position = p
