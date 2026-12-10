extends HTTPRequest

signal update_available(version: String)

const RELEASES := "https://github.com/AfonasGa/r00ms/releases"


func _ready() -> void:
	var build := int(ProjectSettings.get_setting("application/config/release_build", 0))
	if build <= 0 or Engine.is_editor_hint():
		return
	use_threads = true
	timeout = 6.0
	body_size_limit = 4096
	max_redirects = 5
	request_completed.connect(_on_response.bind(build), CONNECT_ONE_SHOT)
	request(RELEASES + "/latest/download/r00ms-update.json")


func _on_response(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, build: int) -> void:
	if result != RESULT_SUCCESS or code != 200:
		return
	var version := newer_release(JSON.parse_string(body.get_string_from_utf8()), build, OS.get_name())
	if not version.is_empty():
		update_available.emit(version)


static func newer_release(data: Variant, build: int, platform: String) -> String:
	if not data is Dictionary or build <= 0:
		return ""
	var remote_build: Variant = data.get("build")
	var platforms: Variant = data.get("platforms")
	var version: Variant = data.get("version")
	if not (remote_build is float or remote_build is int):
		return ""
	if not is_finite(float(remote_build)) or float(remote_build) != floorf(float(remote_build)) or remote_build <= build:
		return ""
	if not platforms is Array or not platforms.has(platform) or not version is String:
		return ""
	var parts := (version as String).split(".")
	if parts.size() != 3 or (version as String).length() > 20:
		return ""
	for part in parts:
		if not part.is_valid_int() or part != str(int(part)) or int(part) < 0:
			return ""
	return version
