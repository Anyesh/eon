extends Node2D

signal agent_selected(agent_data)
signal agent_deselected

@onready var network_client = get_node("/root/Main/NetworkClient")
@onready var camera = $Camera2D

# ═══════════════════════════════════════════════════════════════════════════════
# WATERCOLOR PRIMORDIAL STYLE - Eon Artificial Life Simulator
# ═══════════════════════════════════════════════════════════════════════════════

# Size constants
const AGENT_BASE_RADIUS = 8.0
const FOOD_RADIUS = 5.0
const AGENT_MIN_SCALE = 0.6  # Newborns
const AGENT_MAX_SCALE = 1.4  # Mature creatures

# Vision sensor constants (8 rays as per NEAT network)
const VISION_RAY_COUNT = 8
const VISION_RANGE = 80.0           # How far creatures can see
const VISION_ARC = PI * 0.75        # 135 degree field of view (front-facing)
const SHOW_ALL_VISION = false       # Set true to show vision for all agents

# Color palette - natural terrain theme
const PALETTE = {
	# Terrain & environment - natural earth tones
	"terrain_base": Color(0.32, 0.40, 0.28),        # Main grass/meadow green
	"terrain_grass_light": Color(0.40, 0.48, 0.32), # Lighter grass patches
	"terrain_grass_dark": Color(0.24, 0.32, 0.20),  # Darker grass/shadow areas
	"terrain_dirt": Color(0.38, 0.30, 0.24),        # Exposed dirt/soil
	"terrain_dirt_dark": Color(0.30, 0.24, 0.18),   # Darker soil
	"terrain_sand": Color(0.50, 0.44, 0.34),        # Sandy patches
	"terrain_moss": Color(0.28, 0.40, 0.30, 0.5),   # Moss overlay
	"terrain_pebble": Color(0.48, 0.45, 0.40),      # Small stones
	"terrain_pebble_dark": Color(0.38, 0.35, 0.32), # Stone shadows

	# Legacy (for compatibility)
	"paper": Color(0.32, 0.40, 0.28),        # Now matches terrain base
	"paper_dark": Color(0.24, 0.32, 0.20),   # Darker shadows
	"water_stain": Color(0.28, 0.30, 0.35, 0.15),

	# World boundary
	"border": Color(0.30, 0.38, 0.28, 0.6),  # Subtle green-brown border
	"border_wash": Color(0.25, 0.32, 0.22, 0.3),

	# Obstacles - ancient rocks
	"rock_base": Color(0.52, 0.48, 0.44),    # Warm gray stone
	"rock_shadow": Color(0.38, 0.35, 0.32),
	"rock_highlight": Color(0.68, 0.64, 0.58),
	"rock_moss": Color(0.45, 0.52, 0.38, 0.4),

	# Food - glowing spores/berries
	"spore_core": Color(0.35, 0.75, 0.45),   # Vibrant green
	"spore_glow": Color(0.55, 0.92, 0.65, 0.4),
	"spore_outer": Color(0.75, 0.95, 0.80, 0.2),

	# Agent creature colors (base hues, modified by genome color)
	"creature_shadow": Color(0.0, 0.0, 0.0, 0.4),
	"eye_white": Color(0.95, 0.95, 0.95),
	"eye_pupil": Color(0.1, 0.1, 0.1),
	"eye_highlight": Color(1.0, 1.0, 1.0, 0.9),

	# Energy bar
	"energy_bg": Color(0.35, 0.32, 0.30, 0.5),
	"energy_low": Color(0.85, 0.35, 0.30),   # Warm red
	"energy_high": Color(0.40, 0.75, 0.45),  # Fresh green

	# Selection
	"selection_glow": Color(1.0, 0.92, 0.55, 0.7),
	"selection_ring": Color(0.95, 0.85, 0.40),

	# Ambient particles
	"dust": Color(0.4, 0.45, 0.5, 0.15),
	"spore_particle": Color(0.4, 0.7, 0.5, 0.25),

	# Vision/Torchlight effect
	"vision_core": Color(1.0, 0.85, 0.45, 0.12),    # Warm amber glow
	"vision_mid": Color(1.0, 0.75, 0.35, 0.06),     # Mid fade
	"vision_edge": Color(1.0, 0.65, 0.25, 0.02),    # Outer edge
	"vision_ray": Color(1.0, 0.90, 0.55, 0.15),     # Individual ray lines

	# Food variety colors
	"food_berry": Color(0.85, 0.25, 0.35),          # Red berry
	"food_citrus": Color(0.95, 0.70, 0.20),         # Orange citrus
	"food_grape": Color(0.55, 0.30, 0.65),          # Purple grape
	"food_leaf": Color(0.35, 0.70, 0.40),           # Green leaf
	"food_mushroom": Color(0.75, 0.65, 0.50),       # Tan mushroom
	"food_flower": Color(0.90, 0.50, 0.70),         # Pink flower

	# Predator colors - menacing red/black theme
	"predator_core": Color(0.75, 0.15, 0.15),       # Dark blood red
	"predator_glow": Color(0.95, 0.25, 0.20, 0.4), # Ominous red glow
	"predator_eye": Color(1.0, 0.85, 0.0),          # Piercing yellow eyes
	"predator_pupil": Color(0.1, 0.0, 0.0),         # Near-black pupils

	# Decoration colors - natural environment
	"tree_trunk": Color(0.45, 0.32, 0.22),
	"tree_trunk_dark": Color(0.32, 0.22, 0.15),
	"tree_leaves": Color(0.28, 0.48, 0.32),
	"tree_leaves_light": Color(0.38, 0.58, 0.38),
	"tree_leaves_dark": Color(0.18, 0.35, 0.22),

	"grass_base": Color(0.35, 0.52, 0.32),
	"grass_light": Color(0.45, 0.62, 0.38),
	"grass_dark": Color(0.25, 0.40, 0.22),

	"pond_deep": Color(0.25, 0.42, 0.55, 0.85),
	"pond_shallow": Color(0.35, 0.55, 0.65, 0.6),
	"pond_highlight": Color(0.65, 0.80, 0.90, 0.4),
	"pond_ripple": Color(0.55, 0.70, 0.80, 0.3),

	"flower_wild": Color(0.85, 0.65, 0.75),
	"flower_yellow": Color(0.95, 0.85, 0.35),
	"flower_blue": Color(0.50, 0.60, 0.85),
}

# Current world state
var world_data = null
var agents_data = []
var food_data = []
var predators_data = []
var obstacles_data = []
var statistics_data = null

# Selected agent tracking
var selected_agent_id: String = ""
var selected_agent_data = null

# Camera controls
var camera_speed = 500.0
var zoom_speed = 0.1
var min_zoom = 0.3
var max_zoom = 2.0

# Animation time for effects
var anim_time: float = 0.0

# Mouse drag panning
var is_dragging: bool = false
var drag_start_pos: Vector2 = Vector2.ZERO

# Ambient particles
var dust_particles: Array = []
var spore_particles: Array = []
const MAX_DUST = 40
const MAX_SPORES = 25

# Eating effect particles
var eating_particles: Array = []
const MAX_EATING_PARTICLES = 50

# Food tracking for eating detection
var previous_food_positions: Dictionary = {}  # position_key -> food_type
var food_types: Array = ["berry", "citrus", "grape", "leaf", "mushroom", "flower"]
# Environmental decorations (generated once on world load)
var decorations_initialized: bool = false
var trees: Array = []
var grass_patches: Array = []
var ponds: Array = []
var wild_flowers: Array = []
const MAX_TREES = 25
const MAX_GRASS_PATCHES = 60
const MAX_PONDS = 4
const MAX_WILD_FLOWERS = 40

# Cached noise for organic shapes
var noise: FastNoiseLite

func _ready():
	if network_client:
		network_client.state_received.connect(_on_state_received)

	# Initialize camera
	camera.zoom = Vector2(1.0, 1.0)

	# Initialize noise generator for organic shapes
	noise = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.1

	# Initialize ambient particles
	_init_particles()

func _init_particles():
	# Create dust particles
	for i in range(MAX_DUST):
		dust_particles.append({
			"pos": Vector2(randf() * 1000, randf() * 1000),
			"vel": Vector2(randf_range(-8, 8), randf_range(-5, 5)),
			"size": randf_range(1.5, 4.0),
			"alpha": randf_range(0.1, 0.3),
			"wobble_offset": randf() * TAU
		})

	# Create floating spore particles
	for i in range(MAX_SPORES):
		spore_particles.append({
			"pos": Vector2(randf() * 1000, randf() * 1000),
			"vel": Vector2(randf_range(-3, 3), randf_range(-15, -5)),
			"size": randf_range(2.0, 5.0),
			"alpha": randf_range(0.15, 0.35),
			"pulse_offset": randf() * TAU
		})

func _init_decorations():
	"""Initialize environmental decorations based on world size"""
	if not world_data or decorations_initialized:
		return

	var w = world_data.width
	var h = world_data.height
	var margin = 80.0

	trees.clear()
	grass_patches.clear()
	ponds.clear()
	wild_flowers.clear()

	# Generate ponds first (larger features)
	for i in range(MAX_PONDS):
		var attempts = 0
		while attempts < 20:
			var pos = Vector2(
				randf_range(margin * 2, w - margin * 2),
				randf_range(margin * 2, h - margin * 2)
			)
			var valid = true
			for pond in ponds:
				if pos.distance_to(pond.pos) < 200:
					valid = false
					break
			if valid:
				ponds.append({
					"pos": pos,
					"radius": randf_range(45, 80),
					"shape_seed": randf() * 100,
					"ripple_offset": randf() * TAU
				})
				break
			attempts += 1

	# Generate trees (avoid ponds)
	for i in range(MAX_TREES):
		var attempts = 0
		while attempts < 30:
			var pos = Vector2(
				randf_range(margin, w - margin),
				randf_range(margin, h - margin)
			)
			var valid = true
			for pond in ponds:
				if pos.distance_to(pond.pos) < pond.radius + 40:
					valid = false
					break
			for tree in trees:
				if pos.distance_to(tree.pos) < 60:
					valid = false
					break
			if valid:
				trees.append({
					"pos": pos,
					"trunk_height": randf_range(15, 25),
					"canopy_radius": randf_range(20, 35),
					"sway_offset": randf() * TAU,
					"type": randi() % 3
				})
				break
			attempts += 1

	# Generate grass patches
	for i in range(MAX_GRASS_PATCHES):
		var pos = Vector2(
			randf_range(margin / 2, w - margin / 2),
			randf_range(margin / 2, h - margin / 2)
		)
		var valid = true
		for pond in ponds:
			if pos.distance_to(pond.pos) < pond.radius + 15:
				valid = false
				break
		if valid:
			grass_patches.append({
				"pos": pos,
				"blade_count": randi_range(5, 12),
				"max_height": randf_range(8, 18),
				"sway_offset": randf() * TAU,
				"spread": randf_range(8, 15)
			})

	# Generate wild flowers
	for i in range(MAX_WILD_FLOWERS):
		var pos = Vector2(
			randf_range(margin / 2, w - margin / 2),
			randf_range(margin / 2, h - margin / 2)
		)
		var valid = true
		for pond in ponds:
			if pos.distance_to(pond.pos) < pond.radius + 10:
				valid = false
				break
		if valid:
			wild_flowers.append({
				"pos": pos,
				"color_type": randi() % 3,
				"size": randf_range(3, 6),
				"sway_offset": randf() * TAU
			})

	decorations_initialized = true
	print("Decorations: ", trees.size(), " trees, ", grass_patches.size(), " grass, ", ponds.size(), " ponds")

func _on_state_received(data):
	# Update world state
	if data.has("world"):
		world_data = data.world
	if data.has("agents"):
		agents_data = data.agents
	if data.has("food"):
		# Detect eaten food by comparing with previous frame
		_detect_eaten_food(data.food)
		food_data = data.food
	if data.has("predators"):
		predators_data = data.predators

	# Queue redraw
	queue_redraw()

func _process(delta):
	anim_time += delta

	# Update ambient particles
	_update_particles(delta)

	# Camera panning with arrow keys or WASD
	var move_direction = Vector2.ZERO

	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		move_direction.x += 1
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		move_direction.x -= 1
	if Input.is_action_pressed("ui_down") or Input.is_key_pressed(KEY_S):
		move_direction.y += 1
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W):
		move_direction.y -= 1

	if move_direction.length() > 0:
		camera.position += move_direction.normalized() * camera_speed * delta / camera.zoom.x

	# Continuous redraw for animations
	queue_redraw()

func _detect_eaten_food(new_food_data: Array):
	"""Detect food that was eaten by comparing current and previous food positions"""
	# Build current food position set
	var current_positions: Dictionary = {}
	for food in new_food_data:
		var pos = Vector2(food.position[0], food.position[1])
		var key = _get_food_key(pos)
		current_positions[key] = true

	# Check which previous food items are now missing (eaten!)
	for key in previous_food_positions.keys():
		if not current_positions.has(key):
			# This food was eaten! Spawn particles
			var pos_parts = key.split(",")
			if pos_parts.size() == 2:
				var eaten_pos = Vector2(float(pos_parts[0]), float(pos_parts[1]))
				var food_type = previous_food_positions[key]
				_spawn_eating_particles(eaten_pos, food_type)

	# Update previous positions for next frame
	previous_food_positions.clear()
	for food in new_food_data:
		var pos = Vector2(food.position[0], food.position[1])
		var key = _get_food_key(pos)
		# Assign a consistent food type based on position
		var type_idx = int(abs(pos.x * 7 + pos.y * 13)) % food_types.size()
		previous_food_positions[key] = food_types[type_idx]

func _get_food_key(pos: Vector2) -> String:
	return "%d,%d" % [int(pos.x), int(pos.y)]

func _spawn_eating_particles(pos: Vector2, food_type: String):
	"""Spawn burst particles when food is eaten"""
	var food_color = _get_food_color(food_type)
	var particle_count = randi_range(8, 12)

	for i in range(particle_count):
		if eating_particles.size() >= MAX_EATING_PARTICLES:
			eating_particles.pop_front()  # Remove oldest

		var angle = randf() * TAU
		var speed = randf_range(40, 100)
		var particle = {
			"pos": pos,
			"vel": Vector2(cos(angle), sin(angle)) * speed,
			"size": randf_range(2.0, 5.0),
			"color": food_color,
			"life": 1.0,  # Starts at 1.0, fades to 0
			"max_life": randf_range(0.4, 0.8),
			"type": food_type
		}
		eating_particles.append(particle)

func _get_food_color(food_type: String) -> Color:
	match food_type:
		"berry": return PALETTE.food_berry
		"citrus": return PALETTE.food_citrus
		"grape": return PALETTE.food_grape
		"leaf": return PALETTE.food_leaf
		"mushroom": return PALETTE.food_mushroom
		"flower": return PALETTE.food_flower
		_: return PALETTE.spore_core

func _update_particles(delta):
	if not world_data:
		return

	var world_w = world_data.width if world_data else 1000
	var world_h = world_data.height if world_data else 1000

	# Update dust
	for dust in dust_particles:
		dust.pos += dust.vel * delta
		dust.pos.x += sin(anim_time * 0.5 + dust.wobble_offset) * 2.0 * delta

		# Wrap around world
		if dust.pos.x < 0: dust.pos.x = world_w
		if dust.pos.x > world_w: dust.pos.x = 0
		if dust.pos.y < 0: dust.pos.y = world_h
		if dust.pos.y > world_h: dust.pos.y = 0

	# Update spores (float upward)
	for spore in spore_particles:
		spore.pos += spore.vel * delta
		spore.pos.x += sin(anim_time * 0.8 + spore.pulse_offset) * 8.0 * delta

		# Reset when reaching top
		if spore.pos.y < -20:
			spore.pos.y = world_h + 20
			spore.pos.x = randf() * world_w

	# Update eating particles
	var particles_to_remove = []
	for particle in eating_particles:
		particle.pos += particle.vel * delta
		particle.vel *= 0.95  # Slow down
		particle.vel.y += 50 * delta  # Gravity
		particle.life -= delta / particle.max_life

		if particle.life <= 0:
			particles_to_remove.append(particle)

	for p in particles_to_remove:
		eating_particles.erase(p)

func _input(event):
	# Zoom works everywhere
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			var new_zoom = camera.zoom.x + zoom_speed
			camera.zoom = Vector2(min(new_zoom, max_zoom), min(new_zoom, max_zoom))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var new_zoom = camera.zoom.x - zoom_speed
			camera.zoom = Vector2(max(new_zoom, min_zoom), max(new_zoom, min_zoom))

	# Handle drag - process in _input to catch motion over UI too
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				is_dragging = true
				drag_start_pos = get_viewport().get_mouse_position()
			else:
				is_dragging = false

	if event is InputEventMouseMotion and is_dragging:
		var current_pos = get_viewport().get_mouse_position()
		var delta = current_pos - drag_start_pos
		camera.position -= delta / camera.zoom.x
		drag_start_pos = current_pos

func _unhandled_input(event):
	# Agent selection only when not clicking on UI
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var world_pos = camera.get_global_mouse_position()
			_check_agent_click(world_pos)

func _check_agent_click(world_pos: Vector2):
	for agent in agents_data:
		var agent_pos = Vector2(agent.position[0], agent.position[1])
		var click_radius = AGENT_BASE_RADIUS * _get_agent_scale(agent) * 1.5
		if world_pos.distance_to(agent_pos) < click_radius:
			_select_agent(agent)
			return
	_deselect_agent()

func _select_agent(agent):
	selected_agent_id = agent.id
	selected_agent_data = agent
	agent_selected.emit(agent)
	queue_redraw()

func _deselect_agent():
	if selected_agent_id != "":
		selected_agent_id = ""
		selected_agent_data = null
		agent_deselected.emit()
		queue_redraw()

# ═══════════════════════════════════════════════════════════════════════════════
# MAIN DRAW FUNCTION
# ═══════════════════════════════════════════════════════════════════════════════

func _draw():
	if not world_data:
		return

	# Layer 1: Paper background with texture
	_draw_terrain_background()

	# Layer 2: World boundary with watercolor wash
	_draw_world_boundary()

	# Layer 3: Ambient dust particles (behind everything)
	_draw_dust_particles()

	# Layer 4: Environmental decorations (trees, grass, ponds)
	_draw_decorations()

	# Layer 5: Obstacles as ancient rocks
	_draw_obstacles()

	# Layer 6: Food as glowing spores
	_draw_food()

	# Layer 7: Floating spore particles
	_draw_spore_particles()

	# Layer 8: Eating particles (food burst effects)
	_draw_eating_particles()

	# Layer 9: Predators as menacing hunters
	_draw_predators()

	# Layer 10: Agents as blob creatures
	_draw_agents()

# ═══════════════════════════════════════════════════════════════════════════════
# WATERCOLOR DRAWING HELPERS
# ═══════════════════════════════════════════════════════════════════════════════

func _draw_soft_circle(pos: Vector2, radius: float, color: Color, layers: int = 3):
	"""Draw a soft-edged watercolor circle with multiple transparent layers"""
	for i in range(layers, 0, -1):
		var layer_radius = radius * (1.0 + (i - 1) * 0.3)
		var layer_alpha = color.a / float(i * 1.5)
		var layer_color = Color(color.r, color.g, color.b, layer_alpha)
		draw_circle(pos, layer_radius, layer_color)

func _draw_organic_blob(pos: Vector2, base_radius: float, color: Color, seed_offset: float = 0.0, wobble: float = 0.15):
	"""Draw an organic, wobbly blob shape"""
	var points = PackedVector2Array()
	var segments = 24

	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		# Use noise for organic variation
		var noise_val = noise.get_noise_2d(
			cos(angle) * 10 + seed_offset,
			sin(angle) * 10 + anim_time * 0.5
		)
		var radius_mod = 1.0 + noise_val * wobble

		# Add subtle breathing animation
		var breath = sin(anim_time * 2.0 + seed_offset) * 0.03
		radius_mod += breath

		var point_radius = base_radius * radius_mod
		points.append(pos + Vector2(cos(angle), sin(angle)) * point_radius)

	# Draw soft shadow first
	var shadow_points = PackedVector2Array()
	for p in points:
		shadow_points.append(p + Vector2(2, 3))
	draw_colored_polygon(shadow_points, PALETTE.creature_shadow)

	# Draw main body
	draw_colored_polygon(points, color)

	# Draw subtle highlight
	var highlight_points = PackedVector2Array()
	var highlight_segments = 8
	for i in range(highlight_segments):
		var angle = (float(i) / highlight_segments) * PI - PI * 0.3  # Upper left arc
		var point_radius = base_radius * 0.5
		highlight_points.append(pos + Vector2(-base_radius * 0.2, -base_radius * 0.2) + Vector2(cos(angle), sin(angle)) * point_radius)
	if highlight_points.size() >= 3:
		var highlight_color = Color(1.0, 1.0, 1.0, 0.15)
		draw_colored_polygon(highlight_points, highlight_color)

func _draw_watercolor_rock(rect: Rect2, seed_val: float):
	"""Draw a natural-looking rock with watercolor effects"""
	var center = rect.get_center()
	var half_size = rect.size * 0.5

	# Create irregular rock shape
	var points = PackedVector2Array()
	var segments = 16

	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var base_dist = Vector2(
			half_size.x * abs(cos(angle)) + half_size.y * 0.3 * abs(sin(angle)),
			half_size.y * abs(sin(angle)) + half_size.x * 0.3 * abs(cos(angle))
		).length() * 0.8

		# Add noise for irregularity
		var noise_val = noise.get_noise_2d(cos(angle) * 5 + seed_val, sin(angle) * 5)
		var dist = base_dist * (0.85 + noise_val * 0.25)

		points.append(center + Vector2(cos(angle), sin(angle)) * dist)

	# Shadow layer
	var shadow_points = PackedVector2Array()
	for p in points:
		shadow_points.append(p + Vector2(4, 5))
	draw_colored_polygon(shadow_points, Color(0.0, 0.0, 0.0, 0.25))

	# Main rock body
	draw_colored_polygon(points, PALETTE.rock_base)

	# Darker inner detail
	var inner_points = PackedVector2Array()
	for p in points:
		inner_points.append(center + (p - center) * 0.7)
	draw_colored_polygon(inner_points, PALETTE.rock_shadow.lerp(PALETTE.rock_base, 0.6))

	# Highlight on upper edge
	var highlight_points = PackedVector2Array()
	@warning_ignore("integer_division")
	var highlight_count = segments / 4
	for i in range(highlight_count):
		@warning_ignore("integer_division")
		var pt_idx = (segments * 3 / 4 + i) % segments
		highlight_points.append(center + (points[pt_idx] - center) * 0.85)
	if highlight_points.size() >= 3:
		highlight_points.append(center + Vector2(0, -half_size.y * 0.3))
		draw_colored_polygon(highlight_points, PALETTE.rock_highlight.lerp(Color.TRANSPARENT, 0.5))

	# Moss patches
	var moss_count = int(seed_val * 3) % 3 + 1
	for m in range(moss_count):
		var moss_angle = (seed_val * 7 + m * 2.3) * TAU
		var moss_dist = half_size.length() * 0.4
		var moss_pos = center + Vector2(cos(moss_angle), sin(moss_angle)) * moss_dist
		var moss_size = 4 + int(seed_val * 10) % 6
		_draw_soft_circle(moss_pos, moss_size, PALETTE.rock_moss, 2)

func _draw_glowing_spore(pos: Vector2, radius: float, pulse_offset: float):
	"""Draw a glowing food spore with pulsing effect"""
	var pulse = (sin(anim_time * 3.0 + pulse_offset) + 1.0) * 0.5
	var glow_intensity = 0.5 + pulse * 0.5

	# Outer glow (largest, most transparent)
	var outer_radius = radius * (2.5 + pulse * 0.5)
	draw_circle(pos, outer_radius, Color(PALETTE.spore_outer.r, PALETTE.spore_outer.g, PALETTE.spore_outer.b, 0.1 * glow_intensity))

	# Middle glow
	var mid_radius = radius * (1.8 + pulse * 0.3)
	draw_circle(pos, mid_radius, Color(PALETTE.spore_glow.r, PALETTE.spore_glow.g, PALETTE.spore_glow.b, 0.25 * glow_intensity))

	# Inner glow
	var inner_radius = radius * 1.3
	draw_circle(pos, inner_radius, Color(PALETTE.spore_glow.r, PALETTE.spore_glow.g, PALETTE.spore_glow.b, 0.4))

	# Core
	draw_circle(pos, radius, PALETTE.spore_core)

	# Bright center highlight
	var highlight_pos = pos + Vector2(-radius * 0.25, -radius * 0.25)
	draw_circle(highlight_pos, radius * 0.35, Color(1.0, 1.0, 1.0, 0.6))

func _draw_creature_eye(pos: Vector2, radius: float, look_dir: Vector2):
	"""Draw a cute cartoon eye looking in a direction"""
	# Eye white
	draw_circle(pos, radius, PALETTE.eye_white)

	# Pupil (offset toward look direction)
	var pupil_offset = look_dir.normalized() * radius * 0.35
	var pupil_pos = pos + pupil_offset
	var pupil_radius = radius * 0.55
	draw_circle(pupil_pos, pupil_radius, PALETTE.eye_pupil)

	# Eye highlight
	var highlight_pos = pos + Vector2(-radius * 0.25, -radius * 0.25)
	draw_circle(highlight_pos, radius * 0.25, PALETTE.eye_highlight)

func _draw_health_bar(pos: Vector2, creature_radius: float, energy_ratio: float):
	"""Draw a watercolor-style health bar above the creature"""
	var bar_width = creature_radius * 2.5
	var bar_height = 4.0
	var bar_offset = creature_radius + 8.0
	var bar_pos = pos + Vector2(-bar_width / 2.0, -bar_offset - bar_height)

	# Background bar (dark, semi-transparent)
	var bg_rect = Rect2(bar_pos, Vector2(bar_width, bar_height))

	# Soft shadow behind bar
	var shadow_rect = Rect2(bar_pos + Vector2(1, 2), Vector2(bar_width, bar_height))
	draw_rect(shadow_rect, Color(0.0, 0.0, 0.0, 0.2), true)

	# Background
	draw_rect(bg_rect, PALETTE.energy_bg, true)

	# Border
	draw_rect(bg_rect, Color(0.45, 0.40, 0.35, 0.4), false, 1.0)

	# Energy fill
	var fill_width = bar_width * energy_ratio
	if fill_width > 0:
		var energy_color = PALETTE.energy_low.lerp(PALETTE.energy_high, energy_ratio)
		var fill_rect = Rect2(bar_pos, Vector2(fill_width, bar_height))

		# Main fill with slight gradient effect (multiple layers)
		draw_rect(fill_rect, energy_color, true)

		# Highlight on top half
		var highlight_rect = Rect2(bar_pos + Vector2(0, 0), Vector2(fill_width, bar_height * 0.4))
		draw_rect(highlight_rect, Color(1.0, 1.0, 1.0, 0.2), true)

		# Soft glow around the bar when health is high
		if energy_ratio > 0.6:
			var glow_alpha = (energy_ratio - 0.6) * 0.3
			var glow_rect = Rect2(bar_pos - Vector2(2, 2), Vector2(fill_width + 4, bar_height + 4))
			draw_rect(glow_rect, Color(energy_color.r, energy_color.g, energy_color.b, glow_alpha), true)

func _draw_vision_cone(pos: Vector2, agent_rotation: float, alpha_mult: float = 1.0):
	"""Draw a torchlight-like vision cone showing the creature's field of view"""
	var start_angle = agent_rotation - VISION_ARC / 2.0

	# Draw layered glow cone for soft torchlight effect
	# Outer edge (largest, most transparent)
	_draw_vision_layer(pos, start_angle, VISION_RANGE * 1.1, PALETTE.vision_edge, alpha_mult * 0.5)
	# Mid layer
	_draw_vision_layer(pos, start_angle, VISION_RANGE * 0.9, PALETTE.vision_mid, alpha_mult * 0.7)
	# Core (brightest)
	_draw_vision_layer(pos, start_angle, VISION_RANGE * 0.7, PALETTE.vision_core, alpha_mult)

	# Draw individual vision rays
	for i in range(VISION_RAY_COUNT):
		var ray_angle = start_angle + (float(i) / float(VISION_RAY_COUNT - 1)) * VISION_ARC
		var ray_dir = Vector2(cos(ray_angle), sin(ray_angle))
		var ray_end = pos + ray_dir * VISION_RANGE

		# Draw ray with gradient fade
		var ray_color = Color(
			PALETTE.vision_ray.r,
			PALETTE.vision_ray.g,
			PALETTE.vision_ray.b,
			PALETTE.vision_ray.a * alpha_mult
		)

		# Soft ray line (thicker, more transparent first)
		draw_line(pos, ray_end, Color(ray_color.r, ray_color.g, ray_color.b, ray_color.a * 0.3), 3.0)
		draw_line(pos, ray_end, ray_color, 1.0)

		# Small glow at ray end
		var end_glow_color = Color(PALETTE.vision_core.r, PALETTE.vision_core.g, PALETTE.vision_core.b, 0.15 * alpha_mult)
		draw_circle(ray_end, 3.0, end_glow_color)

func _draw_vision_layer(pos: Vector2, start_angle: float, range_dist: float, color: Color, alpha_mult: float):
	"""Draw a single layer of the vision cone"""
	var points = PackedVector2Array()
	points.append(pos)

	# Create arc points
	var arc_segments = 16
	for i in range(arc_segments + 1):
		var t = float(i) / float(arc_segments)
		var angle = start_angle + t * VISION_ARC
		var point = pos + Vector2(cos(angle), sin(angle)) * range_dist
		points.append(point)

	# Draw filled polygon with adjusted alpha
	var draw_color = Color(color.r, color.g, color.b, color.a * alpha_mult)
	draw_colored_polygon(points, draw_color)

# ═══════════════════════════════════════════════════════════════════════════════

# ═══════════════════════════════════════════════════════════════════════════════
# DECORATION DRAWING FUNCTIONS
# ═══════════════════════════════════════════════════════════════════════════════

func _draw_decorations():
	"""Draw all environmental decorations with natural grounding"""
	if not decorations_initialized and world_data:
		_init_decorations()

	# Draw in proper depth order
	for pond in ponds:
		_draw_pond(pond)

	for grass in grass_patches:
		_draw_grass_patch(grass)

	for flower in wild_flowers:
		_draw_wild_flower(flower)

	for tree in trees:
		_draw_tree(tree)

func _draw_pond(pond: Dictionary):
	"""Draw a natural pond with muddy banks and vegetation"""
	var pos = pond.pos
	var radius = pond.radius
	var seed_val = pond.shape_seed

	# Muddy bank (outer ring)
	var bank_points = PackedVector2Array()
	var segments = 28
	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 4 + seed_val, sin(angle) * 4)
		var r = radius * (1.25 + noise_val * 0.15)
		bank_points.append(pos + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(bank_points, Color(0.32, 0.26, 0.20, 0.6))

	# Wet mud ring
	var mud_points = PackedVector2Array()
	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 5 + seed_val, sin(angle) * 5)
		var r = radius * (1.1 + noise_val * 0.1)
		mud_points.append(pos + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(mud_points, Color(0.28, 0.22, 0.18, 0.7))

	# Water body
	var water_points = PackedVector2Array()
	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 5 + seed_val, sin(angle) * 5 + seed_val)
		var r = radius * (0.95 + noise_val * 0.1)
		water_points.append(pos + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(water_points, PALETTE.pond_shallow)

	# Deeper center
	var deep_points = PackedVector2Array()
	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 6 + seed_val * 2, sin(angle) * 6)
		var r = radius * (0.65 + noise_val * 0.1)
		deep_points.append(pos + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(deep_points, PALETTE.pond_deep)

	# Animated ripples
	var ripple_time = anim_time * 0.6 + pond.ripple_offset
	for ring in range(2):
		var ripple_phase = fmod(ripple_time + ring * 1.5, 3.0) / 3.0
		var ripple_radius = radius * 0.3 * (1.0 + ripple_phase * 1.5)
		var ripple_alpha = 0.3 * (1.0 - ripple_phase)
		if ripple_alpha > 0.02:
			draw_arc(pos, ripple_radius, 0, TAU, 24, Color(0.7, 0.85, 0.95, ripple_alpha), 1.5)

	# Highlight reflection
	var highlight_pos = pos + Vector2(-radius * 0.2, -radius * 0.15)
	draw_circle(highlight_pos, radius * 0.2, Color(0.8, 0.9, 1.0, 0.25))

	# Edge vegetation - small reeds/grass around pond
	for i in range(12):
		var angle = seed_val * 10 + i * 0.52
		var edge_dist = radius * (1.05 + noise.get_noise_1d(i * 10 + seed_val) * 0.15)
		var reed_base = pos + Vector2(cos(angle), sin(angle)) * edge_dist
		var reed_height = 8 + noise.get_noise_1d(i * 7) * 6
		var reed_sway = sin(anim_time * 1.2 + i) * 2
		var reed_top = reed_base + Vector2(reed_sway, -reed_height)
		draw_line(reed_base, reed_top, Color(0.3, 0.45, 0.28, 0.7), 2.0)
		draw_line(reed_base + Vector2(1, 0), reed_top + Vector2(reed_sway * 0.3, 2), Color(0.35, 0.5, 0.32, 0.5), 1.5)

func _draw_grass_patch(grass: Dictionary):
	"""Draw natural grass cluster with ground showing"""
	var base_pos = grass.pos
	var blade_count = grass.blade_count
	var max_height = grass.max_height
	var spread = grass.spread
	var sway = sin(anim_time * 1.8 + grass.sway_offset) * 2.5

	# Subtle dirt patch underneath
	draw_circle(base_pos, spread * 0.6, Color(0.30, 0.25, 0.20, 0.25))

	# Draw blades from back to front for depth
	for i in range(blade_count):
		var t = float(i) / float(blade_count)
		var angle_offset = grass.sway_offset * 10 + i * 0.8
		var blade_spread = spread * 0.4 * (0.3 + t * 0.7)
		var offset_x = cos(angle_offset) * blade_spread
		var offset_y = sin(angle_offset) * blade_spread * 0.3  # Flatten for perspective

		var blade_base = base_pos + Vector2(offset_x, offset_y)
		var blade_height = max_height * (0.5 + sin(i * 1.3) * 0.3 + t * 0.2)
		var blade_sway = sway * (0.6 + t * 0.4) * (0.8 + sin(i * 2.1) * 0.2)
		var blade_curve = cos(i * 0.7) * 3  # Natural curve variation

		# Blade control points for bezier-like curve
		var blade_mid = blade_base + Vector2(blade_sway * 0.4 + blade_curve * 0.5, -blade_height * 0.5)
		var blade_top = blade_base + Vector2(blade_sway + blade_curve, -blade_height)

		# Depth-based coloring (back blades darker)
		var depth_darken = t * 0.15
		var base_color = PALETTE.grass_dark.lerp(PALETTE.grass_base, t)
		var tip_color = PALETTE.grass_base.lerp(PALETTE.grass_light, t * 0.7)

		# Draw curved blade with thickness variation
		var thickness_base = 2.8 - t * 0.8
		var thickness_tip = 1.0

		# Shadow
		draw_line(blade_base + Vector2(1.5, 1), blade_top + Vector2(1.5, 1), Color(0, 0, 0, 0.08), thickness_base)

		# Main blade segments
		draw_line(blade_base, blade_mid, base_color, thickness_base)
		draw_line(blade_mid, blade_top, tip_color, thickness_tip)

func _draw_wild_flower(flower: Dictionary):
	"""Draw grounded flower with stem and leaves"""
	var pos = flower.pos
	var size = flower.size
	var sway = sin(anim_time * 2.2 + flower.sway_offset) * 1.5

	# Small dirt mound at base
	draw_circle(pos, size * 0.8, Color(0.32, 0.26, 0.20, 0.3))

	# Stem with curve
	var stem_height = size * 3
	var stem_mid = pos + Vector2(sway * 0.3, -stem_height * 0.5)
	var stem_top = pos + Vector2(sway * 0.8, -stem_height)

	# Stem shadow
	draw_line(pos + Vector2(1, 0.5), stem_top + Vector2(1, 0.5), Color(0, 0, 0, 0.1), 2)

	# Main stem
	draw_line(pos, stem_mid, PALETTE.grass_dark, 2.0)
	draw_line(stem_mid, stem_top, PALETTE.grass_base, 1.5)

	# Small leaves on stem
	var leaf_pos = pos + Vector2(sway * 0.15, -stem_height * 0.35)
	_draw_tiny_leaf(leaf_pos, size * 0.6, -0.4 + sway * 0.05)
	leaf_pos = pos + Vector2(sway * 0.25, -stem_height * 0.55)
	_draw_tiny_leaf(leaf_pos, size * 0.5, 0.5 + sway * 0.05)

	# Flower head
	var flower_pos = stem_top
	var petal_color: Color
	match flower.color_type:
		0: petal_color = PALETTE.flower_wild
		1: petal_color = PALETTE.flower_yellow
		2: petal_color = PALETTE.flower_blue
		_: petal_color = PALETTE.flower_wild

	# Petals with slight overlap
	var petal_count = 5
	for i in range(petal_count):
		var petal_angle = (float(i) / petal_count) * TAU - PI/2 + sin(anim_time * 0.5) * 0.1
		var petal_dist = size * 0.5
		var petal_pos = flower_pos + Vector2(cos(petal_angle), sin(petal_angle)) * petal_dist

		# Petal shadow
		draw_circle(petal_pos + Vector2(0.5, 0.5), size * 0.38, Color(0, 0, 0, 0.1))
		# Petal
		draw_circle(petal_pos, size * 0.4, petal_color)
		# Petal highlight
		draw_circle(petal_pos + Vector2(-size * 0.1, -size * 0.1), size * 0.15, Color(1, 1, 1, 0.25))

	# Flower center
	draw_circle(flower_pos, size * 0.32, Color(0.95, 0.8, 0.2))
	draw_circle(flower_pos, size * 0.18, Color(0.85, 0.6, 0.15))

func _draw_tiny_leaf(pos: Vector2, size: float, angle: float):
	"""Draw a small leaf for flower stems"""
	var leaf_dir = Vector2(cos(angle), sin(angle))
	var leaf_perp = Vector2(-leaf_dir.y, leaf_dir.x)

	var points = PackedVector2Array([
		pos,
		pos + leaf_dir * size * 0.5 + leaf_perp * size * 0.3,
		pos + leaf_dir * size,
		pos + leaf_dir * size * 0.5 - leaf_perp * size * 0.3,
	])
	draw_colored_polygon(points, PALETTE.grass_base.darkened(0.1))

func _draw_tree(tree: Dictionary):
	"""Draw a natural tree with proper grounding"""
	var pos = tree.pos
	var trunk_h = tree.trunk_height
	var canopy_r = tree.canopy_radius
	var sway = sin(anim_time * 0.7 + tree.sway_offset) * 1.5
	var tree_type = tree.type
	var seed = tree.sway_offset

	# === GROUND LAYER ===
	# Dirt mound at base
	var dirt_radius = canopy_r * 0.5
	_draw_dirt_mound(pos, dirt_radius, seed)

	# Small grass/undergrowth around base
	_draw_undergrowth(pos, dirt_radius, seed, sway)

	# === TRUNK ===
	var trunk_base = pos
	var trunk_top = pos + Vector2(sway * 0.2, -trunk_h)

	# Trunk is thicker at base, tapers up
	_draw_organic_trunk(trunk_base, trunk_top, trunk_h * 0.25, trunk_h * 0.12, seed)

	# === CANOPY ===
	var canopy_center = trunk_top + Vector2(sway * 0.4, -canopy_r * 0.5)

	match tree_type:
		0: _draw_natural_canopy(canopy_center, canopy_r, sway, seed)
		1: _draw_pine_tree(trunk_top, canopy_r * 1.3, sway, seed)
		2: _draw_bushy_canopy(canopy_center, canopy_r * 0.9, sway, seed)

func _draw_dirt_mound(pos: Vector2, radius: float, seed: float):
	"""Draw natural dirt patch at tree base"""
	# Outer dirt ring (lighter)
	var outer_points = PackedVector2Array()
	for i in range(16):
		var angle = (float(i) / 16) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 3 + seed * 10, sin(angle) * 3)
		var r = radius * (1.3 + noise_val * 0.2)
		outer_points.append(pos + Vector2(cos(angle), sin(angle) * 0.5) * r)  # Flattened oval
	draw_colored_polygon(outer_points, Color(0.28, 0.23, 0.18, 0.35))

	# Inner dirt (darker, richer)
	var inner_points = PackedVector2Array()
	for i in range(12):
		var angle = (float(i) / 12) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 4 + seed * 5, sin(angle) * 4)
		var r = radius * (0.8 + noise_val * 0.15)
		inner_points.append(pos + Vector2(cos(angle), sin(angle) * 0.4) * r)
	draw_colored_polygon(inner_points, Color(0.25, 0.20, 0.15, 0.5))

	# Root shadows radiating out
	for i in range(4):
		var root_angle = seed * 5 + i * 1.6
		var root_length = radius * (0.9 + sin(seed * 3 + i) * 0.3)
		var root_end = pos + Vector2(cos(root_angle), sin(root_angle) * 0.4) * root_length
		draw_line(pos, root_end, Color(0.22, 0.17, 0.12, 0.3), 3.0)

func _draw_undergrowth(pos: Vector2, radius: float, seed: float, sway: float):
	"""Draw small grass and plants around tree base"""
	var grass_count = 8
	for i in range(grass_count):
		var angle = seed * 7 + i * 0.8
		var dist = radius * (0.7 + sin(seed + i * 2) * 0.4)
		var grass_pos = pos + Vector2(cos(angle), sin(angle) * 0.5) * dist

		var grass_height = 6 + sin(seed * 3 + i) * 3
		var grass_sway = sway * 0.6 * (1 + sin(i) * 0.3)

		# 2-3 blades per cluster
		for j in range(2 + i % 2):
			var blade_offset = (j - 1) * 2
			var blade_base = grass_pos + Vector2(blade_offset, 0)
			var blade_top = blade_base + Vector2(grass_sway + j * 0.5, -grass_height * (0.8 + j * 0.1))

			var blade_color = PALETTE.grass_dark if j == 0 else PALETTE.grass_base
			draw_line(blade_base, blade_top, blade_color, 1.8 - j * 0.3)

func _draw_organic_trunk(base: Vector2, top: Vector2, base_width: float, top_width: float, seed: float):
	"""Draw a natural trunk shape with proper perspective"""
	# Build trunk polygon
	var trunk_points = PackedVector2Array()

	# Left side (base to top)
	trunk_points.append(base + Vector2(-base_width, 0))
	trunk_points.append(base + Vector2(-base_width * 0.9, -(top.y - base.y) * 0.3))
	trunk_points.append(top + Vector2(-top_width * 1.1, 0))

	# Top curve
	trunk_points.append(top)

	# Right side (top to base)
	trunk_points.append(top + Vector2(top_width * 1.1, 0))
	trunk_points.append(base + Vector2(base_width * 0.9, -(top.y - base.y) * 0.3))
	trunk_points.append(base + Vector2(base_width, 0))

	# Shadow
	var shadow_points = PackedVector2Array()
	for p in trunk_points:
		shadow_points.append(p + Vector2(3, 3))
	draw_colored_polygon(shadow_points, Color(0, 0, 0, 0.15))

	# Main trunk
	draw_colored_polygon(trunk_points, PALETTE.tree_trunk_dark)

	# Bark highlight on left side
	var highlight_points = PackedVector2Array([
		base + Vector2(-base_width * 0.7, -2),
		top + Vector2(-top_width * 0.5, 2),
		top + Vector2(-top_width * 0.1, 2),
		base + Vector2(-base_width * 0.2, -2),
	])
	draw_colored_polygon(highlight_points, PALETTE.tree_trunk)

func _draw_natural_canopy(center: Vector2, radius: float, sway: float, seed: float):
	"""Draw organic, layered leaf canopy"""
	# Shadow underneath
	draw_circle(center + Vector2(4, 6), radius * 1.05, Color(0, 0, 0, 0.12))

	# Back layer (darkest)
	for i in range(6):
		var angle = seed * 5 + i * 1.05
		var offset = Vector2(cos(angle), sin(angle)) * radius * 0.35
		offset.y += radius * 0.15  # Push back layer down
		var blob_r = radius * (0.45 + sin(seed + i) * 0.1)
		draw_circle(center + offset, blob_r, PALETTE.tree_leaves_dark)

	# Middle layer
	for i in range(8):
		var angle = seed * 3 + i * 0.78
		var offset = Vector2(cos(angle), sin(angle)) * radius * 0.25
		offset.x += sway * 0.3
		var blob_r = radius * (0.5 + sin(seed * 2 + i) * 0.12)
		draw_circle(center + offset, blob_r, PALETTE.tree_leaves)

	# Front highlights
	for i in range(5):
		var angle = seed * 7 + i * 1.25 - 0.3
		var offset = Vector2(cos(angle), sin(angle)) * radius * 0.3
		offset.y -= radius * 0.15  # Bring forward
		offset.x += sway * 0.5
		var blob_r = radius * (0.35 + sin(seed + i * 2) * 0.08)
		draw_circle(center + offset, blob_r, PALETTE.tree_leaves_light)

	# Top highlight accent
	draw_circle(center + Vector2(-radius * 0.15 + sway * 0.3, -radius * 0.25), radius * 0.25, PALETTE.tree_leaves_light.lightened(0.1))

func _draw_pine_tree(trunk_top: Vector2, height: float, sway: float, seed: float):
	"""Draw a natural pine/conifer tree"""
	var layers = 5
	var base_width = height * 0.55

	# Draw from bottom to top
	for layer in range(layers):
		var layer_t = float(layer) / float(layers)
		var layer_y = trunk_top.y - height * layer_t * 0.85
		var layer_width = base_width * (1.0 - layer_t * 0.75)
		var layer_sway = sway * (1.0 - layer_t * 0.6)
		var layer_x = trunk_top.x + layer_sway

		# Branch droop at edges
		var droop = 4 * (1 - layer_t)

		var points = PackedVector2Array([
			Vector2(layer_x - layer_width * 0.5, layer_y + droop),
			Vector2(layer_x, layer_y - height * 0.22),
			Vector2(layer_x + layer_width * 0.5, layer_y + droop),
		])

		# Shadow for bottom layer
		if layer == 0:
			var shadow_pts = PackedVector2Array()
			for p in points:
				shadow_pts.append(p + Vector2(3, 4))
			draw_colored_polygon(shadow_pts, Color(0, 0, 0, 0.12))

		# Color gradient (darker at bottom)
		var layer_color = PALETTE.tree_leaves_dark.lerp(PALETTE.tree_leaves, layer_t * 0.6)
		draw_colored_polygon(points, layer_color)

		# Snow/light tips on upper layers
		if layer > 2:
			var tip_pos = Vector2(layer_x, layer_y - height * 0.18)
			draw_circle(tip_pos, 3, PALETTE.tree_leaves_light)

func _draw_bushy_canopy(center: Vector2, radius: float, sway: float, seed: float):
	"""Draw a dense, bushy tree canopy"""
	# Shadow
	draw_circle(center + Vector2(3, 5), radius * 1.1, Color(0, 0, 0, 0.1))

	# Dense overlapping circles
	var blob_count = 12
	for i in range(blob_count):
		var t = float(i) / float(blob_count)
		var angle = seed * 4 + i * 0.52
		var dist = radius * 0.4 * (0.5 + t * 0.5)
		var offset = Vector2(cos(angle), sin(angle)) * dist
		offset.x += sway * (0.2 + t * 0.3)

		# Vary size and color by depth
		var blob_r = radius * (0.4 + sin(seed + i) * 0.15)
		var blob_color = PALETTE.tree_leaves_dark.lerp(PALETTE.tree_leaves_light, t * 0.8)

		draw_circle(center + offset, blob_r, blob_color)

	# Central mass
	draw_circle(center + Vector2(sway * 0.2, 0), radius * 0.5, PALETTE.tree_leaves)

	# Highlight spots
	for i in range(3):
		var angle = seed + i * 2.1
		var hpos = center + Vector2(cos(angle), sin(angle) - 0.3) * radius * 0.35
		draw_circle(hpos + Vector2(sway * 0.4, 0), radius * 0.18, PALETTE.tree_leaves_light)

# LAYER DRAWING FUNCTIONS
# ═══════════════════════════════════════════════════════════════════════════════

# LAYER DRAWING FUNCTIONS
# ═══════════════════════════════════════════════════════════════════════════════

func _draw_terrain_background():
	"""Draw natural terrain with grass, dirt patches, and texture"""
	var w = world_data.width
	var h = world_data.height

	# Base terrain layer - main grass color
	var rect = Rect2(-50, -50, w + 100, h + 100)
	draw_rect(rect, PALETTE.terrain_base, true)

	# Generate terrain variation using noise
	# Large-scale terrain patches (grass/dirt zones)
	var patch_size = 80.0
	for px in range(int(-50 / patch_size), int((w + 50) / patch_size) + 1):
		for py in range(int(-50 / patch_size), int((h + 50) / patch_size) + 1):
			var world_x = px * patch_size
			var world_y = py * patch_size

			# Use noise to determine patch type
			var n1 = noise.get_noise_2d(px * 2.5, py * 2.5)
			var n2 = noise.get_noise_2d(px * 1.2 + 100, py * 1.2 + 100)

			var patch_center = Vector2(world_x + patch_size/2, world_y + patch_size/2)
			var patch_radius = patch_size * (0.4 + abs(n2) * 0.3)

			if n1 > 0.2:
				# Light grass patch
				_draw_terrain_patch(patch_center, patch_radius, PALETTE.terrain_grass_light, n1 * 100)
			elif n1 < -0.2:
				# Darker grass/shadow
				_draw_terrain_patch(patch_center, patch_radius * 0.8, PALETTE.terrain_grass_dark, n1 * 100)
			elif n2 > 0.3:
				# Dirt patch
				_draw_terrain_patch(patch_center, patch_radius * 0.6, PALETTE.terrain_dirt, n2 * 100)

	# Medium-scale texture - scattered dirt and variation
	var detail_count = int((w * h) / 8000)
	for i in range(detail_count):
		var seed_x = fmod(i * 137.5 + 50, w)
		var seed_y = fmod(i * 89.3 + 30, h)
		var n = noise.get_noise_2d(seed_x * 0.05, seed_y * 0.05)

		if n > 0.1:
			# Small grass highlight
			var size = 15 + abs(n) * 20
			draw_circle(Vector2(seed_x, seed_y), size, Color(PALETTE.terrain_grass_light.r, PALETTE.terrain_grass_light.g, PALETTE.terrain_grass_light.b, 0.15))
		elif n < -0.15:
			# Small dirt spot
			var size = 10 + abs(n) * 15
			draw_circle(Vector2(seed_x, seed_y), size, Color(PALETTE.terrain_dirt.r, PALETTE.terrain_dirt.g, PALETTE.terrain_dirt.b, 0.2))

	# Small pebbles and stones scattered around
	var pebble_count = int((w * h) / 15000)
	for i in range(pebble_count):
		var px = fmod(i * 173.7 + 80, w)
		var py = fmod(i * 131.3 + 60, h)
		var n = noise.get_noise_2d(px * 0.1, py * 0.1)

		if abs(n) > 0.25:
			_draw_pebble(Vector2(px, py), 2 + abs(n) * 4, i * 0.1)

	# Moss patches near edges and in shadowy areas
	var moss_count = int((w * h) / 25000)
	for i in range(moss_count):
		var mx = fmod(i * 211.3 + 40, w)
		var my = fmod(i * 157.7 + 70, h)
		var n = noise.get_noise_2d(mx * 0.03, my * 0.03)

		if n > 0.2:
			_draw_moss_patch(Vector2(mx, my), 20 + n * 30, i * 0.5)

func _draw_terrain_patch(center: Vector2, radius: float, color: Color, seed: float):
	"""Draw an organic terrain patch with soft edges"""
	var points = PackedVector2Array()
	var segments = 16

	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 3 + seed, sin(angle) * 3 + seed)
		var r = radius * (0.7 + noise_val * 0.4)
		points.append(center + Vector2(cos(angle), sin(angle)) * r)

	if points.size() >= 3:
		# Soft outer glow
		var outer_points = PackedVector2Array()
		for p in points:
			outer_points.append(center + (p - center) * 1.3)
		var glow_color = Color(color.r, color.g, color.b, color.a * 0.3)
		draw_colored_polygon(outer_points, glow_color)

		# Main patch
		var main_color = Color(color.r, color.g, color.b, color.a * 0.5)
		draw_colored_polygon(points, main_color)

func _draw_pebble(pos: Vector2, size: float, seed: float):
	"""Draw a small stone/pebble"""
	var points = PackedVector2Array()
	var segments = 8

	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 2 + seed * 10, sin(angle) * 2)
		var r = size * (0.7 + noise_val * 0.4)
		points.append(pos + Vector2(cos(angle), sin(angle)) * r)

	if points.size() >= 3:
		# Shadow
		var shadow_points = PackedVector2Array()
		for p in points:
			shadow_points.append(p + Vector2(1, 1.5))
		draw_colored_polygon(shadow_points, Color(0, 0, 0, 0.15))

		# Stone body
		draw_colored_polygon(points, PALETTE.terrain_pebble)

		# Highlight
		draw_circle(pos + Vector2(-size * 0.2, -size * 0.2), size * 0.3, Color(1, 1, 1, 0.15))

func _draw_moss_patch(pos: Vector2, radius: float, seed: float):
	"""Draw a soft moss patch"""
	var points = PackedVector2Array()
	var segments = 12

	for i in range(segments):
		var angle = (float(i) / segments) * TAU
		var noise_val = noise.get_noise_2d(cos(angle) * 2 + seed, sin(angle) * 2)
		var r = radius * (0.6 + noise_val * 0.5)
		points.append(pos + Vector2(cos(angle), sin(angle)) * r)

	if points.size() >= 3:
		draw_colored_polygon(points, PALETTE.terrain_moss)

		# Inner darker moss
		var inner_points = PackedVector2Array()
		for p in points:
			inner_points.append(pos + (p - pos) * 0.5)
		var dark_moss = Color(PALETTE.terrain_moss.r * 0.8, PALETTE.terrain_moss.g * 0.85, PALETTE.terrain_moss.b * 0.8, PALETTE.terrain_moss.a * 0.7)
		draw_colored_polygon(inner_points, dark_moss)

func _draw_world_boundary():
	"""Draw world boundary with watercolor wash effect"""
	var w = world_data.width
	var h = world_data.height

	# Outer wash
	var wash_width = 15.0

	# Top edge wash
	for i in range(5):
		var alpha = 0.15 - i * 0.025
		draw_line(Vector2(-wash_width + i * 3, -wash_width + i * 3),
				  Vector2(w + wash_width - i * 3, -wash_width + i * 3),
				  Color(PALETTE.border_wash.r, PALETTE.border_wash.g, PALETTE.border_wash.b, alpha),
				  wash_width - i * 2)

	# Main border lines
	draw_line(Vector2(0, 0), Vector2(w, 0), PALETTE.border, 3.0)
	draw_line(Vector2(w, 0), Vector2(w, h), PALETTE.border, 3.0)
	draw_line(Vector2(w, h), Vector2(0, h), PALETTE.border, 3.0)
	draw_line(Vector2(0, h), Vector2(0, 0), PALETTE.border, 3.0)

func _draw_dust_particles():
	"""Draw floating dust particles"""
	for dust in dust_particles:
		var alpha = dust.alpha * (0.8 + sin(anim_time + dust.wobble_offset) * 0.2)
		var color = Color(PALETTE.dust.r, PALETTE.dust.g, PALETTE.dust.b, alpha)
		draw_circle(dust.pos, dust.size, color)

func _draw_spore_particles():
	"""Draw floating spore particles"""
	for spore in spore_particles:
		var pulse = (sin(anim_time * 2.0 + spore.pulse_offset) + 1.0) * 0.5
		var alpha = spore.alpha * (0.6 + pulse * 0.4)
		var color = Color(PALETTE.spore_particle.r, PALETTE.spore_particle.g, PALETTE.spore_particle.b, alpha)

		# Soft glow
		draw_circle(spore.pos, spore.size * 1.5, Color(color.r, color.g, color.b, alpha * 0.3))
		draw_circle(spore.pos, spore.size, color)

func _draw_obstacles():
	"""Draw obstacles as watercolor rocks"""
	for obstacle in world_data.obstacles:
		var rect = Rect2(obstacle.x, obstacle.y, obstacle.width, obstacle.height)
		# Use position as seed for consistent randomness
		var seed_val = (obstacle.x * 0.01 + obstacle.y * 0.007)
		_draw_watercolor_rock(rect, seed_val)

func _draw_food():
	"""Draw food with variety of types and shapes"""
	var idx = 0
	for food in food_data:
		var pos = Vector2(food.position[0], food.position[1])
		var pulse_offset = idx * 0.7  # Different phase for each food

		# Determine food type based on position (consistent per food item)
		var type_idx = int(abs(pos.x * 7 + pos.y * 13)) % food_types.size()
		var food_type = food_types[type_idx]

		_draw_varied_food(pos, food_type, pulse_offset)
		idx += 1

func _draw_varied_food(pos: Vector2, food_type: String, pulse_offset: float):
	"""Draw food with different shapes based on type"""
	var pulse = (sin(anim_time * 3.0 + pulse_offset) + 1.0) * 0.5
	var glow_intensity = 0.5 + pulse * 0.5
	var food_color = _get_food_color(food_type)

	match food_type:
		"berry":
			_draw_berry(pos, food_color, glow_intensity, pulse_offset)
		"citrus":
			_draw_citrus(pos, food_color, glow_intensity, pulse_offset)
		"grape":
			_draw_grape_cluster(pos, food_color, glow_intensity, pulse_offset)
		"leaf":
			_draw_leaf(pos, food_color, glow_intensity, pulse_offset)
		"mushroom":
			_draw_mushroom(pos, food_color, glow_intensity, pulse_offset)
		"flower":
			_draw_flower(pos, food_color, glow_intensity, pulse_offset)
		_:
			_draw_glowing_spore(pos, FOOD_RADIUS, pulse_offset)

func _draw_berry(pos: Vector2, color: Color, glow: float, _offset: float):
	"""Draw a plump berry"""
	var radius = FOOD_RADIUS * 1.1

	# Outer glow
	draw_circle(pos, radius * 2.2, Color(color.r, color.g, color.b, 0.1 * glow))
	draw_circle(pos, radius * 1.5, Color(color.r, color.g, color.b, 0.2 * glow))

	# Main berry body
	draw_circle(pos, radius, color)

	# Highlight shine
	var highlight_pos = pos + Vector2(-radius * 0.3, -radius * 0.3)
	draw_circle(highlight_pos, radius * 0.35, Color(1.0, 1.0, 1.0, 0.5))

	# Small stem
	var stem_end = pos + Vector2(0, -radius * 1.2)
	draw_line(pos + Vector2(0, -radius * 0.8), stem_end, Color(0.35, 0.50, 0.30), 1.5)

func _draw_citrus(pos: Vector2, color: Color, glow: float, _offset: float):
	"""Draw a citrus slice/wedge"""
	var radius = FOOD_RADIUS * 1.2

	# Glow
	draw_circle(pos, radius * 2.0, Color(color.r, color.g, color.b, 0.12 * glow))

	# Outer rind
	draw_circle(pos, radius, color.darkened(0.2))

	# Inner fruit
	draw_circle(pos, radius * 0.8, color)

	# Segment lines
	var segment_color = Color(1.0, 1.0, 1.0, 0.3)
	for i in range(6):
		var angle = i * TAU / 6.0
		var seg_end = pos + Vector2(cos(angle), sin(angle)) * radius * 0.7
		draw_line(pos, seg_end, segment_color, 1.0)

	# Center
	draw_circle(pos, radius * 0.15, Color(1.0, 1.0, 0.9, 0.6))

func _draw_grape_cluster(pos: Vector2, color: Color, glow: float, offset: float):
	"""Draw a small cluster of grapes"""
	var grape_radius = FOOD_RADIUS * 0.5

	# Glow around cluster
	draw_circle(pos, FOOD_RADIUS * 2.0, Color(color.r, color.g, color.b, 0.1 * glow))

	# Multiple small grapes in cluster
	var offsets = [
		Vector2(0, -grape_radius * 0.8),
		Vector2(-grape_radius * 0.9, grape_radius * 0.3),
		Vector2(grape_radius * 0.9, grape_radius * 0.3),
		Vector2(0, grape_radius * 1.0),
	]

	for i in range(offsets.size()):
		var grape_pos = pos + offsets[i]
		var grape_pulse = sin(anim_time * 2.5 + offset + i * 0.5) * 0.1
		var grape_r = grape_radius * (1.0 + grape_pulse)

		# Grape shadow
		draw_circle(grape_pos + Vector2(1, 1.5), grape_r, Color(0.0, 0.0, 0.0, 0.2))
		# Grape body
		draw_circle(grape_pos, grape_r, color)
		# Highlight
		draw_circle(grape_pos + Vector2(-grape_r * 0.3, -grape_r * 0.3), grape_r * 0.3, Color(1.0, 1.0, 1.0, 0.4))

func _draw_leaf(pos: Vector2, color: Color, glow: float, offset: float):
	"""Draw a nutritious leaf"""
	var size = FOOD_RADIUS * 1.3
	var wobble = sin(anim_time * 2.0 + offset) * 0.1

	# Glow
	draw_circle(pos, size * 1.8, Color(color.r, color.g, color.b, 0.1 * glow))

	# Leaf shape using polygon
	var points = PackedVector2Array()
	var leaf_segments = 12
	for i in range(leaf_segments):
		var t = float(i) / float(leaf_segments - 1)

		# Leaf curve shape
		var width_mod = sin(t * PI) * (1.0 + wobble)
		var leaf_width = size * 0.6 * width_mod
		var leaf_length = size * (t - 0.5) * 2.0

		points.append(pos + Vector2(leaf_width, leaf_length))

	# Return path
	for i in range(leaf_segments - 1, -1, -1):
		var t = float(i) / float(leaf_segments - 1)
		var width_mod = sin(t * PI) * (1.0 + wobble)
		var leaf_width = size * 0.6 * width_mod
		var leaf_length = size * (t - 0.5) * 2.0
		points.append(pos + Vector2(-leaf_width, leaf_length))

	if points.size() >= 3:
		# Shadow
		var shadow_points = PackedVector2Array()
		for p in points:
			shadow_points.append(p + Vector2(1.5, 2))
		draw_colored_polygon(shadow_points, Color(0.0, 0.0, 0.0, 0.2))

		# Leaf body
		draw_colored_polygon(points, color)

		# Center vein
		draw_line(pos + Vector2(0, -size), pos + Vector2(0, size), Color(0.25, 0.45, 0.25, 0.5), 1.5)

func _draw_mushroom(pos: Vector2, color: Color, glow: float, offset: float):
	"""Draw a cute mushroom"""
	var cap_radius = FOOD_RADIUS * 1.0
	var stem_height = FOOD_RADIUS * 0.8
	var stem_width = FOOD_RADIUS * 0.4
	var bounce = sin(anim_time * 3.0 + offset) * 1.5

	# Glow
	draw_circle(pos, cap_radius * 2.0, Color(color.r, color.g, color.b, 0.1 * glow))

	# Stem (positioned below cap)
	var stem_top = pos + Vector2(0, cap_radius * 0.3 + bounce)
	var stem_bottom = stem_top + Vector2(0, stem_height)

	# Stem shape
	var stem_points = PackedVector2Array([
		stem_top + Vector2(-stem_width, 0),
		stem_top + Vector2(stem_width, 0),
		stem_bottom + Vector2(stem_width * 1.2, 0),
		stem_bottom + Vector2(-stem_width * 1.2, 0),
	])
	draw_colored_polygon(stem_points, Color(0.92, 0.90, 0.85))

	# Cap (semi-circle on top)
	var cap_center = pos + Vector2(0, bounce)
	var cap_points = PackedVector2Array()
	for i in range(13):
		var angle = PI + (float(i) / 12.0) * PI
		cap_points.append(cap_center + Vector2(cos(angle), sin(angle)) * cap_radius)

	# Shadow
	var cap_shadow = PackedVector2Array()
	for p in cap_points:
		cap_shadow.append(p + Vector2(1, 2))
	draw_colored_polygon(cap_shadow, Color(0.0, 0.0, 0.0, 0.2))

	# Cap body
	draw_colored_polygon(cap_points, color)

	# Spots on cap
	var spot_color = Color(1.0, 1.0, 0.95, 0.7)
	draw_circle(cap_center + Vector2(-cap_radius * 0.4, -cap_radius * 0.3), cap_radius * 0.15, spot_color)
	draw_circle(cap_center + Vector2(cap_radius * 0.3, -cap_radius * 0.4), cap_radius * 0.12, spot_color)
	draw_circle(cap_center + Vector2(0, -cap_radius * 0.6), cap_radius * 0.1, spot_color)

func _draw_flower(pos: Vector2, color: Color, glow: float, offset: float):
	"""Draw a pretty flower"""
	var petal_radius = FOOD_RADIUS * 0.7
	var petal_count = 5
	var rotation_anim = anim_time * 0.3 + offset

	# Glow
	draw_circle(pos, FOOD_RADIUS * 2.2, Color(color.r, color.g, color.b, 0.12 * glow))

	# Petals
	for i in range(petal_count):
		var angle = rotation_anim + (float(i) / petal_count) * TAU
		var petal_center = pos + Vector2(cos(angle), sin(angle)) * petal_radius * 0.8

		# Each petal is an ellipse shape
		var petal_points = PackedVector2Array()
		for j in range(12):
			var petal_angle = (float(j) / 12.0) * TAU
			var px = cos(petal_angle) * petal_radius * 0.5
			var py = sin(petal_angle) * petal_radius * 0.9

			# Rotate petal to face outward
			var rotated_x = px * cos(angle) - py * sin(angle)
			var rotated_y = px * sin(angle) + py * cos(angle)
			petal_points.append(petal_center + Vector2(rotated_x, rotated_y))

		if petal_points.size() >= 3:
			# Petal shadow
			var shadow_points = PackedVector2Array()
			for p in petal_points:
				shadow_points.append(p + Vector2(1, 1.5))
			draw_colored_polygon(shadow_points, Color(0.0, 0.0, 0.0, 0.15))
			# Petal
			draw_colored_polygon(petal_points, color)

	# Flower center
	draw_circle(pos, petal_radius * 0.5, Color(1.0, 0.85, 0.3))  # Yellow center
	draw_circle(pos, petal_radius * 0.25, Color(1.0, 0.65, 0.2))  # Darker center

func _draw_eating_particles():
	"""Draw the burst particles when food is eaten"""
	for particle in eating_particles:
		var alpha = particle.life * particle.color.a
		var size = particle.size * (0.5 + particle.life * 0.5)  # Shrink as they fade

		# Outer glow
		var glow_color = Color(particle.color.r, particle.color.g, particle.color.b, alpha * 0.3)
		draw_circle(particle.pos, size * 2.0, glow_color)

		# Main particle
		var main_color = Color(particle.color.r, particle.color.g, particle.color.b, alpha)
		draw_circle(particle.pos, size, main_color)

		# Bright core
		var core_color = Color(1.0, 1.0, 1.0, alpha * 0.5)
		draw_circle(particle.pos, size * 0.4, core_color)

func _draw_predators():
	"""Draw predators as menacing red hunters"""
	for predator in predators_data:
		if not predator.has("position"):
			continue

		var pos = Vector2(predator.position[0], predator.position[1])
		var radius = predator.radius if predator.has("radius") else 8.0

		# Menacing aura - pulsing red glow
		var pulse = (sin(anim_time * 4.0 + pos.x * 0.01) + 1.0) * 0.5
		var aura_radius = radius * (2.5 + pulse * 0.8)
		draw_circle(pos, aura_radius, Color(PALETTE.predator_glow.r, PALETTE.predator_glow.g, PALETTE.predator_glow.b, 0.15 + pulse * 0.1))
		draw_circle(pos, aura_radius * 0.7, Color(PALETTE.predator_glow.r, PALETTE.predator_glow.g, PALETTE.predator_glow.b, 0.2 + pulse * 0.1))

		# Shadow
		draw_circle(pos + Vector2(2, 3), radius, Color(0.0, 0.0, 0.0, 0.3))

		# Main body - spiky/angular shape for menacing look
		var body_points = PackedVector2Array()
		var spike_count = 8
		for i in range(spike_count):
			var angle = (float(i) / spike_count) * TAU
			# Alternate between spikes and indents for jagged look
			var spike_mod = 1.0 if i % 2 == 0 else 0.7
			var wobble = sin(anim_time * 3.0 + i * 0.5) * 0.05
			var point_radius = radius * (spike_mod + wobble)
			body_points.append(pos + Vector2(cos(angle), sin(angle)) * point_radius)

		draw_colored_polygon(body_points, PALETTE.predator_core)

		# Inner darker core
		var inner_radius = radius * 0.6
		draw_circle(pos, inner_radius, PALETTE.predator_core.darkened(0.3))

		# Glowing eyes - calculate look direction from velocity
		var vel = Vector2.ZERO
		if predator.has("velocity"):
			vel = Vector2(predator.velocity[0], predator.velocity[1])
		var look_dir = vel.normalized() if vel.length() > 0.1 else Vector2(1, 0)

		var eye_radius = radius * 0.25
		var eye_offset = radius * 0.3
		var perp = Vector2(-look_dir.y, look_dir.x)

		var eye1_pos = pos + look_dir * eye_offset * 0.3 + perp * eye_offset * 0.7
		var eye2_pos = pos + look_dir * eye_offset * 0.3 - perp * eye_offset * 0.7

		# Eye glow
		draw_circle(eye1_pos, eye_radius * 1.5, Color(PALETTE.predator_eye.r, PALETTE.predator_eye.g, PALETTE.predator_eye.b, 0.4))
		draw_circle(eye2_pos, eye_radius * 1.5, Color(PALETTE.predator_eye.r, PALETTE.predator_eye.g, PALETTE.predator_eye.b, 0.4))

		# Eye whites (yellow/orange)
		draw_circle(eye1_pos, eye_radius, PALETTE.predator_eye)
		draw_circle(eye2_pos, eye_radius, PALETTE.predator_eye)

		# Pupils - slit-like for predatory look
		var pupil_offset = look_dir * eye_radius * 0.2
		draw_circle(eye1_pos + pupil_offset, eye_radius * 0.5, PALETTE.predator_pupil)
		draw_circle(eye2_pos + pupil_offset, eye_radius * 0.5, PALETTE.predator_pupil)

		# Eye highlight
		var highlight_offset = Vector2(-eye_radius * 0.3, -eye_radius * 0.3)
		draw_circle(eye1_pos + highlight_offset, eye_radius * 0.2, Color(1.0, 1.0, 1.0, 0.7))
		draw_circle(eye2_pos + highlight_offset, eye_radius * 0.2, Color(1.0, 1.0, 1.0, 0.7))

func _draw_agents():
	"""Draw agents as blob creatures with eyes"""
	for agent in agents_data:
		if not agent.has("position"):
			continue

		var pos = Vector2(agent.position[0], agent.position[1])
		var color = _parse_color(agent.color)
		var is_selected = (agent.id == selected_agent_id)
		var agent_scale = _get_agent_scale(agent)
		var radius = AGENT_BASE_RADIUS * agent_scale

		# Modify color based on energy (darker/grayer when low energy)
		var energy_ratio = agent.energy / agent.max_energy
		var vitality = 0.5 + energy_ratio * 0.5
		color = color.lerp(Color(0.3, 0.3, 0.35), 1.0 - vitality)

		# Draw vision cone (torchlight effect)
		if is_selected:
			# Full visibility for selected agent
			_draw_vision_cone(pos, agent.rotation, 1.0)
		elif SHOW_ALL_VISION:
			# Subtle vision for all agents if enabled
			_draw_vision_cone(pos, agent.rotation, 0.3)

		# Selection glow
		if is_selected:
			var pulse = (sin(anim_time * 4.0) + 1.0) * 0.5
			var glow_radius = radius * (1.8 + pulse * 0.4)
			_draw_soft_circle(pos, glow_radius, PALETTE.selection_glow, 4)

			# Selection ring
			var ring_radius = radius + 5 + pulse * 3
			draw_arc(pos, ring_radius, 0, TAU, 32, PALETTE.selection_ring, 2.5)

			selected_agent_data = agent

		# Draw creature body
		var seed_offset = hash(agent.id) % 1000 * 0.001  # Unique shape per agent
		_draw_organic_blob(pos, radius, color, seed_offset * 100)

		# Draw eyes
		var look_dir = Vector2(cos(agent.rotation), sin(agent.rotation))
		var eye_radius = radius * 0.28
		var eye_offset = radius * 0.35

		# Two eyes positioned based on facing direction
		var perp = Vector2(-look_dir.y, look_dir.x)  # Perpendicular to look direction
		var eye1_pos = pos + look_dir * eye_offset * 0.5 + perp * eye_offset * 0.6
		var eye2_pos = pos + look_dir * eye_offset * 0.5 - perp * eye_offset * 0.6

		_draw_creature_eye(eye1_pos, eye_radius, look_dir)
		_draw_creature_eye(eye2_pos, eye_radius, look_dir)

		# Draw health bar above creature
		_draw_health_bar(pos, radius, energy_ratio)

func _get_agent_scale(agent) -> float:
	"""Calculate agent scale based on age (bigger = older)"""
	var age = agent.age if agent.has("age") else 0
	var maturity = clamp(float(age) / 300.0, 0.0, 1.0)  # Fully grown at ~5 seconds
	return lerp(AGENT_MIN_SCALE, AGENT_MAX_SCALE, maturity)

func _parse_color(hex_color: String) -> Color:
	"""Parse hex color string to Color"""
	if hex_color.begins_with("#"):
		hex_color = hex_color.substr(1)

	if hex_color.length() == 6:
		var r = ("0x" + hex_color.substr(0, 2)).hex_to_int() / 255.0
		var g = ("0x" + hex_color.substr(2, 2)).hex_to_int() / 255.0
		var b = ("0x" + hex_color.substr(4, 2)).hex_to_int() / 255.0
		return Color(r, g, b)

	return Color(0.6, 0.6, 0.6)  # Fallback gray
