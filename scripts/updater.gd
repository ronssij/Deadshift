extends Node
# Updates the installed Mac app from inside the game: downloads the .dmg, checks it against GitHub's fingerprint, unpacks the
# new app next to the old one, and swaps them on restart. Until that swap nothing about the installed app changes.
# Windows and Linux builds don't use it: there the update opens the download page.

const FILE := "user://update.dmg"
const STAGE := ".deadshift-update"  # the folder beside the app that holds the new one; same disk, so the swap is a rename
const STALL := 30.0  # seconds without a byte before giving up

# "offer" (ask first), "get" (downloading), "install" (checking and unpacking), "ready" (restart to finish), "fail"
var state := "offer"
var rel := {}  # from updates.gd release()
var app := ""  # the installed app's folder
var file := ProjectSettings.globalize_path(FILE)
var req: HTTPRequest
var worker: Thread
var had := 0  # bytes at the last look, and how long ago they last grew
var still := 0.0


# the .app this program runs from, "" when there is none to replace. macOS runs an app that was opened straight from
# Downloads out of a hidden read-only copy (AppTranslocation): the real one can't be found from there
static func app_of(exe: String) -> String:
	var a := exe.get_base_dir().get_base_dir().get_base_dir()
	return a if a.ends_with(".app") and not "/AppTranslocation/" in a else ""


static func can_install() -> bool:
	if OS.get_name() != "macOS":
		return false
	var a := app_of(OS.get_executable_path())
	return a != "" and sh('[ -w "$1" ] && [ -w "$2" ]', [a, a.get_base_dir()]) == 0


# runs a shell script to its end and gives its exit code. Not OS.execute: on Mac that goes through a second shell,
# which empties $1, $2... before the script sees them
static func sh(script: String, args: Array) -> int:
	var pid := OS.create_process("/bin/sh", ["-c", script, "sh"] + args)
	if pid <= 0:
		return -1
	while OS.is_process_running(pid):
		OS.delay_msec(10)
	return OS.get_process_exit_code(pid)


func start() -> void:
	state = "get"
	had = 0
	still = 0.0
	req = HTTPRequest.new()
	req.use_threads = true
	req.download_file = file
	req.body_size_limit = int(rel.size)
	add_child(req)
	req.request_completed.connect(_downloaded)
	if req.request(rel.url) != OK:
		_fail()


# bytes so far
func got() -> int:
	return req.get_downloaded_bytes() if req != null else 0


func cancel() -> void:
	if req != null:
		req.cancel_request()
		req.queue_free()
		req = null
	DirAccess.remove_absolute(file)


func _fail() -> void:
	state = "fail"
	cancel()


func _process(delta: float) -> void:
	if state == "get":
		still = 0.0 if got() > had else still + delta
		had = got()
		if still > STALL:
			_fail()
	elif state == "install" and worker != null and not worker.is_alive():
		var ok: bool = worker.wait_to_finish()
		worker = null
		if ok:
			state = "ready"
			cancel()
		else:
			_fail()


func _exit_tree() -> void:
	if worker != null:
		worker.wait_to_finish()


func _downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail()
		return
	state = "install"
	worker = Thread.new()
	worker.start(_unpack)


# in a thread: takes a few seconds
func _unpack() -> bool:
	if FileAccess.get_sha256(file) != rel.sha:
		return false
	return sh("""set -e
rm -rf "$2"
mkdir "$2"
mnt=$(mktemp -d)
trap 'hdiutil detach -quiet -force "$mnt" || true; rmdir "$mnt" || true' EXIT
hdiutil attach -quiet -nobrowse -noautoopen -readonly -mountpoint "$mnt" "$1"
ditto "$mnt/Deadshift.app" "$2/new.app"
codesign --verify --deep "$2/new.app" """, [file, _stage()]) == 0


func _stage() -> String:
	return app.get_base_dir().path_join(STAGE)


# the new app takes the old one's place; if it can't, the old one goes back
func swap() -> bool:
	return sh("""[ -d "$2/new.app" ] || exit 1
rm -rf "$2/old.app"
mv "$1" "$2/old.app" || exit 1
mv "$2/new.app" "$1" && exit 0
mv "$2/old.app" "$1"
exit 1""", [app, _stage()]) == 0


# swaps, then quits; a small script waits for this copy to close, clears up and opens the new one
func restart() -> void:
	if not swap():
		_fail()
		return
	OS.create_process("/bin/sh", ["-c", 'while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; rm -rf "$3"; open -n "$2"', "sh", str(OS.get_process_id()), app, _stage()])
	get_tree().quit()
