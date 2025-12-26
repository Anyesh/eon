extends Panel

@onready var world_renderer = get_node("/root/Main/WorldRenderer")

# ═══════════════════════════════════════════════════════════════════════════════
# WATERCOLOR AGENT INSPECTOR PANEL
# ═══════════════════════════════════════════════════════════════════════════════

# Dark theme palette
const UI_PALETTE = {
	"panel_bg": Color(0.14, 0.16, 0.20, 0.95),
	"panel_border": Color(0.25, 0.28, 0.35, 0.6),
	"title": Color(0.85, 0.85, 0.90),
	"label": Color(0.60, 0.62, 0.65),
	"value": Color(0.80, 0.82, 0.85),
	"value_highlight": Color(0.95, 0.75, 0.45),
	"placeholder": Color(0.45, 0.48, 0.52),
	"separator": Color(0.35, 0.38, 0.45, 0.4),
	"energy_low": Color(0.90, 0.45, 0.40),
	"energy_high": Color(0.50, 0.85, 0.55),
	"energy_bg": Color(0.10, 0.12, 0.15),
	"energy_border": Color(0.30, 0.33, 0.38, 0.5),
}

# UI Elements
var id_row: HBoxContainer
var gender_row: HBoxContainer
var generation_row: HBoxContainer
var fitness_row: HBoxContainer
var age_row: HBoxContainer
var position_row: HBoxContainer
var velocity_row: HBoxContainer
var offspring_row: HBoxContainer
var no_selection_label: Label
var details_container: VBoxContainer
var energy_container: Control
var energy_ratio: float = 0.5
var creature_preview: Control

func _ready():
	_style_panel()
	_setup_ui()

	if world_renderer:
		world_renderer.agent_selected.connect(_on_agent_selected)
		world_renderer.agent_deselected.connect(_on_agent_deselected)

	_show_no_selection()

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

func _setup_ui():
	var main_vbox = VBoxContainer.new()
	main_vbox.name = "MainVBox"
	main_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_vbox.add_theme_constant_override("separation", 6)
	add_child(main_vbox)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(margin)

	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	margin.add_child(content)

	# Title
	var title = Label.new()
	title.text = "Agent Details"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UI_PALETTE.title)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(title)

	# Decorative separator
	content.add_child(_create_separator())

	# No selection label
	no_selection_label = Label.new()
	no_selection_label.text = "Select an agent\nto view details"
	no_selection_label.add_theme_color_override("font_color", UI_PALETTE.placeholder)
	no_selection_label.add_theme_font_size_override("font_size", 11)
	no_selection_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(no_selection_label)

	# Details container
	details_container = VBoxContainer.new()
	details_container.add_theme_constant_override("separation", 4)
	details_container.visible = false
	content.add_child(details_container)

	# Creature preview (mini visualization)
	creature_preview = Control.new()
	creature_preview.custom_minimum_size = Vector2(0, 50)
	creature_preview.draw.connect(_draw_creature_preview)
	details_container.add_child(creature_preview)

	details_container.add_child(_create_separator())

	# Info rows
	id_row = _create_info_row("Identity:", "---")
	details_container.add_child(id_row)

	gender_row = _create_info_row("Gender:", "---")
	details_container.add_child(gender_row)

	generation_row = _create_info_row("Generation:", "---")
	details_container.add_child(generation_row)

	age_row = _create_info_row("Age:", "---")
	details_container.add_child(age_row)

	offspring_row = _create_info_row("Offspring:", "---")
	details_container.add_child(offspring_row)

	fitness_row = _create_info_row("Fitness:", "---")
	details_container.add_child(fitness_row)

	# Energy section with custom drawing
	var energy_label = Label.new()
	energy_label.text = "Energy:"
	energy_label.add_theme_color_override("font_color", UI_PALETTE.label)
	energy_label.add_theme_font_size_override("font_size", 11)
	details_container.add_child(energy_label)

	energy_container = Control.new()
	energy_container.custom_minimum_size = Vector2(0, 20)
	energy_container.draw.connect(_draw_energy_bar)
	details_container.add_child(energy_container)

	details_container.add_child(_create_separator())

	position_row = _create_info_row("Location:", "---")
	details_container.add_child(position_row)

	velocity_row = _create_info_row("Speed:", "---")
	details_container.add_child(velocity_row)

func _create_info_row(label_text: String, value_text: String) -> HBoxContainer:
	var row = HBoxContainer.new()

	var label = Label.new()
	label.text = label_text
	label.add_theme_color_override("font_color", UI_PALETTE.label)
	label.add_theme_font_size_override("font_size", 11)
	label.custom_minimum_size.x = 85
	row.add_child(label)

	var value = Label.new()
	value.name = "Value"
	value.text = value_text
	value.add_theme_color_override("font_color", UI_PALETTE.value)
	value.add_theme_font_size_override("font_size", 11)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)

	return row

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

func _draw_creature_preview():
	if not world_renderer or not world_renderer.selected_agent_data:
		return

	var agent = world_renderer.selected_agent_data
	var center = creature_preview.size / 2
	var radius = 18.0

	# Get agent color
	var color = _parse_color(agent.color) if agent.has("color") else Color(0.6, 0.5, 0.55)
	var energy_r = agent.energy / agent.max_energy if agent.has("energy") else 0.5
	var vitality_factor = 0.5 + energy_r * 0.5
	color = color.lerp(Color(0.3, 0.3, 0.35), 1.0 - vitality_factor)

	# Draw shadow
	creature_preview.draw_circle(center + Vector2(2, 3), radius, Color(0.0, 0.0, 0.0, 0.2))

	# Draw body
	creature_preview.draw_circle(center, radius, color)

	# Draw highlight
	creature_preview.draw_circle(center + Vector2(-radius * 0.25, -radius * 0.25), radius * 0.35,
		Color(1.0, 1.0, 1.0, 0.2))

	# Draw eyes
	var look_dir = Vector2(1, 0)  # Looking right
	if agent.has("rotation"):
		look_dir = Vector2(cos(agent.rotation), sin(agent.rotation))

	var eye_radius = radius * 0.28
	var eye_offset = radius * 0.35
	var perp = Vector2(-look_dir.y, look_dir.x)

	var eye1_pos = center + look_dir * eye_offset * 0.5 + perp * eye_offset * 0.6
	var eye2_pos = center + look_dir * eye_offset * 0.5 - perp * eye_offset * 0.6

	# Eye whites
	creature_preview.draw_circle(eye1_pos, eye_radius, Color(0.98, 0.97, 0.95))
	creature_preview.draw_circle(eye2_pos, eye_radius, Color(0.98, 0.97, 0.95))

	# Pupils
	var pupil_offset = look_dir * eye_radius * 0.35
	creature_preview.draw_circle(eye1_pos + pupil_offset, eye_radius * 0.55, Color(0.15, 0.12, 0.10))
	creature_preview.draw_circle(eye2_pos + pupil_offset, eye_radius * 0.55, Color(0.15, 0.12, 0.10))

	# Eye highlights
	creature_preview.draw_circle(eye1_pos + Vector2(-eye_radius * 0.2, -eye_radius * 0.2),
		eye_radius * 0.2, Color(1.0, 1.0, 1.0, 0.9))
	creature_preview.draw_circle(eye2_pos + Vector2(-eye_radius * 0.2, -eye_radius * 0.2),
		eye_radius * 0.2, Color(1.0, 1.0, 1.0, 0.9))

func _draw_energy_bar():
	var rect = Rect2(Vector2(4, 2), Vector2(energy_container.size.x - 8, 14))

	# Background
	energy_container.draw_rect(rect, UI_PALETTE.energy_bg, true)
	energy_container.draw_rect(rect, UI_PALETTE.energy_border, false, 1.0)

	# Energy fill with gradient effect
	var fill_width = rect.size.x * energy_ratio
	if fill_width > 0:
		var energy_color = UI_PALETTE.energy_low.lerp(UI_PALETTE.energy_high, energy_ratio)

		# Draw multiple layers for watercolor effect
		for i in range(3):
			var layer_rect = Rect2(
				rect.position + Vector2(i * 0.5, i * 0.5),
				Vector2(fill_width - i, rect.size.y - i)
			)
			var layer_alpha = 1.0 - i * 0.2
			energy_container.draw_rect(layer_rect,
				Color(energy_color.r, energy_color.g, energy_color.b, layer_alpha), true)

		# Highlight on top
		var highlight_rect = Rect2(rect.position + Vector2(2, 2), Vector2(fill_width - 4, 4))
		energy_container.draw_rect(highlight_rect, Color(1.0, 1.0, 1.0, 0.15), true)

func _parse_color(hex_color: String) -> Color:
	if hex_color.begins_with("#"):
		hex_color = hex_color.substr(1)
	if hex_color.length() == 6:
		var r = ("0x" + hex_color.substr(0, 2)).hex_to_int() / 255.0
		var g = ("0x" + hex_color.substr(2, 2)).hex_to_int() / 255.0
		var b = ("0x" + hex_color.substr(4, 2)).hex_to_int() / 255.0
		return Color(r, g, b)
	return Color(0.6, 0.6, 0.6)

func _show_no_selection():
	no_selection_label.visible = true
	details_container.visible = false

func _show_selection():
	no_selection_label.visible = false
	details_container.visible = true

func _on_agent_selected(agent_data):
	_show_selection()
	_update_display(agent_data)

func _on_agent_deselected():
	_show_no_selection()

func _update_display(agent):
	if not agent:
		return

	# Update ID
	var short_id = agent.id.substr(0, 8) + "..."
	id_row.get_node("Value").text = short_id

	# Update gender with icon
	if agent.has("gender"):
		var gender_text = agent.gender
		if gender_text == "Male":
			gender_row.get_node("Value").text = "♂ Male"
			gender_row.get_node("Value").add_theme_color_override("font_color", Color(0.35, 0.50, 0.75))
		elif gender_text == "Female":
			gender_row.get_node("Value").text = "♀ Female"
			gender_row.get_node("Value").add_theme_color_override("font_color", Color(0.75, 0.40, 0.55))
		else:
			gender_row.get_node("Value").text = gender_text
	else:
		gender_row.get_node("Value").text = "Unknown"

	# Update generation
	generation_row.get_node("Value").text = "Gen " + str(agent.generation)

	# Update age
	var age_seconds = agent.age / 60.0
	age_row.get_node("Value").text = "%.1f seconds" % age_seconds

	# Update offspring count
	var offspring_count = agent.offspring_count if agent.has("offspring_count") else 0
	offspring_row.get_node("Value").text = str(offspring_count) + " children"

	# Update fitness
	fitness_row.get_node("Value").text = "%.1f" % agent.fitness

	# Update energy
	energy_ratio = agent.energy / agent.max_energy
	energy_container.queue_redraw()

	# Update position
	position_row.get_node("Value").text = "(%.0f, %.0f)" % [agent.position[0], agent.position[1]]

	# Update velocity
	var vel_x = agent.velocity[0] if agent.has("velocity") else 0.0
	var vel_y = agent.velocity[1] if agent.has("velocity") else 0.0
	var speed = sqrt(vel_x * vel_x + vel_y * vel_y)
	velocity_row.get_node("Value").text = "%.2f units/tick" % speed

	# Redraw creature preview
	creature_preview.queue_redraw()

func _process(_delta):
	if world_renderer and world_renderer.selected_agent_data:
		_update_display(world_renderer.selected_agent_data)
