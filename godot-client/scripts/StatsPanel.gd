extends Panel

@onready var network_client = get_node("/root/Main/NetworkClient")

# ═══════════════════════════════════════════════════════════════════════════════
# WATERCOLOR STATISTICS PANEL
# ═══════════════════════════════════════════════════════════════════════════════

# Dark theme palette
const UI_PALETTE = {
	"panel_bg": Color(0.14, 0.16, 0.20, 0.95),       # Dark blue-gray
	"panel_border": Color(0.25, 0.28, 0.35, 0.6),    # Subtle border
	"title": Color(0.85, 0.85, 0.90),                # Light title
	"label": Color(0.60, 0.62, 0.65),                # Muted gray labels
	"value_pop": Color(0.45, 0.75, 0.85),            # Bright teal for population
	"value_gen": Color(0.55, 0.80, 0.55),            # Bright green for generation
	"value_fit": Color(0.95, 0.75, 0.45),            # Bright amber for fitness
	"value_birth": Color(0.55, 0.85, 0.60),          # Fresh green for births
	"value_death": Color(0.90, 0.55, 0.50),          # Coral for deaths
	"graph_bg": Color(0.10, 0.12, 0.15),             # Dark graph bg
	"graph_border": Color(0.25, 0.28, 0.32, 0.5),    # Subtle border
	"graph_grid": Color(0.25, 0.28, 0.32, 0.4),      # Subtle grid
	"graph_pop_line": Color(0.45, 0.75, 0.85, 0.9),  # Teal line
	"graph_pop_fill": Color(0.45, 0.75, 0.85, 0.20), # Teal fill
	"graph_fit_line": Color(0.95, 0.75, 0.45, 0.9),  # Amber line
	"graph_fit_fill": Color(0.95, 0.75, 0.45, 0.20), # Amber fill
	"separator": Color(0.35, 0.38, 0.45, 0.4),
}

# Graph settings
const GRAPH_HEIGHT = 65.0
const GRAPH_WIDTH = 180.0
const MAX_HISTORY = 120

# Data history
var population_history: Array = []
var fitness_history: Array = []
var generation_history: Array = []

# Current values
var current_pop = 0
var current_fitness = 0.0
var current_max_fitness = 0.0
var current_generation = 0
var current_tick = 0
var births_total = 0
var deaths_total = 0
var current_lineages = 0

# UI elements
var title_label: Label
var pop_label: Label
var gen_label: Label
var fitness_label: Label
var births_label: Label
var deaths_label: Label
var lineages_label: Label
var pop_graph: Control
var fitness_graph: Control

func _ready():
	_style_panel()
	_setup_ui()

	if network_client:
		network_client.state_received.connect(_on_state_received)

func _style_panel():
	# Allow mouse events to pass through for camera panning
	mouse_filter = Control.MOUSE_FILTER_PASS

	# Create watercolor-style panel background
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
	var margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	# Title with decorative underline
	title_label = Label.new()
	title_label.text = "Statistics"
	title_label.add_theme_font_size_override("font_size", 15)
	title_label.add_theme_color_override("font_color", UI_PALETTE.title)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_label)

	# Decorative separator
	var sep = _create_separator()
	vbox.add_child(sep)

	# Population row
	var pop_row = _create_stat_row("Population", "0", UI_PALETTE.value_pop)
	pop_label = pop_row.get_node("Value")
	vbox.add_child(pop_row)

	# Population graph
	pop_graph = _create_graph_container()
	pop_graph.draw.connect(_draw_population_graph.bind(pop_graph))
	vbox.add_child(pop_graph)

	# Generation row
	var gen_row = _create_stat_row("Generation", "0", UI_PALETTE.value_gen)
	gen_label = gen_row.get_node("Value")
	vbox.add_child(gen_row)

	# Lineages row
	var lineages_row = _create_stat_row("Lineages", "0", UI_PALETTE.value_gen)
	lineages_label = lineages_row.get_node("Value")
	vbox.add_child(lineages_row)

	# Fitness row
	var fitness_row = _create_stat_row("Avg Fitness", "0.0", UI_PALETTE.value_fit)
	fitness_label = fitness_row.get_node("Value")
	vbox.add_child(fitness_row)

	# Fitness graph
	fitness_graph = _create_graph_container()
	fitness_graph.draw.connect(_draw_fitness_graph.bind(fitness_graph))
	vbox.add_child(fitness_graph)

	# Separator
	vbox.add_child(_create_separator())

	# Births row
	var births_row = _create_stat_row("Births", "0", UI_PALETTE.value_birth)
	births_label = births_row.get_node("Value")
	vbox.add_child(births_row)

	# Deaths row
	var deaths_row = _create_stat_row("Deaths", "0", UI_PALETTE.value_death)
	deaths_label = deaths_row.get_node("Value")
	vbox.add_child(deaths_row)

func _create_stat_row(label_text: String, value_text: String, value_color: Color) -> HBoxContainer:
	var row = HBoxContainer.new()

	var label = Label.new()
	label.text = label_text + ":"
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", UI_PALETTE.label)
	label.custom_minimum_size.x = 85
	row.add_child(label)

	var value = Label.new()
	value.name = "Value"
	value.text = value_text
	value.add_theme_font_size_override("font_size", 11)
	value.add_theme_color_override("font_color", value_color)
	row.add_child(value)

	return row

func _create_graph_container() -> Control:
	var graph = Control.new()
	graph.custom_minimum_size = Vector2(GRAPH_WIDTH, GRAPH_HEIGHT)
	return graph

func _create_separator() -> Control:
	var sep = Control.new()
	sep.custom_minimum_size = Vector2(0, 8)
	sep.draw.connect(func():
		var width = sep.size.x
		# Draw a painterly line with varying opacity
		for i in range(3):
			var y = 4.0 + i * 0.5
			var alpha = 0.3 - i * 0.08
			sep.draw_line(Vector2(10, y), Vector2(width - 10, y),
				Color(UI_PALETTE.separator.r, UI_PALETTE.separator.g, UI_PALETTE.separator.b, alpha), 1.0)
	)
	return sep

func _on_state_received(data):
	if data.has("statistics"):
		var stats = data.statistics
		current_pop = stats.population
		current_fitness = stats.avg_fitness
		current_max_fitness = stats.max_fitness if stats.has("max_fitness") else 0.0
		current_generation = stats.max_generation if stats.has("max_generation") else 0

		if stats.has("births_this_period"):
			births_total += stats.births_this_period
		if stats.has("deaths_this_period"):
			deaths_total += stats.deaths_this_period
		if stats.has("unique_lineages"):
			current_lineages = stats.unique_lineages

		if data.has("tick") and int(data.tick) % 2 == 0:
			population_history.append(current_pop)
			fitness_history.append(current_fitness)
			generation_history.append(float(current_generation))

			if population_history.size() > MAX_HISTORY:
				population_history.pop_front()
			if fitness_history.size() > MAX_HISTORY:
				fitness_history.pop_front()
			if generation_history.size() > MAX_HISTORY:
				generation_history.pop_front()

	if data.has("tick"):
		current_tick = data.tick

	_update_labels()

func _update_labels():
	pop_label.text = str(current_pop)
	gen_label.text = str(current_generation)
	lineages_label.text = str(current_lineages)
	fitness_label.text = "%.1f (peak: %.1f)" % [current_fitness, current_max_fitness]
	births_label.text = str(births_total)
	deaths_label.text = str(deaths_total)

	pop_graph.queue_redraw()
	fitness_graph.queue_redraw()

func _draw_population_graph(graph: Control):
	_draw_watercolor_graph(graph, population_history, UI_PALETTE.graph_pop_line, UI_PALETTE.graph_pop_fill)

func _draw_fitness_graph(graph: Control):
	_draw_watercolor_graph(graph, fitness_history, UI_PALETTE.graph_fit_line, UI_PALETTE.graph_fit_fill)

func _draw_watercolor_graph(graph: Control, history: Array, line_color: Color, fill_color: Color):
	var rect = Rect2(Vector2.ZERO, graph.size)

	# Draw simple rectangle background
	graph.draw_rect(rect, UI_PALETTE.graph_bg, true)
	graph.draw_rect(rect, UI_PALETTE.graph_border, false, 1.5)

	if history.size() < 2:
		return

	# Find min/max
	var min_val = history.min()
	var max_val = history.max()
	if max_val == min_val:
		max_val = min_val + 1

	# Draw subtle grid lines
	for i in range(1, 4):
		var y = rect.size.y * (float(i) / 4.0)
		graph.draw_line(Vector2(4, y), Vector2(rect.size.x - 4, y), UI_PALETTE.graph_grid, 1.0)

	# Build line points
	var points = PackedVector2Array()
	for i in range(history.size()):
		var x = 4 + (float(i) / float(MAX_HISTORY - 1)) * (rect.size.x - 8)
		var normalized = float(history[i] - min_val) / float(max_val - min_val)
		var y = rect.size.y - 4 - (normalized * (rect.size.y - 8))
		points.append(Vector2(x, y))

	# Draw fill as vertical lines (simpler, no triangulation issues)
	if points.size() >= 2:
		for i in range(points.size()):
			var p = points[i]
			var bottom_y = rect.size.y - 4
			# Draw vertical fill line with gradient alpha
			var fill_alpha = fill_color.a * 0.6
			graph.draw_line(Vector2(p.x, p.y), Vector2(p.x, bottom_y),
				Color(fill_color.r, fill_color.g, fill_color.b, fill_alpha), 2.0)

		# Draw main line with soft edges
		graph.draw_polyline(points, Color(line_color.r, line_color.g, line_color.b, 0.3), 4.0, true)
		graph.draw_polyline(points, line_color, 2.0, true)

	# Draw end point indicator with glow
	if points.size() > 0:
		var end_point = points[points.size() - 1]
		graph.draw_circle(end_point, 5.0, Color(line_color.r, line_color.g, line_color.b, 0.2))
		graph.draw_circle(end_point, 3.5, Color(line_color.r, line_color.g, line_color.b, 0.4))
		graph.draw_circle(end_point, 2.0, line_color)
