extends Control

signal finished

const CAST := [
	preload("res://assets/sprites/a60/a60_1.png"),
	preload("res://assets/sprites/a075/a075_scan.png"),
	preload("res://assets/sprites/paralysis/paralysis_spawn.webp"),
]
const POSITIONS := [
	Vector2(240, 290), Vector2(525, 140), Vector2(830, 230), Vector2(564, 225),
]
const REVEAL := 0.80
const DURATION := 3.0
var elapsed := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	var before := elapsed
	elapsed += delta
	if before < REVEAL and elapsed >= REVEAL:
		_play_jingle()
	if before < 2.76 and elapsed >= 2.76:
		var click := AudioStreamPlayer.new()
		click.stream = preload("res://assets/sound/sfx/door_stop.wav")
		click.bus = &"SFX"
		click.volume_db = -16.0
		add_child(click)
		click.play()
	queue_redraw()
	if elapsed >= DURATION:
		set_process(false)
		finished.emit()


func _draw() -> void:
	var paper := Color("#e8e2cb")
	draw_rect(Rect2(Vector2.ZERO, size), Color("#111319") if elapsed < REVEAL else paper)
	var fit := minf(size.x / 1280.0, size.y / 720.0)
	draw_set_transform((size - Vector2(1280, 720) * fit) * 0.5, 0.0, Vector2.ONE * fit)
	if elapsed < REVEAL:
		_center_text("r00ms", 328, 68, Color("#f4efe6"))
		for i in range(24):
			var filled := i < int(elapsed / REVEAL * 24)
			draw_rect(Rect2(450 + i * 16, 377, 12, 9), Color("#edcd94") if filled else Color("#343741"))
		return

	for row in range(6):
		for col in range(9):
			var at := Vector2(col * 170 - (row % 2) * 78, row * 125 + 12)
			draw_rect(Rect2(at, Vector2(111, 44)), Color("#dcd4ba"))
			draw_string(ThemeDB.fallback_font, at + Vector2(24, 29), "A-%03d" % (row * 9 + col), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color("#bdb498"))
	draw_rect(Rect2(54, 60, 238, 95), Color("#29362f"))
	draw_string(ThemeDB.fallback_font, Vector2(82, 126), "r00ms", HORIZONTAL_ALIGNMENT_LEFT, -1, 58, paper)
	for i in range(4):
		var entry := clampf((elapsed - REVEAL - i * 0.23) / 0.34, 0.0, 1.0)
		if entry <= 0.0:
			continue
		var travel := 1.0 - ease(entry, 0.32)
		var at: Vector2 = POSITIONS[i] + Vector2((430 if i == 3 else 45) * travel, 165 * travel)
		if i == 3:
			_draw_mimic(at)
		else:
			var sprite: Texture2D = CAST[i]
			var extent := sprite.get_size() * (338.0 / maxf(sprite.get_width(), sprite.get_height()))
			draw_texture_rect(sprite, Rect2(at + (Vector2(338, 338) - extent) * 0.5, extent), false)
	var black := smoothstep(2.76, DURATION, elapsed)
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.047, 0.055, 0.072, black))


func _center_text(value: String, baseline: float, point_size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, point_size).x
	draw_string(font, Vector2((1280 - width) / 2.0, baseline), value, HORIZONTAL_ALIGNMENT_LEFT, -1, point_size, color)


func _draw_mimic(at: Vector2) -> void:
	# The Doppelgänger uses a 3D dummy in-game. Use its blocky silhouette for the title card.
	draw_rect(Rect2(at + Vector2(68, 351), Vector2(191, 144)), Color("#293238"))
	draw_rect(Rect2(at + Vector2(30, 180), Vector2(261, 181)), Color("#425d55"))
	draw_rect(Rect2(at + Vector2(-53, 200), Vector2(93, 161)), Color("#71877d"))
	draw_rect(Rect2(at + Vector2(282, 185), Vector2(99, 164)), Color("#71877d"))
	draw_rect(Rect2(at + Vector2(57, 0), Vector2(215, 187)), Color("#a6b3a5"))
	draw_rect(Rect2(at + Vector2(72, 15), Vector2(185, 153)), Color("#bdc6b7"))
	draw_rect(Rect2(at + Vector2(108, 78), Vector2(23, 12)), Color("#262931"))
	draw_rect(Rect2(at + Vector2(195, 78), Vector2(23, 12)), Color("#262931"))
	draw_rect(Rect2(at + Vector2(130, 120), Vector2(68, 5)), Color("#262931"))


func _play_jingle() -> void:
	const RATE := 22050
	const NOTES := [523.25, 659.25, 783.99, 659.25, 698.46, 880.0, 783.99, 1046.50]
	const BEAT := 0.238
	var audio_bytes := PackedByteArray()
	var frame_count := int(RATE * BEAT * NOTES.size())
	audio_bytes.resize(frame_count * 2)
	for frame in range(frame_count):
		var time := float(frame) / RATE
		var note := mini(int(time / BEAT), NOTES.size() - 1)
		var local_time := fmod(time, BEAT)
		var phase: float = TAU * NOTES[note] * local_time
		var volume := smoothstep(0.0, 0.008, local_time) * (1.0 - smoothstep(0.10, BEAT, local_time))
		var tone := sin(phase) + 0.24 * sin(phase * 2.0) + 0.18 * sin(phase * 0.5)
		audio_bytes.encode_s16(frame * 2, int(tone * volume * 5300))
	var jingle := AudioStreamWAV.new()
	jingle.format = AudioStreamWAV.FORMAT_16_BITS
	jingle.mix_rate = RATE
	jingle.data = audio_bytes
	var player := AudioStreamPlayer.new()
	player.stream = jingle
	player.bus = &"SFX"
	add_child(player)
	player.play()
