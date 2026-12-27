extends SceneTree
# The update alert: godot --headless --path . -s res://tests/smoke_updates.gd
# Never goes online. Puts the profile back as it was.

const U := preload("res://scripts/updates.gd")
const Updater := preload("res://scripts/updater.gd")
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
	# what tools/build.sh writes into a build: its number, then the version players see in Settings
	check(U.number("1798353797\n1.6.0.1\n") == 1798353797, "number_from_stamp", str(U.number("1798353797\n1.6.0.1\n")))
	check(U.number("") == 0, "no_stamp_no_number")
	check(U.label("1798353797\n1.6.0.1 Beta\n") == "Version 1.6.0.1 Beta", "version_shown", U.label("1798353797\n1.6.0.1 Beta\n"))
	check(U.label("") == "Version: dev", "project_run_says_dev", U.label(""))

	# what the updater needs from the reply; anything odd gives nothing, and the download page is used instead
	var sha := "ab".repeat(32)
	var ok := {"tag_name": "v1-99", "body": "Hi\n\n## New in this build\n\n- **Vest**: takes `half`.\n  - More\n\n## Download\n\n- Mac",
		"assets": [{"name": "deadshift-v1-99-windows.zip", "size": 5, "digest": "sha256:" + sha}, {"name": "deadshift-v1-99-mac.dmg", "size": 7, "digest": "sha256:" + sha}]}
	var rel := U.release(JSON.stringify(ok))
	check(rel.get("size", 0) == 7 and rel.get("sha", "") == sha, "release_file", str(rel))
	check(rel.get("url", "") == "https://github.com/ronssij/Deadshift/releases/download/v1-99/deadshift-v1-99-mac.dmg", "release_link_is_ours", str(rel))
	check(rel.get("notes", []) == ["Vest: takes half.", "More"], "release_notes", str(rel.get("notes")))
	# the release text is made from the changelog's Unreleased part, and the game can read it back
	var head := "# Changelog\n\n## [Unreleased]\n"
	var tail := "\n## [v1-98] - 2026-12-26\n\n### Added\n\n- Old\n\n[Unreleased]: https://example.com\n"
	var text := _release_text(head + "\n### Added\n\n- **New** thing\n\n### Fixed\n\n- A bug\n" + tail)
	check(U._notes(text) == ["New thing", "A bug"], "notes_from_changelog", str(U._notes(text)))
	check("### Fixed" in text and "deadshift-v1-99-mac.dmg" in text and not "Old" in text, "release_text_keeps_groups")
	text = _release_text(head + "\n- Only one\n\n[Unreleased]: https://example.com\n")
	check(U._notes(text) == ["Only one"] and not "example.com" in text, "notes_without_older_builds", text)
	check(_release_text(head + tail) == "", "nothing_unreleased_is_an_error")
	# the version counts itself from the changelog: something added or changed, or only fixes
	var one := "## [v1-97] - 2026-12-25\n\n### Added\n\n- First\n"
	check(_version(one) == "1.0.0", "first_release", _version(one))
	check(_version(head + "\n### Fixed\n\n- A bug\n\n" + one) == "1.0.1", "only_fixes", _version(head + "\n### Fixed\n\n- A bug\n\n" + one))
	check(_version(head + "\n### Added\n\n- New\n\n### Fixed\n\n- A bug\n" + tail + one) == "1.2.0", "features")
	check(_version(head + "\n### Fixed\n\n- A bug\n" + tail + one) == "1.1.1", "fixes_after_a_feature")
	check(_version(head + tail + one) == "1.1.0", "nothing_new_keeps_it")
	check(_version(head + "\n### Changed\n\n- X\n" + tail + one, "2") == "2.0.0", "version_2_starts_over", _version(head + "\n### Changed\n\n- X\n" + tail + one, "2"))
	for bad in [{"tag_name": "v1-99/../../evil"}, {"assets": []}, {"assets": null}, {"assets": [{"name": "deadshift-v1-99-mac.dmg", "size": 7, "digest": null}]}, {"assets": [{"name": "deadshift-v1-99-mac.dmg", "size": 7, "digest": "sha256:zz"}]}]:
		check(U.release(JSON.stringify(ok.merged(bad, true))).is_empty(), "odd_release " + str(bad))
	check(Updater.app_of("/Applications/Deadshift.app/Contents/MacOS/Deadshift") == "/Applications/Deadshift.app", "finds_its_app")
	check(Updater.app_of("/opt/homebrew/bin/godot") == "", "no_app_when_not_bundled")
	check(Updater.app_of("/private/var/x/AppTranslocation/1/d/Deadshift.app/Contents/MacOS/Deadshift") == "", "not_from_a_quarantined_copy")
	if OS.get_name() == "macOS":
		await _swap_test()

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

	# the update screen: offer, progress, restart, trouble
	m.update_rel = {"tag": "v1-99", "url": "x", "size": 66 << 20, "sha": sha, "notes": ["A thing"]}
	m._update_open()
	check(m._home_items() == ["upd_go", "upd_no"], "offer_screen", str(m._home_items()))
	for st in [["get", ["upd_no"]], ["install", ["upd_wait"]], ["ready", ["upd_restart"]], ["fail", ["upd_page", "upd_no"]]]:
		m.updater.state = st[0]
		check(m._home_items() == st[1], "screen_" + st[0], str(m._home_items()))
		m.hud.ctl.queue_redraw()
		await process_frame
		await process_frame
		check(m.home_rows.map(func(r): return r[1]) == st[1], "buttons_" + st[0], str(m.home_rows))
	m._update_close()
	check(m.updater == null and "slot1" in m._home_items(), "back_to_home")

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

	# while playing: asks again every half hour, until it has found one
	var gap: int = m.UPDATE_EVERY
	m.update_check = true
	m.update_new = false
	check(m._update_due(1000, -1), "asks_at_launch")
	check(not m._update_due(1000 + gap - 1, 1000) and m._update_due(1000 + gap, 1000), "asks_again_later")
	m.update_new = true
	check(not m._update_due(1000 + gap, 1000), "found_one_stops_asking")
	m.update_new = false
	m.update_check = false
	check(not m._update_due(1000 + gap, 1000), "switched_off_never_asks")
	m.update_check = true
	m.queue_free()
	await process_frame

	# the same, in a run: a message, a row in the pause menu, and from there the update screen with the run saved
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	Engine.set_meta("ds_update_new", false)
	change_scene_to_file("res://main.tscn")
	for i in 10:
		await process_frame
	var g = current_scene
	g.update_check = true
	check(not g.home and not "update" in g._pause_items(), "playing_without_update", str(g._pause_items()))
	g._update_reply(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"tag_name": "v1-40"}'.to_utf8_buffer(), 50)
	check(not "update" in g._pause_items() and not "update" in g.hud.msg.text.to_lower(), "same_or_older_says_nothing", g.hud.msg.text)
	g._update_reply(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), '{"tag_name": "v1-99"}'.to_utf8_buffer(), 50)
	check("update" in g.hud.msg.text.to_lower() and g.msg_t > 0.0, "message_while_playing", g.hud.msg.text)
	check(g._pause_items()[-1] == "update" and g._pause_items()[2] == "diff", "pause_menu_offers_it", str(g._pause_items()))
	g.update_check = false
	check(not "update" in g._pause_items(), "switched_off_hides_it_in_pause")
	g.update_check = true
	DirAccess.remove_absolute("user://save3.json")
	Engine.set_meta("ds_update_rel", {"tag": "v1-99", "url": "x", "size": 66 << 20, "sha": sha, "notes": ["A thing"]})
	g.update_rel = Engine.get_meta("ds_update_rel")
	g.paused = true
	g.pause_sel = g._pause_items().find("update")
	Input.action_press("nav_ok")
	g._process(0.016)
	Input.action_release("nav_ok")
	for i in 10:
		await process_frame
	g = current_scene
	check(FileAccess.file_exists("user://save3.json"), "run_is_saved_first")
	check(g.home and g.updater != null and g._home_items() == ["upd_go", "upd_no"], "opens_the_update_screen", str(g._home_items()))
	g._update_close()
	check("slot3" in g._home_items() and g.slots[2] != null, "later_goes_to_the_main_menu")
	for f3 in ["save3.json", "quests3.json"]:
		if FileAccess.file_exists("user://" + f3):
			DirAccess.remove_absolute("user://" + f3)

	if had:
		var f := FileAccess.open(PROFILE, FileAccess.WRITE)
		f.store_buffer(was)
		f.close()
	else:
		DirAccess.remove_absolute(PROFILE)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)


# what tools/release_notes.sh prints for this changelog, or "" when it refuses
func _release_text(changelog: String) -> String:
	return _tool("release_notes.sh", "v1-99", changelog)


func _version(changelog: String, v := "1") -> String:
	return _tool("version.sh", v, changelog).strip_edges()


func _tool(script: String, arg: String, changelog: String) -> String:
	var p := OS.get_temp_dir().path_join("deadshift-test-changelog.md")
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(changelog)
	f.close()
	var out := []
	var code := OS.execute("sh", [ProjectSettings.globalize_path("res://tools/" + script), arg, p], out)
	DirAccess.remove_absolute(p)
	return out[0] if code == 0 else ""


# a pretend app in a pretend Applications folder, updated from a real disk image
func _swap_test() -> void:
	var dir := ProjectSettings.globalize_path("user://swap_test")
	var code := Updater.sh("""exec 2>"$1.log"
set -e
rm -rf "$1"; mkdir -p "$1/img/Deadshift.app/Contents/MacOS" "$1/Apps/My Deadshift.app/Contents"
cp /usr/bin/true "$1/img/Deadshift.app/Contents/MacOS/Deadshift"
printf '<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Deadshift</string><key>CFBundleIdentifier</key><string>com.ronssij.deadshift.test</string></dict></plist>' > "$1/img/Deadshift.app/Contents/Info.plist"
codesign -s - --force "$1/img/Deadshift.app"
echo old > "$1/Apps/My Deadshift.app/Contents/old"
hdiutil create -quiet -ov -srcfolder "$1/img" -format UDZO "$1/new.dmg" """, [dir])
	check(code == 0, "swap_test_set_up", FileAccess.get_file_as_string(dir + ".log"))
	DirAccess.remove_absolute(dir + ".log")
	var dmg := dir + "/new.dmg"
	var app := dir + "/Apps/My Deadshift.app"
	var u := Updater.new()
	root.add_child(u)
	u.app = app
	u.rel = {"sha": "00".repeat(32), "size": 1}
	u.file = dir + "/copy.dmg"
	DirAccess.copy_absolute(dmg, u.file)
	u._downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	await _until(u)
	check(u.state == "fail" and not FileAccess.file_exists(u.file), "wrong_file_is_thrown_away", u.state)
	check(FileAccess.file_exists(app + "/Contents/old"), "app_untouched_by_wrong_file")
	DirAccess.copy_absolute(dmg, u.file)
	u.rel.sha = FileAccess.get_sha256(dmg)
	u._downloaded(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	await _until(u)
	check(u.state == "ready", "new_app_is_ready", u.state)
	check(FileAccess.file_exists(app + "/Contents/old"), "app_untouched_until_restart")
	check(u.swap(), "swap_works")
	check(FileAccess.file_exists(app + "/Contents/MacOS/Deadshift") and not FileAccess.file_exists(app + "/Contents/old"), "new_app_in_place")
	# nothing to put in place: the app that was there comes back
	check(not u.swap() and FileAccess.file_exists(app + "/Contents/MacOS/Deadshift"), "failed_swap_keeps_the_app")
	u.queue_free()
	Updater.sh('rm -rf "$1"', [dir])


func _until(u) -> void:
	for i in 1200:
		if u.state in ["ready", "fail"]:
			return
		await process_frame
		OS.delay_msec(10)
