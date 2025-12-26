extends Node

@onready var network_client = $NetworkClient
@onready var world_renderer = $WorldRenderer
@onready var stats_panel = $UI/StatsPanel
@onready var stats_label = $UI/StatsPanel/StatsLabel

# ═══════════════════════════════════════════════════════════════════════════════
# WATERCOLOR UI THEME
# ═══════════════════════════════════════════════════════════════════════════════

# Dark theme palette
const UI_PALETTE = {
	"panel_bg": Color(0.12, 0.14, 0.18, 0.95),
	"panel_border": Color(0.25, 0.28, 0.35, 0.5),
	"text_primary": Color(0.80, 0.82, 0.85),
	"text_secondary": Color(0.60, 0.62, 0.65),
	"text_accent": Color(0.95, 0.75, 0.45),
	"connected": Color(0.55, 0.85, 0.60),
	"disconnected": Color(0.90, 0.55, 0.50),
}

var tick = 0
var population = 0
var avg_fitness = 0.0
var max_fitness = 0.0
var food_count = 0
var max_generation = 0
var births = 0
var deaths = 0
var connected = false

func _ready():
	print("=== Eon Life Simulation - Godot Client ===")

	_style_stats_panel()

	if network_client:
		network_client.state_received.connect(_on_state_received)
		network_client.connection_established.connect(_on_connected)
		network_client.connection_closed.connect(_on_disconnected)

	_update_stats()

func _style_stats_panel():
	if stats_panel:
		# Allow mouse events to pass through for camera panning
		stats_panel.mouse_filter = Control.MOUSE_FILTER_PASS

		var style = StyleBoxFlat.new()
		style.bg_color = UI_PALETTE.panel_bg
		style.border_color = UI_PALETTE.panel_border
		style.set_border_width_all(0)
		style.border_width_bottom = 2
		style.shadow_color = Color(0.3, 0.25, 0.2, 0.1)
		style.shadow_size = 3
		style.shadow_offset = Vector2(0, 2)
		stats_panel.add_theme_stylebox_override("panel", style)

	if stats_label:
		stats_label.mouse_filter = Control.MOUSE_FILTER_PASS
		stats_label.add_theme_color_override("font_color", UI_PALETTE.text_primary)
		stats_label.add_theme_font_size_override("font_size", 12)

func _on_connected():
	print("Connected to simulation server!")
	connected = true

func _on_disconnected():
	print("Disconnected from simulation server!")
	connected = false

func _on_state_received(data):
	if data.has("tick"):
		tick = data.tick

	if data.has("statistics"):
		var stats = data.statistics
		population = stats.population
		avg_fitness = stats.avg_fitness
		max_fitness = stats.max_fitness if stats.has("max_fitness") else 0.0
		max_generation = stats.max_generation if stats.has("max_generation") else 0
		births = stats.births if stats.has("births") else 0
		deaths = stats.deaths if stats.has("deaths") else 0

	if data.has("food"):
		food_count = data.food.size()

	_update_stats()

func _update_stats():
	if stats_label:
		var status = "Connected" if connected else "Connecting..."
		var time_secs = tick / 60.0

		# Format: Status | Time | Population | Generation | Fitness | Food | FPS
		stats_label.text = "%s  |  Time: %.1fs  |  Pop: %d  |  Gen: %d  |  Fitness: %.1f (peak: %.1f)  |  Food: %d  |  %d FPS" % [
			status,
			time_secs,
			population,
			max_generation,
			avg_fitness,
			max_fitness,
			food_count,
			Engine.get_frames_per_second()
		]

func _process(_delta):
	_update_stats()
