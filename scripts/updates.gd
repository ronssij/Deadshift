extends RefCounted
# Is there a newer build than this one on GitHub? Builds are named by Unix timestamp, and so are the release tags (v1-1798176483).

const API := "https://api.github.com/repos/ronssij/Deadshift/releases/latest"
const PAGE := "https://github.com/ronssij/Deadshift/releases/latest"  # always this page, never a link from the reply
const STAMP := "res://build_number.txt"  # written by tools/build.sh; missing when the game runs from the project


static func this_build() -> int:
	return FileAccess.get_file_as_string(STAMP).strip_edges().to_int() if FileAccess.file_exists(STAMP) else 0


# body: GitHub's reply about the latest release; build: this copy's number, 0 when it has none (then never)
static func newer(body: String, build: int) -> bool:
	var j := JSON.new()
	if build <= 0 or j.parse(body) != OK or not j.data is Dictionary:
		return false
	var num := str(j.data.get("tag_name", "")).get_slice("-", 1)
	return num.is_valid_int() and num.to_int() > build
