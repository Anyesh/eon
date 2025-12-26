extends Panel

@onready var network_client = get_node("/root/Main/NetworkClient")

# ═══════════════════════════════════════════════════════════════════════════════
# WATERCOLOR CONTROLS PANEL
# ═══════════════════════════════════════════════════════════════════════════════

# Dark theme palette
const UI_PALETTE = {
	"panel_bg": Color(0.14, 0.16, 0.20, 0.95),
	"panel_border": Color(0.25, 0.28, 0.35, 0.6),
	"title": Color(0.85, 0.85, 0.90),
	"label": Color(0.60, 0.62, 0.65),
	"help_text": Color(0.50, 0.52, 0.55),
	"separator": Color(0.35, 0.38, 0.45, 0.4),
	"button_bg": Color(0.22, 0.25, 0.30),
	"button_hover": Color(0.28, 0.32, 0.38),
	"button_pressed": Color(0.18, 0.20, 0.24),
	"button_border": Color(0.35, 0.38, 0.45, 0.5),
	"button_text": Color(0.85, 0.85, 0.90),
	"speed_value": Color(0.95, 0.75, 0.45),
}

var is_paused = false
var current_speed = 1.0

# UI elements
var pause_button: Button
var speed_label: Label
var slower_button: Button
var faster_button: Button
var help_label: Label

func _ready():
	_style_panel()
	_setup_ui()

func _style_panel():
	# Allow mouse events to pass through for camera panning
	mouse_filter = Control.MOUSE_FILTER_PASS

	var style = StyleBoxFlat.new()
	style.bg_color = UI_PALETTE.panel_bg
	style.border_color = UI_PALETTE.panel_border
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0.3, 0.25, 0.2, 0.15)
	style.shadow_size = 4
	style.shadow_offset = Vector2(2, 3)
	add_theme_stylebox_override("panel", style)

func _create_button_style(bg_color: Color) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = UI_PALETTE.button_border
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

func _style_button(button: Button):
	button.add_theme_stylebox_override("normal", _create_button_style(UI_PALETTE.button_bg))
	button.add_theme_stylebox_override("hover", _create_button_style(UI_PALETTE.button_hover))
	button.add_theme_stylebox_override("pressed", _create_button_style(UI_PALETTE.button_pressed))
	button.add_theme_color_override("font_color", UI_PALETTE.button_text)
	button.add_theme_color_override("font_hover_color", UI_PALETTE.button_text)
	button.add_theme_color_override("font_pressed_color", UI_PALETTE.button_text)
	button.add_theme_font_size_override("font_size", 11)

func _setup_ui():
	var margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	# Title
	var title = Label.new()
	title.text = "World Controls"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UI_PALETTE.title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	# Separator
	vbox.add_child(_create_separator())

	# Pause/Resume button
	pause_button = Button.new()
	pause_button.text = "Pause (Space)"
	pause_button.pressed.connect(_on_pause_pressed)
	_style_button(pause_button)
	vbox.add_child(pause_button)

	# Speed controls row
	var speed_container = VBoxContainer.new()
	speed_container.add_theme_constant_override("separation", 4)
	vbox.add_child(speed_container)

	var speed_title = Label.new()
	speed_title.text = "Time Flow:"
	speed_title.add_theme_font_size_override("font_size", 11)
	speed_title.add_theme_color_override("font_color", UI_PALETTE.label)
	speed_container.add_child(speed_title)

	var speed_row = HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 6)
	speed_container.add_child(speed_row)

	slower_button = Button.new()
	slower_button.text = "-"
	slower_button.custom_minimum_size = Vector2(32, 0)
	slower_button.pressed.connect(_on_slower_pressed)
	_style_button(slower_button)
	speed_row.add_child(slower_button)

	speed_label = Label.new()
	speed_label.text = "1.0x"
	speed_label.add_theme_font_size_override("font_size", 13)
	speed_label.add_theme_color_override("font_color", UI_PALETTE.speed_value)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(speed_label)

	faster_button = Button.new()
	faster_button.text = "+"
	faster_button.custom_minimum_size = Vector2(32, 0)
	faster_button.pressed.connect(_on_faster_pressed)
	_style_button(faster_button)
	speed_row.add_child(faster_button)

	# Separator
	vbox.add_child(_create_separator())

	# Help text
	help_label = Label.new()
	help_label.text = """Shortcuts:
Space - Pause/Play
+/- - Speed control

Navigation:
WASD - Pan view
Right/Middle drag - Pan
Scroll - Zoom
Click - Select agent"""
	help_label.add_theme_font_size_override("font_size", 10)
	help_label.add_theme_color_override("font_color", UI_PALETTE.help_text)
	vbox.add_child(help_label)

func _create_separator() -> Control:
	var sep = Control.new()
	sep.custom_minimum_size = Vector2(0, 6)
	sep.draw.connect(func():
		var width = sep.size.x
		for i in range(2):
			var y = 3.0 + i * 0.5
			var alpha = 0.25 - i * 0.08
			sep.draw_line(Vector2(8, y), Vector2(width - 8, y),
				Color(UI_PALETTE.separator.r, UI_PALETTE.separator.g, UI_PALETTE.separator.b, alpha), 1.0)
	)
	return sep

func _input(event):
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		_on_pause_pressed()
		get_viewport().set_input_as_handled()

	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_EQUAL or event.keycode == KEY_KP_ADD:
			_on_faster_pressed()
		elif event.keycode == KEY_MINUS or event.keycode == KEY_KP_SUBTRACT:
			_on_slower_pressed()
		elif event.keycode == KEY_S and event.ctrl_pressed:
			_on_save_pressed()
			get_viewport().set_input_as_handled()

func _on_pause_pressed():
	is_paused = !is_paused
	pause_button.text = "Resume (Space)" if is_paused else "Pause (Space)"

	if network_client:
		network_client.send_message({
			"type": "control",
			"action": "toggle_pause"
		})

func _on_slower_pressed():
	if current_speed > 4.0:
		current_speed = max(4.0, current_speed - 1.0)
	else:
		current_speed = max(0.25, current_speed - 0.25)
	_update_speed_label()

	if network_client:
		network_client.send_message({
			"type": "control",
			"action": "slow_down"
		})

func _on_faster_pressed():
	if current_speed >= 4.0:
		current_speed = min(20.0, current_speed + 1.0)
	else:
		current_speed = min(20.0, current_speed + 0.25)
	_update_speed_label()

	if network_client:
		network_client.send_message({
			"type": "control",
			"action": "speed_up"
		})

func _on_save_pressed():
	print("Saving simulation state...")
	if network_client:
		network_client.send_message({
			"type": "control",
			"action": "save"
		})

func _update_speed_label():
	speed_label.text = "%.2fx" % current_speed
