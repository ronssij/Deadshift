extends SceneTree
# The update alert: godot --headless --path . -s res://tests/smoke_updates.gd
# Never goes online. Puts the profile back as it was.

const U := preload("res://scripts/updates.gd")
const PROFILE := "user://profile.cfg"

var fails := 0


func check(ok: bool, name: String, info := "") -> void:
	print("PASS " + name if ok else "FAIL %s %s" % [name, info])
	if not ok:
		fails += 1


func _init() -> void:
	# the reply against this build's number
	check(U.newer('{"tag_name": "v1-1798176483"}', 1798091663), "newer_release")
	check(U.newer('{"tag_name": "v2-1798176483"}', 1798091663), "newer_release_next_version")
	check(not U.newer('{"tag_name": "v1-1798176483"}', 1798176483), "same_build")
	check(not U.newer('{"tag_name": "v1-1798091663"}', 1798176483), "older_release")
	check(not U.newer('{"tag_name": "v1-1798176483"}', 0), "project_run_has_no_number")
	for bad in ["", "not json", "[]", "{}", '{"tag_name": null}', '{"tag_name": 5}', '{"tag_name": "v3"}', '{"tag_name": "v1-beta"}', '{"message": "rate limit"}']:
		check(not U.newer(bad, 1), "bad_reply " + bad)
	check(U.this_build() == 0, "no_number_in_project")

	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_intro_done", true)
	var m = load("res://scripts/main.gd").new()
	root.add_child(m)
	for i in 5:
		await process_frame
	check(m.home, "on_home_page")
	check(not "update" in m._home_items(), "no_notice_without_update")

	# a reply lands: the notice joins the list without moving what is picked
	m.update_check = true
	m.home_sel = 1
	m._update_reply(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"tag_name": "v1-99"}'.to_utf8_buffer(), 50)
	check(m._home_items()[-1] == "update" and m._home_items()[1] == "slot2", "notice_shows", str(m._home_items()))
	m.hud.ctl.queue_redraw()
	await process_frame
	await process_frame
	check(m.home_rows.any(func(r): return r[1] == "update"), "notice_can_be_clicked")
	m.home_new = 1
	check(not "update" in m._home_items(), "not_over_difficulty")
	m.home_new = 0

	# failures say nothing
	m.update_new = false
	m._update_reply(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray(), 50)
	m._update_reply(HTTPRequest.RESULT_SUCCESS, 403, PackedStringArray(), '{"tag_name": "v1-99"}'.to_utf8_buffer(), 50)
	check(not m.update_new, "failure_is_silent")

	# the switch hides it and is kept, also when the name changes afterwards
	m.update_new = true
	m._set_update_check(false)
	check(not "update" in m._home_items(), "switched_off_hides_it")
	m._set_music(3, true)
	m._finish_name()
	m.update_check = true
	m.music_level = 7
	m._load_profile()
	check(not m.update_check, "switch_is_kept")
	check(m.music_level == 3, "name_keeps_other_settings", str(m.music_level))

	if had:
		var f := FileAccess.open(PROFILE, FileAccess.WRITE)
		f.store_buffer(was)
		f.close()
	else:
		DirAccess.remove_absolute(PROFILE)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)
