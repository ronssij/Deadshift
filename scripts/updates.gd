extends RefCounted
# Is there a newer build than this one on GitHub? Builds are named by Unix timestamp, and so are the release tags (v1-1798176483).

const API := "https://api.github.com/repos/ronssij/Deadshift/releases/latest"
const PAGE := "https://github.com/ronssij/Deadshift/releases/latest"  # always this page, never a link from the reply
const STAMP := "res://build_number.txt"  # written by tools/build.sh; missing when the game runs from the project


static func stamp() -> String:
	return FileAccess.get_file_as_string(STAMP) if FileAccess.file_exists(STAMP) else ""


static func this_build() -> int:
	return number(stamp())


# the stamp's first line: the build's timestamp, 0 for none
static func number(text: String) -> int:
	return text.get_slice("\n", 0).to_int()


# the stamp's second line: the version in the release's title
static func label(text: String) -> String:
	return "Version: dev" if text == "" else "Version " + text.get_slice("\n", 1)


# body: GitHub's reply about the latest release; build: this copy's number, 0 when it has none (then never)
static func newer(body: String, build: int) -> bool:
	var j := JSON.new()
	if build <= 0 or j.parse(body) != OK or not j.data is Dictionary:
		return false
	var num := str(j.data.get("tag_name", "")).get_slice("-", 1)
	return num.is_valid_int() and num.to_int() > build


# the Mac download of that release: {tag, url, size, sha, notes}, or {} when anything about it looks off.
# The link is built here from the tag, never taken from the reply.
static func release(body: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(body) != OK or not j.data is Dictionary:
		return {}
	var tag := str(j.data.get("tag_name", ""))
	var files = j.data.get("assets")
	if RegEx.create_from_string("^v[0-9]+-[0-9]+$").search(tag) == null or not files is Array:
		return {}
	var name := "deadshift-%s-mac.dmg" % tag
	for f in files:
		if not f is Dictionary or f.get("name") != name:
			continue
		var sha := str(f.get("digest")).trim_prefix("sha256:")
		var size := int(f.get("size", 0)) if f.get("size") is float else 0
		if sha.length() != 64 or not sha.is_valid_hex_number() or size <= 0:
			return {}
		return {"tag": tag, "url": "https://github.com/ronssij/Deadshift/releases/download/%s/%s" % [tag, name], "size": size, "sha": sha,
			"notes": _notes(str(j.data.get("body", "")))}
	return {}


# the lines under "New in this build", without the Markdown marks
static func _notes(text: String) -> Array:
	var out := []
	var on := false
	for l in text.split("\n"):
		if l.begins_with("## "):
			on = l.begins_with("## New")
		elif on and l.strip_edges().begins_with("- "):
			out.append(l.strip_edges().trim_prefix("- ").replace("**", "").replace("`", ""))
	return out
