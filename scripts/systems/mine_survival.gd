extends Control

signal resolved(survived: bool)

const FONT := preload("res://assets/fonts/Montserrat-Medium.ttf")
const SPEED := [0.52, 0.73, 0.98]
const WIDTH := [0.29, 0.22, 0.16]
const TUTORIAL_TIME := 1.65
const STAGE_TRANSITION := 0.30
const START_ANGLE := PI * 0.25

var stages := 0
var stage := 0
var turn := 0.0
var _target := 0.48
var _previous_target := 0.48
var _previous_width := 0.0
var _ready_in := 0.0
var _accepting_input := false
var _ring: Control
var _background: ShaderMaterial
var _visibility_tween: Tween
var _hint: Label
var _counter: Label
var _lore: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var buffer := BackBufferCopy.new()
	buffer.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(buffer)
	var shade := ColorRect.new()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float transition : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec3 room = textureLod(screen, SCREEN_UV, 3.2 * transition).rgb;
	float edge = smoothstep(0.13, 0.69, length(UV - 0.5));
	float darkness = mix(0.56, 0.24, edge);
	COLOR = vec4(room * mix(1.0, darkness, transition), 1.0);
}"""
	_background = ShaderMaterial.new()
	_background.shader = shader
	shade.material = _background
	var ring := Control.new()
	_ring = ring
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ring)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.draw.connect(func() -> void: _draw_ring(ring))
	_hint = _label(ring, -48, 96, 24)
	_counter = _label(ring, 50, 25, 16)
	_counter.modulate.a = 0.6
	_lore = _label(ring, 0, 34, 22)
	_lore.text = "выживи, пожалуйста"
	_lore.modulate.a = 0.68
	var position_lore := func() -> void:
		ring.pivot_offset = ring.size * 0.5
		_lore.offset_top = _radius(ring.size) + 18.0
		_lore.offset_bottom = _lore.offset_top + 34.0
	ring.resized.connect(position_lore)
	position_lore.call()
	set_process(false)
	hide()


func _label(parent: Control, y: float, height: float, font_size: int) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.offset_left = -155
	label.offset_right = 155
	label.offset_top = y
	label.offset_bottom = y + height
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func start(count: int, mobile: bool) -> void:
	stop()
	stages = count
	stage = 0
	_accepting_input = true
	_hint.text = RoomsI18n.t("mine_tap" if mobile else "mine_press")
	_next_stage()
	_set_appearance(0.0)
	show()
	_visibility_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_visibility_tween.tween_method(_set_appearance, 0.0, 1.0, 0.36)
	set_process(true)


func stop() -> void:
	if _visibility_tween != null:
		_visibility_tween.kill()
	_accepting_input = false
	stages = 0
	set_process(false)
	hide()


func _next_stage() -> void:
	turn = 0.0
	_target = 0.29 if stage == 0 else randf_range(0.34, 0.71)
	_ready_in = TUTORIAL_TIME if stage == 0 else STAGE_TRANSITION
	_counter.text = "%d / %d" % [stage + 1, stages]


func _process(delta: float) -> void:
	_ready_in -= delta
	if _ready_in <= 0.0:
		turn += delta * (0.44 if stages == 1 else SPEED[stage])
		if turn > _target + _width() * 0.5:
			_finish(false)
			return
	_ring.queue_redraw()


func press() -> void:
	if not _accepting_input or _ready_in > 0.0:
		return
	if absf(turn - _target) > _width() * 0.5:
		_finish(false)
		return
	if stage + 1 == stages:
		_finish(true)
	else:
		_previous_target = _target
		_previous_width = _width()
		stage += 1
		_next_stage()


func _width() -> float:
	return 0.39 if stages == 1 else WIDTH[stage]


func _finish(success: bool) -> void:
	_accepting_input = false
	set_process(false)
	_visibility_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_visibility_tween.tween_method(_set_appearance, 1.0, 0.0, 0.28)
	_visibility_tween.tween_callback(func() -> void:
		hide()
		stages = 0
		resolved.emit(success)
	)


func _set_appearance(progress: float) -> void:
	_background.set_shader_parameter("transition", progress)
	_ring.modulate.a = progress
	_ring.scale = Vector2.ONE * lerpf(0.93, 1.0, progress)


func _radius(canvas_size: Vector2) -> float:
	return clampf(minf(canvas_size.x, canvas_size.y) * 0.21, 100.0, 174.0)


func _draw_ring(canvas: Control) -> void:
	if stages == 0:
		return
	var center := canvas.size * 0.5
	var radius := _radius(canvas.size)
	var stage_progress := smoothstep(0.0, STAGE_TRANSITION, STAGE_TRANSITION - _ready_in) if stage > 0 else 1.0
	var half_arc := lerpf(_previous_width, _width(), stage_progress) * PI
	var target_angle := START_ANGLE - lerpf(_previous_target, _target, stage_progress) * TAU
	var tutorial := stage == 0 and _ready_in > 0.0
	var green := Color(0.31, 0.75, 0.38)
	canvas.draw_circle(center, radius + 1.0, Color(0.035, 0.045, 0.04, 0.76), true, -1.0, true)
	canvas.draw_arc(center, radius, 0.0, TAU, 96, Color(0.95, 0.95, 0.95), 12.0, true)
	if tutorial:
		canvas.draw_arc(center, radius, target_angle - half_arc, target_angle + half_arc, 45, Color(0.42, 0.99, 0.52, 0.27), 32.0, true)
		green = Color(0.47, 0.92, 0.52)
	canvas.draw_arc(center, radius, target_angle - half_arc, target_angle + half_arc, 45, green, 16.0, true)
	var radial := Vector2.from_angle(START_ANGLE - turn * TAU)
	var dot := center + radial * radius
	var tangent := Vector2(radial.y, -radial.x)
	if tutorial:
		canvas.draw_circle(dot, 21.0, Color(1.0, 1.0, 1.0, 0.26), true, -1.0, true)
		canvas.draw_colored_polygon(PackedVector2Array([dot + tangent * 13.0, dot - tangent * 8.0 + radial * 8.0, dot - tangent * 8.0 - radial * 8.0]), Color(0.15, 0.21, 0.17))
	else:
		canvas.draw_circle(dot, 8.5, Color(0.56, 0.58, 0.57, stage_progress), true, -1.0, true)
