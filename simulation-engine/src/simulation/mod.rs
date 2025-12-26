use crate::agent::{Agent, Food, Predator};
use crate::ai::python_bridge::with_brain_manager;
use crate::world::World;
use nalgebra::Vector2;
use rand::Rng;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::Arc;

const TICK_RATE: f32 = 60.0; // 60 ticks per second
const DT: f32 = 1.0 / TICK_RATE;
const ENERGY_DEPLETION_RATE: f32 = 0.04; // ~2.4/sec base - agents need time to find food AND mates
const MOVEMENT_ENERGY_COST: f32 = 0.0005; // Movement cost per unit speed
const BASE_FOOD_SPAWN_RATE: f32 = 0.35; // Slightly higher for larger world
const MAX_FOOD: usize = 450; // Scaled for 1500x1500 world (was 200 for 1000x1000)
const MAX_POPULATION: usize = 200; // Hard cap (scaled from 100)

// Dynamic carrying capacity system
const CARRYING_CAPACITY: usize = 100; // Target sustainable population (scaled from 50)
const CAPACITY_SOFT_LIMIT: usize = 100; // Reproduction slows above this
const CAPACITY_HARD_LIMIT: usize = 200; // Reproduction nearly stops above this

// =============================================================================
// LIFE CYCLE CONSTANTS - Age-based mechanics for realistic life simulation
// =============================================================================

// Age thresholds (in ticks, 60 ticks = 1 second)
const MIN_REPRODUCTION_AGE: u32 = 90; // 1.5 sec - must survive before reproducing
const MAX_REPRODUCTION_AGE: u32 = 2700; // 45 sec - fertility window ends
const PRIME_AGE_END: u32 = 600; // 10 sec - peak energy absorption ends
const SENESCENCE_AGE_START: u32 = 3600; // 60 sec - accelerated aging begins
const DEEP_SENESCENCE_AGE: u32 = 4200; // 70 sec - severe aging

// Senescence (accelerated energy depletion in old age)
const SENESCENCE_DEPLETION_MULTIPLIER: f32 = 1.5; // 50% faster energy drain
const DEEP_SENESCENCE_MULTIPLIER: f32 = 2.0; // 100% faster (double drain)

// Predator system
const INITIAL_PREDATORS: usize = 4; // Start with 4 predators for 1500x1500 world
const PREDATOR_DAMAGE: f32 = 50.0; // Energy drain on contact (survivable if healthy)

/// Simulation control state (thread-safe)
#[derive(Clone)]
pub struct SimulationControl {
    pub paused: Arc<AtomicBool>,
    pub speed: Arc<AtomicU32>, // Speed multiplier * 100 (e.g., 100 = 1x, 200 = 2x)
}

impl SimulationControl {
    pub fn new() -> Self {
        Self {
            paused: Arc::new(AtomicBool::new(false)),
            speed: Arc::new(AtomicU32::new(100)), // 1x speed
        }
    }

    pub fn is_paused(&self) -> bool {
        self.paused.load(Ordering::Relaxed)
    }

    pub fn set_paused(&self, paused: bool) {
        self.paused.store(paused, Ordering::Relaxed);
    }

    pub fn toggle_pause(&self) -> bool {
        let was_paused = self.paused.fetch_xor(true, Ordering::Relaxed);
        !was_paused
    }

    pub fn get_speed(&self) -> f32 {
        self.speed.load(Ordering::Relaxed) as f32 / 100.0
    }

    pub fn set_speed(&self, speed: f32) {
        let speed = (speed * 100.0).clamp(25.0, 2000.0) as u32; // 0.25x to 20x
        self.speed.store(speed, Ordering::Relaxed);
    }

    pub fn speed_up(&self) {
        let current = self.speed.load(Ordering::Relaxed);
        // Accelerate faster at higher speeds
        let increment = if current >= 400 { 100 } else { 25 };
        let new_speed = (current + increment).min(2000); // Max 20x
        self.speed.store(new_speed, Ordering::Relaxed);
    }

    pub fn slow_down(&self) {
        let current = self.speed.load(Ordering::Relaxed);
        // Decelerate faster at higher speeds
        let decrement = if current > 400 { 100 } else { 25 };
        let new_speed = current.saturating_sub(decrement).max(25); // Min 0.25x
        self.speed.store(new_speed, Ordering::Relaxed);
    }
}

impl Default for SimulationControl {
    fn default() -> Self {
        Self::new()
    }
}

/// Stores an elite genome with its fitness score for the archive
#[derive(Debug, Clone)]
pub struct EliteGenome {
    pub fitness: f32,
    pub generation: u32,
    pub genome: Vec<f32>,
}

/// Hall of Fame entry - preserves best genome IDs across extinctions
#[derive(Debug, Clone)]
pub struct HallOfFameEntry {
    pub genome_id: i32,
    pub fitness: f32,
    pub generation: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SimulationState {
    pub tick: u64,
    pub world: World,
    pub agents: HashMap<String, Agent>,
    pub food: HashMap<String, Food>,
    pub predators: HashMap<String, Predator>,
    pub statistics: Statistics,
    #[serde(skip)]
    elite_archive: Vec<EliteGenome>,
    #[serde(skip)]
    hall_of_fame: Vec<HallOfFameEntry>,
    #[serde(skip)]
    pub eval_mode: bool, // When true, reproduction is disabled
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Statistics {
    pub population: usize,
    pub avg_fitness: f32, // Average across ALL agents (misleading due to newborns)
    pub avg_fitness_mature: f32, // Average for agents age > 60 ticks (more meaningful)
    pub max_fitness: f32, // Best performing individual agent
    pub avg_generation: f32,
    pub max_generation: u32,
    pub births_this_period: u32, // Cumulative over logging period (60 ticks)
    pub deaths_this_period: u32, // Cumulative over logging period (60 ticks)
    pub total_ticks: u64,
    pub mature_population: usize, // Count of agents age > 60 ticks
    pub avg_age: f32,             // Average age of all agents
    pub max_age: u32,             // Oldest agent age
    pub avg_offspring_count: f32, // Average reproductive success
    // Life cycle statistics
    pub youth_count: usize,     // Age < 90 ticks
    pub prime_count: usize,     // Age 90-600 ticks
    pub mature_count: usize,    // Age 600-2400 ticks (still fertile)
    pub elder_count: usize,     // Age 2400-3600 ticks (post-fertile)
    pub senescent_count: usize, // Age 3600+ ticks (accelerated aging)
    pub avg_metabolism: f32,    // Average metabolism trait
    pub unique_lineages: u32,   // Number of distinct genetic lineages
}

impl SimulationState {
    pub fn new(world_width: f32, world_height: f32, _initial_agents: usize) -> Self {
        use crate::ai::python_bridge::with_brain_manager;

        let mut state = Self {
            tick: 0,
            world: World::new(world_width, world_height),
            agents: HashMap::new(),
            food: HashMap::new(),
            predators: HashMap::new(),
            statistics: Statistics::default(),
            elite_archive: Vec::new(),
            hall_of_fame: Vec::new(),
            eval_mode: false,
        };

        // Add obstacles - scaled for 1500x1500 world
        // More obstacles create interesting terrain but still allow navigation
        // Positions scaled ~1.5x from original 1000x1000 layout

        // Original 4 obstacles (scaled positions)
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(375.0, 375.0, 100.0, 100.0));
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(975.0, 525.0, 120.0, 80.0));
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(525.0, 975.0, 100.0, 100.0));
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(1050.0, 1050.0, 80.0, 120.0));

        // New obstacles for larger world variety
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(150.0, 750.0, 70.0, 150.0)); // Tall left
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(750.0, 150.0, 150.0, 70.0)); // Wide top
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(1200.0, 400.0, 90.0, 90.0)); // Right side
        state
            .world
            .add_obstacle(crate::world::Obstacle::new(400.0, 1200.0, 90.0, 90.0)); // Bottom side

        // Initialize NEAT population
        with_brain_manager(|manager| {
            let _ = manager.initialize_population();
        });

        // Get genome IDs from NEAT and create agents for each
        let genome_ids: Vec<i32> =
            with_brain_manager(|manager| manager.get_genome_ids().unwrap_or_default());

        for genome_id in genome_ids {
            let id = format!("genome_{}", genome_id);
            let position = state.random_valid_position();
            let mut agent = Agent::new(id.clone(), position, 0);
            agent.genome_id = Some(genome_id); // Track which genome this agent uses
            state.agents.insert(id, agent);
        }

        println!(
            "NEAT: Initialized {} agents from population",
            state.agents.len()
        );

        // Spawn initial food - MORE food for easier early survival
        for i in 0..100 {
            state.spawn_food(format!("food_{}", i));
        }

        // Spawn predators - moving threats that hunt agents
        for i in 0..INITIAL_PREDATORS {
            let id = format!("predator_{}", i);
            let position = state.random_valid_position();
            let predator = Predator::new(id.clone(), position);
            state.predators.insert(id, predator);
        }
        println!("Spawned {} predators", INITIAL_PREDATORS);

        state
    }

    /// Main simulation tick - updates all entities
    pub fn tick(&mut self) {
        self.tick += 1;

        // Update all agents
        self.update_agents();

        // Update predators (chase agents or wander)
        self.update_predators();

        // Handle collisions (agent-food, agent-obstacle, agent-predator)
        self.handle_collisions();

        // Handle predator-agent collisions (energy drain)
        self.handle_predator_attacks();

        // Handle sexual reproduction (continuous natural selection)
        // Requires male + female collision, offspring get crossover genomes
        // This is how brains evolve - through natural selection with genetic mixing
        self.handle_mating();

        // Remove dead agents (energy depleted)
        // Their genomes are also removed from memory
        self.remove_dead_agents();

        // Respawn if population is critically low (extinction prevention)
        // This is a safety net, not the main evolution driver
        self.respawn_if_extinct();

        // Spawn new food
        self.spawn_food_randomly();

        // Update statistics
        self.update_statistics();
    }

    /// Respawn agents if population is critically low
    /// Uses learning from survivors and hall of fame - never loses progress
    /// Injects fresh random genomes when genetic diversity is too low
    fn respawn_if_extinct(&mut self) {
        use crate::ai::python_bridge::with_brain_manager;

        const EXTINCTION_THRESHOLD: usize = 20;
        const RESPAWN_COUNT: usize = 80;
        const MIN_DIVERSITY_THRESHOLD: f32 = 0.15; // Below this, inject fresh random genomes
        const FRESH_GENOME_RATIO: f32 = 0.3; // 30% of respawns are fresh random if low diversity

        if self.agents.len() >= EXTINCTION_THRESHOLD {
            return; // Population is healthy, no intervention needed
        }

        // Check genetic diversity
        let diversity: f32 =
            with_brain_manager(|manager| manager.get_genetic_diversity().unwrap_or(0.0));
        let num_lineages: i32 =
            with_brain_manager(|manager| manager.get_unique_lineages().unwrap_or(1));

        let low_diversity = diversity < MIN_DIVERSITY_THRESHOLD || num_lineages < 3;

        // Collect all available parent genome IDs (from survivors)
        // Filter out genomes that no longer exist in NEAT population
        let survivor_genome_ids: Vec<i32> = self
            .agents
            .values()
            .filter_map(|a| a.genome_id)
            .filter(|&gid| {
                with_brain_manager(|manager| manager.genome_exists(gid).unwrap_or(false))
            })
            .collect();

        // Collect hall of fame genome IDs (filter for existing genomes)
        let hof_genome_ids: Vec<i32> = self
            .hall_of_fame
            .iter()
            .map(|e| e.genome_id)
            .filter(|&gid| {
                with_brain_manager(|manager| manager.genome_exists(gid).unwrap_or(false))
            })
            .collect();

        // Determine source of genetic material
        let (source_name, source_ids): (&str, Vec<i32>) = if !survivor_genome_ids.is_empty() {
            ("survivors", survivor_genome_ids)
        } else if !hof_genome_ids.is_empty() {
            ("hall of fame", hof_genome_ids)
        } else {
            ("random (no learned genomes)", vec![])
        };

        // Population is critically low - respawn to prevent extinction
        let agents_to_spawn = RESPAWN_COUNT - self.agents.len();
        let mut rng = rand::thread_rng();
        let mut fresh_count = 0;
        let mut cloned_count = 0;

        for _ in 0..agents_to_spawn {
            let id = format!("respawn_{}_{}", self.tick, rng.gen::<u32>());
            let position = self.random_valid_position();

            // Create new agent
            let mut agent = Agent::new(id.clone(), position, 0);
            agent.energy = 100.0; // Full energy for fresh start

            // Decide whether to inject fresh random genome (for diversity) or clone from parent
            let inject_fresh = low_diversity && rng.gen::<f32>() < FRESH_GENOME_RATIO;

            let genome_id = if inject_fresh || source_ids.is_empty() {
                // Create fresh random genome to inject new genetic material
                fresh_count += 1;
                with_brain_manager(|manager| manager.create_offspring_genome(-1).ok())
            } else {
                // Clone from existing parent
                cloned_count += 1;
                let parent_idx = rng.gen_range(0..source_ids.len());
                let parent_id = source_ids[parent_idx];
                with_brain_manager(|manager| manager.create_offspring_genome(parent_id).ok())
            };

            agent.genome_id = genome_id;
            self.agents.insert(id, agent);
        }

        if agents_to_spawn > 0 {
            let diversity_status = if low_diversity {
                format!(
                    " [LOW DIVERSITY: {:.2}, {} lineages - injecting fresh genes]",
                    diversity, num_lineages
                )
            } else {
                format!(" [diversity: {:.2}, {} lineages]", diversity, num_lineages)
            };
            println!(
                "[Tick {}] Population low ({})! Respawned {} agents ({} cloned, {} fresh) from {}.{}",
                self.tick,
                self.agents.len() - agents_to_spawn,
                agents_to_spawn,
                cloned_count,
                fresh_count,
                source_name,
                diversity_status
            );
        }
    }

    /// Reset period-based statistics (call after logging)
    pub fn reset_period_stats(&mut self) {
        self.statistics.births_this_period = 0;
        self.statistics.deaths_this_period = 0;
    }

    fn update_agents(&mut self) {
        use crate::ai::python_bridge::with_brain_manager;

        // Collect all entities for vision raycasting
        let agent_refs: Vec<&Agent> = self.agents.values().collect();
        let food_refs: Vec<&Food> = self.food.values().collect();
        let predator_refs: Vec<&Predator> = self.predators.values().collect();

        // Collect vision data and genome IDs for all agents
        let mut agent_data: Vec<(String, Option<i32>, Vec<f32>, f32, f32, f32)> = Vec::new();

        for agent in agent_refs.iter() {
            // Cast vision rays (now includes predators)
            let rays = agent.cast_vision_rays(&self.world, &agent_refs, &food_refs, &predator_refs, 8);
            let sensor_data = agent.get_sensor_data(&rays);

            agent_data.push((
                agent.id.clone(),
                agent.genome_id,
                sensor_data,
                agent.energy,
                agent.velocity.x,
                agent.velocity.y,
            ));
        }

        // Get movement decisions using NEAT genomes
        let movements: Vec<(f32, f32)> = agent_data
            .iter()
            .map(|(_, genome_id, sensors, energy, vx, vy)| {
                if let Some(gid) = genome_id {
                    with_brain_manager(|manager| {
                        manager
                            .think_neat(*gid, sensors, *energy, *vx, *vy)
                            .unwrap_or((0.0, 0.0))
                    })
                } else {
                    (0.0, 0.0)
                }
            })
            .collect();

        // Apply movement decisions
        let mut rng = rand::thread_rng();
        for (agent, (move_x, move_y)) in self.agents.values_mut().zip(movements.iter()) {
            // Set velocity based on neural network output
            // Outputs are in range [-1, 1], scale to max_speed

            // Exploration noise decays based on LINEAGE DEPTH (true evolutionary progress)
            // and CURRENT FITNESS (agents that have found food earn less noise)
            // This ensures noise reduction is EARNED, not just inherited
            let lineage_factor = 1.0 / (1.0 + agent.lineage_depth as f32 * 0.05);
            let fitness_factor = 1.0 / (1.0 + agent.fitness * 0.01);
            let noise_scale = 0.15 * lineage_factor * fitness_factor;
            let noise_x: f32 = rng.gen_range(-noise_scale..noise_scale);
            let noise_y: f32 = rng.gen_range(-noise_scale..noise_scale);
            let final_x = (move_x + noise_x).clamp(-1.0, 1.0);
            let final_y = (move_y + noise_y).clamp(-1.0, 1.0);

            agent.velocity.x = final_x * agent.max_speed;
            agent.velocity.y = final_y * agent.max_speed;

            // Calculate new position
            let old_position = agent.position;
            let new_position = old_position + agent.velocity * DT;

            // Check world boundaries and bounce off them
            let mut final_velocity = agent.velocity;
            let mut final_position = new_position;

            // Bounce off left/right walls
            if final_position.x < agent.radius {
                final_position.x = agent.radius;
                final_velocity.x = -final_velocity.x * 0.5; // Bounce with energy loss
            } else if final_position.x > self.world.width - agent.radius {
                final_position.x = self.world.width - agent.radius;
                final_velocity.x = -final_velocity.x * 0.5;
            }

            // Bounce off top/bottom walls
            if final_position.y < agent.radius {
                final_position.y = agent.radius;
                final_velocity.y = -final_velocity.y * 0.5;
            } else if final_position.y > self.world.height - agent.radius {
                final_position.y = self.world.height - agent.radius;
                final_velocity.y = -final_velocity.y * 0.5;
            }

            // Check if new position would collide with obstacle
            if self
                .world
                .collides_with_obstacle(&final_position, agent.radius)
            {
                // COLLISION PENALTY - physical reality, not artificial punishment
                // Hitting things costs energy (bruising). That's it.
                // No separate "fitness penalty" - fitness IS energy (synced at death)
                agent.deplete_energy(0.15);

                // Don't move into obstacle - try sliding along it
                // Try moving only horizontally
                let try_x = Vector2::new(final_position.x, old_position.y);
                if !self.world.collides_with_obstacle(&try_x, agent.radius) {
                    agent.position = try_x;
                    agent.velocity.y = 0.0; // Stop vertical movement
                } else {
                    // Try moving only vertically
                    let try_y = Vector2::new(old_position.x, final_position.y);
                    if !self.world.collides_with_obstacle(&try_y, agent.radius) {
                        agent.position = try_y;
                        agent.velocity.x = 0.0; // Stop horizontal movement
                    } else {
                        // Can't move at all, stay in place and reverse
                        agent.velocity = -agent.velocity * 0.3;
                    }
                }
            } else {
                // No collision, move normally and update velocity
                agent.position = final_position;
                agent.velocity = final_velocity;

                // NO FREE SURVIVAL BONUS - existence isn't an achievement!
                // Only reward actual accomplishments (eating, moving, reproducing)
            }

            // Update rotation based on actual movement
            if agent.velocity.magnitude() > 0.01 {
                agent.rotation = agent.velocity.y.atan2(agent.velocity.x);
            }

            agent.age += 1;

            // Calculate speed for energy/fitness adjustments
            let speed = agent.velocity.magnitude();
            let speed_ratio = speed / agent.max_speed; // 0.0 to 1.0

            // NO ARTIFICIAL FITNESS BONUSES
            // Energy IS fitness. Find food or die. That's the only selection pressure.
            // Movement bonuses just create "hamster wheel" evolution.
            // Idle penalties just shift the exploit to "move slowly".
            // Pure survival pressure is the only honest signal.

            // Deplete energy (base cost + movement cost + metabolism + senescence)
            // Movement costs energy proportional to speed (physics-based, not penalty-based)
            // Standing still costs LESS than moving - but you won't find food standing still
            // The selection pressure comes from DEATH, not artificial penalties
            let movement_cost = speed * MOVEMENT_ENERGY_COST;

            // Gradual idle penalty: not moving at all is slightly wasteful (muscle atrophy metaphor)
            // But it's proportional, not a cliff edge at 0.1 speed_ratio
            let idle_inefficiency = (1.0 - speed_ratio) * 0.01; // Max 0.01 when stationary, 0 at full speed

            // Apply metabolism multiplier (heritable trait: 0.8-1.2)
            // Higher metabolism = faster energy burn but potentially faster reactions
            let metabolism_factor = agent.metabolism;

            // Apply senescence (accelerated aging) for old agents
            // 3600+ ticks: 50% faster drain, 4200+ ticks: 100% faster drain
            let senescence_factor = if agent.age >= DEEP_SENESCENCE_AGE {
                DEEP_SENESCENCE_MULTIPLIER
            } else if agent.age >= SENESCENCE_AGE_START {
                // Linear interpolation from 1.0 to 1.5
                let age_in_senescence = (agent.age - SENESCENCE_AGE_START) as f32;
                let senescence_duration = (DEEP_SENESCENCE_AGE - SENESCENCE_AGE_START) as f32;
                let progress = age_in_senescence / senescence_duration;
                1.0 + (SENESCENCE_DEPLETION_MULTIPLIER - 1.0) * progress
            } else {
                1.0
            };

            // Final energy depletion: base + movement + idle, scaled by metabolism and senescence
            let base_depletion = ENERGY_DEPLETION_RATE + movement_cost + idle_inefficiency;
            let final_depletion = base_depletion * metabolism_factor * senescence_factor;

            agent.deplete_energy(final_depletion);
        }
    }

    /// Update all predators - chase nearest agent or wander randomly
    fn update_predators(&mut self) {
        const DT: f32 = 1.0 / 60.0; // Match simulation tick rate

        // Collect agent references for predator AI
        let agent_refs: Vec<&Agent> = self.agents.values().collect();

        // Update each predator
        for predator in self.predators.values_mut() {
            predator.update(&agent_refs, self.world.width, self.world.height, DT);
        }
    }

    /// Handle predator attacks - drain energy from agents caught by predators
    fn handle_predator_attacks(&mut self) {
        let mut agents_to_damage: Vec<String> = Vec::new();

        // Check predator-agent collisions
        for predator in self.predators.values() {
            for (agent_id, agent) in &self.agents {
                if predator.is_colliding_with(&agent.position, agent.radius) {
                    agents_to_damage.push(agent_id.clone());
                }
            }
        }

        // Apply damage to caught agents
        for agent_id in agents_to_damage {
            if let Some(agent) = self.agents.get_mut(&agent_id) {
                agent.deplete_energy(PREDATOR_DAMAGE);
            }
        }
    }

    fn handle_collisions(&mut self) {
        let mut food_to_remove = Vec::new();
        let mut agents_to_energize = Vec::new();

        // Check agent-food collisions
        for (agent_id, agent) in &self.agents {
            for (food_id, food) in &self.food {
                if food.is_colliding_with(&agent.position, agent.radius) {
                    food_to_remove.push(food_id.clone());
                    agents_to_energize.push((agent_id.clone(), agent.genome_id, food.energy));
                }
            }
        }

        // Remove eaten food
        for food_id in food_to_remove {
            self.food.remove(&food_id);
        }

        // Add energy to agents
        // Energy IS fitness. No multipliers, no separate tracking.
        // add_energy already updates agent.fitness internally.
        for (agent_id, _genome_id, energy) in agents_to_energize {
            if let Some(agent) = self.agents.get_mut(&agent_id) {
                agent.add_energy(energy);
                // That's it. Energy gained = fitness gained.
                // NEAT fitness is synced from agent.fitness at death time.
            }
        }
    }

    /// Handle sexual reproduction - requires collision between male and female agents
    fn handle_mating(&mut self) {
        use crate::agent::{blend_colors, Gender};
        use crate::ai::python_bridge::with_brain_manager;

        // In eval mode, reproduction is disabled - just watch trained agents
        if self.eval_mode {
            return;
        }

        let current_pop = self.agents.len();

        // Hard cap - no reproduction at all above this
        if current_pop >= MAX_POPULATION {
            return;
        }

        // Calculate carrying capacity modifier
        let capacity_modifier = if current_pop <= CARRYING_CAPACITY {
            1.0
        } else if current_pop <= CAPACITY_SOFT_LIMIT {
            let excess = (current_pop - CARRYING_CAPACITY) as f32;
            let range = (CAPACITY_SOFT_LIMIT - CARRYING_CAPACITY) as f32;
            1.0 - (excess / range) * 0.5
        } else if current_pop <= CAPACITY_HARD_LIMIT {
            let excess = (current_pop - CAPACITY_SOFT_LIMIT) as f32;
            let range = (CAPACITY_HARD_LIMIT - CAPACITY_SOFT_LIMIT) as f32;
            0.5 - (excess / range) * 0.45
        } else {
            0.05
        };

        // Find all mating pairs (colliding opposite-gender agents who can both reproduce)
        let mut mating_pairs: Vec<(String, String)> = Vec::new();
        let agent_list: Vec<_> = self.agents.values().collect();

        for i in 0..agent_list.len() {
            for j in (i + 1)..agent_list.len() {
                let a1 = agent_list[i];
                let a2 = agent_list[j];

                // Must be opposite genders
                if a1.gender == a2.gender {
                    continue;
                }

                // Must be within mating range (much larger than collision range)
                // On a 1500x1500 world, agents need to "sense" potential mates from distance
                let distance = (a1.position - a2.position).magnitude();
                const MATING_RANGE: f32 = 70.0; // Can sense mates from 70 units away (increased for larger world)
                if distance > MATING_RANGE {
                    continue;
                }

                // Both must be able to reproduce
                if !a1.can_reproduce() || !a2.can_reproduce() {
                    continue;
                }

                mating_pairs.push((a1.id.clone(), a2.id.clone()));
            }
        }

        // Process mating pairs
        let mut rng = rand::thread_rng();
        let mut used_agents: std::collections::HashSet<String> = std::collections::HashSet::new();

        for (parent1_id, parent2_id) in mating_pairs {
            // Skip if either parent already mated this tick
            if used_agents.contains(&parent1_id) || used_agents.contains(&parent2_id) {
                continue;
            }

            // Population check with capacity modifier
            if self.agents.len() >= MAX_POPULATION {
                break;
            }

            // Probability check based on capacity
            if rng.gen::<f32>() > capacity_modifier {
                continue;
            }

            // Get parent data (including metabolism for inheritance)
            let (p1_genome_id, p1_gen, p1_pos, p1_lineage, p1_color, p1_metabolism) = {
                let p1 = &self.agents[&parent1_id];
                (
                    p1.genome_id,
                    p1.generation,
                    p1.position,
                    p1.lineage_depth,
                    p1.color.clone(),
                    p1.metabolism,
                )
            };
            let (p2_genome_id, p2_gen, p2_lineage, p2_color, p2_metabolism) = {
                let p2 = &self.agents[&parent2_id];
                (
                    p2.genome_id,
                    p2.generation,
                    p2.lineage_depth,
                    p2.color.clone(),
                    p2.metabolism,
                )
            };

            // Create offspring
            let offspring_id = format!("agent_{}_{}", self.tick, rng.gen::<u32>());

            // Position offspring between parents
            let offset_angle = rng.gen_range(0.0..std::f32::consts::TAU);
            let offset_distance = 15.0;
            let offspring_position = p1_pos
                + Vector2::new(
                    offset_angle.cos() * offset_distance,
                    offset_angle.sin() * offset_distance,
                );

            // Offspring gets random gender
            let offspring_gender = Gender::random();

            // Create offspring with blended color from both parents and inherited metabolism
            let offspring_generation = p1_gen.max(p2_gen) + 1;
            let offspring_lineage = p1_lineage.max(p2_lineage) + 1;
            let offspring_color = blend_colors(&p1_color, &p2_color, offspring_gender);

            // Use new_offspring constructor for proper metabolism inheritance
            let mut offspring = Agent::new_offspring(
                offspring_id.clone(),
                offspring_position,
                offspring_generation,
                offspring_gender,
                p1_metabolism,
                p2_metabolism,
            );
            offspring.energy = 65.0; // Offspring start with enough to survive and potentially reproduce
            offspring.lineage_depth = offspring_lineage;
            offspring.color = offspring_color;

            // Create offspring genome via CROSSOVER from both parents
            if let (Some(g1), Some(g2)) = (p1_genome_id, p2_genome_id) {
                let offspring_genome_id =
                    with_brain_manager(|manager| manager.create_offspring_crossover(g1, g2).ok());
                offspring.genome_id = offspring_genome_id;
                // NO artificial fitness bonus for reproduction.
                // The reward IS the offspring carrying your genes forward.
                // If the offspring survives and reproduces, your genes win.
            } else if let Some(gid) = p1_genome_id.or(p2_genome_id) {
                // Fallback: only one parent has genome, use mutation
                let offspring_genome_id =
                    with_brain_manager(|manager| manager.create_offspring_genome(gid).ok());
                offspring.genome_id = offspring_genome_id;
            }

            // Deduct energy from BOTH parents (20 each = 40 total)
            // Offspring starts with 50. Net gain of 10 energy per reproduction.
            // This makes reproduction slightly advantageous but still requires investment.
            const REPRODUCTION_COST_PER_PARENT: f32 = 20.0;
            if let Some(p1) = self.agents.get_mut(&parent1_id) {
                p1.energy -= REPRODUCTION_COST_PER_PARENT;
                p1.offspring_count += 1;
            }
            if let Some(p2) = self.agents.get_mut(&parent2_id) {
                p2.energy -= REPRODUCTION_COST_PER_PARENT;
                p2.offspring_count += 1;
            }

            // Add offspring to world
            self.agents.insert(offspring_id, offspring);
            self.statistics.births_this_period += 1;

            // Mark both parents as used this tick
            used_agents.insert(parent1_id);
            used_agents.insert(parent2_id);
        }
    }

    fn remove_dead_agents(&mut self) {
        use crate::ai::python_bridge::with_brain_manager;

        const HALL_OF_FAME_SIZE: usize = 50; // INCREASED: Keep more elite genomes
        const HALL_OF_FAME_MIN_FITNESS: f32 = 30.0; // REDUCED: Lower bar for early learning

        // Collect dead agents with their data
        let dead_agents: Vec<(String, Option<i32>, f32, u32)> = self
            .agents
            .iter()
            .filter(|(_, agent)| !agent.is_alive())
            .map(|(id, agent)| (id.clone(), agent.genome_id, agent.fitness, agent.generation))
            .collect();

        for (agent_id, genome_id, fitness, generation) in dead_agents {
            self.agents.remove(&agent_id);
            self.statistics.deaths_this_period += 1;

            if let Some(gid) = genome_id {
                // Check if this agent qualifies for hall of fame
                let dominated_idx = self.hall_of_fame.iter().position(|e| e.fitness < fitness);
                let is_already_in_hof = self.hall_of_fame.iter().any(|e| e.genome_id == gid);
                let qualifies = fitness >= HALL_OF_FAME_MIN_FITNESS && !is_already_in_hof;

                if qualifies
                    && (self.hall_of_fame.len() < HALL_OF_FAME_SIZE || dominated_idx.is_some())
                {
                    // Add to hall of fame - DON'T delete this genome from NEAT
                    if self.hall_of_fame.len() >= HALL_OF_FAME_SIZE {
                        // Remove worst genome from NEAT before replacing
                        if let Some(worst) = self.hall_of_fame.last() {
                            with_brain_manager(|manager| {
                                let _ = manager.remove_genome(worst.genome_id);
                            });
                        }
                        self.hall_of_fame.pop();
                    }

                    self.hall_of_fame.push(HallOfFameEntry {
                        genome_id: gid,
                        fitness,
                        generation,
                    });

                    // Sort by fitness descending
                    self.hall_of_fame
                        .sort_by(|a, b| b.fitness.partial_cmp(&a.fitness).unwrap());

                    // Log when we add to hall of fame
                    if self.hall_of_fame.len() <= 5 || fitness > self.hall_of_fame[0].fitness * 0.9
                    {
                        println!("[Tick {}] Hall of Fame: Added genome {} (fitness: {:.1}, gen: {}). Total: {}",
                                 self.tick, gid, fitness, generation, self.hall_of_fame.len());
                    }
                } else {
                    // Not in hall of fame - remove genome from NEAT
                    with_brain_manager(|manager| {
                        let _ = manager.remove_genome(gid);
                    });
                }
            }
        }
    }

    fn spawn_food_randomly(&mut self) {
        if self.food.len() >= MAX_FOOD {
            return;
        }

        let mut rng = rand::thread_rng();

        // Dynamic food spawn rate based on population and food scarcity
        // More agents = need more food; less food available = spawn faster
        let pop_factor = (self.agents.len() as f32 / CARRYING_CAPACITY as f32).min(2.0);
        let scarcity_factor = 1.0 - (self.food.len() as f32 / MAX_FOOD as f32);
        let dynamic_spawn_rate = BASE_FOOD_SPAWN_RATE * (1.0 + pop_factor * scarcity_factor);

        if rng.gen::<f32>() < dynamic_spawn_rate {
            // 30% chance to spawn a cluster of 2-4 food items
            // This helps agents that find food to survive and reproduce
            if rng.gen::<f32>() < 0.3 {
                let cluster_size = rng.gen_range(2..=4);
                let center = self.random_valid_position();
                for i in 0..cluster_size {
                    if self.food.len() >= MAX_FOOD {
                        break;
                    }
                    let id = format!("food_{}_{}_{}", self.tick, rng.gen::<u32>(), i);
                    self.spawn_food_near(id, center);
                }
            } else {
                let id = format!("food_{}_{}", self.tick, rng.gen::<u32>());
                self.spawn_food(id);
            }
        }
    }

    fn spawn_food(&mut self, id: String) {
        let position = self.random_valid_position();
        let energy = rand::thread_rng().gen_range(40.0..60.0); // 40-60 energy
        let food = Food::new(id.clone(), position, energy);
        self.food.insert(id, food);
    }

    /// Spawn food near a specific position (for clustering)
    fn spawn_food_near(&mut self, id: String, center: Vector2<f32>) {
        let mut rng = rand::thread_rng();
        // Spawn within 50 units of center
        let offset_x = rng.gen_range(-50.0..50.0);
        let offset_y = rng.gen_range(-50.0..50.0);
        let mut position = center + Vector2::new(offset_x, offset_y);

        // Clamp to world bounds
        position.x = position.x.clamp(10.0, self.world.width - 10.0);
        position.y = position.y.clamp(10.0, self.world.height - 10.0);

        // Avoid obstacles
        if self.world.collides_with_obstacle(&position, 5.0) {
            position = self.random_valid_position();
        }

        let energy = rng.gen_range(40.0..60.0);
        let food = Food::new(id.clone(), position, energy);
        self.food.insert(id, food);
    }

    fn random_valid_position(&self) -> Vector2<f32> {
        let mut rng = rand::thread_rng();

        // Try up to 100 times to find a valid position
        for _ in 0..100 {
            let x = rng.gen_range(10.0..self.world.width - 10.0);
            let y = rng.gen_range(10.0..self.world.height - 10.0);
            let pos = Vector2::new(x, y);

            if !self.world.collides_with_obstacle(&pos, 5.0) {
                return pos;
            }
        }

        // Fallback: return center
        Vector2::new(self.world.width / 2.0, self.world.height / 2.0)
    }

    fn update_statistics(&mut self) {
        self.statistics.population = self.agents.len();
        self.statistics.total_ticks = self.tick;

        if !self.agents.is_empty() {
            let total_fitness: f32 = self.agents.values().map(|a| a.fitness).sum();
            let total_generation: f32 = self.agents.values().map(|a| a.generation as f32).sum();
            let max_fitness: f32 = self.agents.values().map(|a| a.fitness).fold(0.0, f32::max);
            let max_generation: u32 = self
                .agents
                .values()
                .map(|a| a.generation)
                .max()
                .unwrap_or(0);

            // Basic stats
            self.statistics.avg_fitness = total_fitness / self.agents.len() as f32;
            self.statistics.avg_generation = total_generation / self.agents.len() as f32;
            self.statistics.max_fitness = max_fitness;
            self.statistics.max_generation = max_generation;

            // Calculate mature agent stats (age > 60 ticks = 1 second)
            let mature_agents: Vec<&Agent> = self.agents.values().filter(|a| a.age > 60).collect();
            if !mature_agents.is_empty() {
                let mature_fitness_sum: f32 = mature_agents.iter().map(|a| a.fitness).sum();
                self.statistics.avg_fitness_mature =
                    mature_fitness_sum / mature_agents.len() as f32;
                self.statistics.mature_population = mature_agents.len();
            } else {
                self.statistics.avg_fitness_mature = 0.0;
                self.statistics.mature_population = 0;
            }

            // Calculate average and max age
            let total_age: u32 = self.agents.values().map(|a| a.age).sum();
            self.statistics.avg_age = total_age as f32 / self.agents.len() as f32;
            self.statistics.max_age = self.agents.values().map(|a| a.age).max().unwrap_or(0);

            // Calculate average offspring count (reproductive success)
            let total_offspring: u32 = self.agents.values().map(|a| a.offspring_count).sum();
            self.statistics.avg_offspring_count = total_offspring as f32 / self.agents.len() as f32;

            // Life cycle stage counts
            self.statistics.youth_count = self
                .agents
                .values()
                .filter(|a| a.age < MIN_REPRODUCTION_AGE)
                .count();
            self.statistics.prime_count = self
                .agents
                .values()
                .filter(|a| a.age >= MIN_REPRODUCTION_AGE && a.age <= PRIME_AGE_END)
                .count();
            self.statistics.mature_count = self
                .agents
                .values()
                .filter(|a| a.age > PRIME_AGE_END && a.age <= MAX_REPRODUCTION_AGE)
                .count();
            self.statistics.elder_count = self
                .agents
                .values()
                .filter(|a| a.age > MAX_REPRODUCTION_AGE && a.age <= SENESCENCE_AGE_START)
                .count();
            self.statistics.senescent_count = self
                .agents
                .values()
                .filter(|a| a.age > SENESCENCE_AGE_START)
                .count();

            // Average metabolism
            let total_metabolism: f32 = self.agents.values().map(|a| a.metabolism).sum();
            self.statistics.avg_metabolism = total_metabolism / self.agents.len() as f32;
        } else {
            self.statistics.avg_fitness = 0.0;
            self.statistics.avg_fitness_mature = 0.0;
            self.statistics.avg_generation = 0.0;
            self.statistics.max_fitness = 0.0;
            self.statistics.max_generation = 0;
            self.statistics.mature_population = 0;
            self.statistics.avg_age = 0.0;
            self.statistics.max_age = 0;
            self.statistics.avg_offspring_count = 0.0;
            self.statistics.youth_count = 0;
            self.statistics.prime_count = 0;
            self.statistics.mature_count = 0;
            self.statistics.elder_count = 0;
            self.statistics.senescent_count = 0;
            self.statistics.avg_metabolism = 1.0;
        }

        // Update unique lineages count from brain manager
        self.statistics.unique_lineages =
            with_brain_manager(|manager| manager.get_unique_lineages().unwrap_or(1)) as u32;
    }

    /// Get a serializable snapshot of the current state
    pub fn snapshot(&self) -> WorldSnapshot {
        WorldSnapshot {
            tick: self.tick,
            world: self.world.clone(),
            agents: self.agents.values().cloned().collect(),
            food: self.food.values().cloned().collect(),
            predators: self.predators.values().cloned().collect(),
            statistics: self.statistics.clone(),
        }
    }

    /// Get elite archive data for saving
    pub fn get_elite_archive_data(&self) -> Vec<(f32, u32, Vec<f32>)> {
        self.elite_archive
            .iter()
            .map(|e| (e.fitness, e.generation, e.genome.clone()))
            .collect()
    }

    /// Set elite archive from loaded data
    pub fn set_elite_archive(&mut self, data: Vec<(f32, u32, Vec<f32>)>) {
        self.elite_archive = data
            .into_iter()
            .map(|(fitness, generation, genome)| EliteGenome {
                fitness,
                generation,
                genome,
            })
            .collect();
        // Sort by fitness descending
        self.elite_archive
            .sort_by(|a, b| b.fitness.partial_cmp(&a.fitness).unwrap());
    }

    /// Save the current simulation state (brains + elite archive)
    pub fn save_state(&self) -> Result<String, String> {
        use crate::ai::python_bridge::with_brain_manager;

        // Save brains
        let brain_filename = with_brain_manager(|manager| manager.save_brains(None))
            .map_err(|e| format!("Failed to save brains: {}", e))?;

        // Save elite archive
        let elite_data = self.get_elite_archive_data();
        let _elite_filename =
            with_brain_manager(|manager| manager.save_elite_archive(elite_data, None))
                .map_err(|e| format!("Failed to save elite archive: {}", e))?;

        Ok(brain_filename)
    }

    /// Save only the elite archive (for training checkpoints)
    pub fn save_elite_archive(&self, filename: Option<&str>) -> Result<String, String> {
        use crate::ai::python_bridge::with_brain_manager;

        let elite_data = self.get_elite_archive_data();
        let saved_filename =
            with_brain_manager(|manager| manager.save_elite_archive(elite_data, filename))
                .map_err(|e| format!("Failed to save elite archive: {}", e))?;

        Ok(saved_filename)
    }

    /// Load simulation state from files
    pub fn load_state(&mut self, brain_filename: &str) -> Result<(), String> {
        use crate::ai::python_bridge::with_brain_manager;

        // Load brains
        let success = with_brain_manager(|manager| manager.load_brains(brain_filename))
            .map_err(|e| format!("Failed to load brains: {}", e))?;

        if !success {
            return Err("Failed to load brains file".to_string());
        }

        // Try to load corresponding elite archive
        let elite_filename = brain_filename.replace("brains_", "elite_");
        let elite_data = with_brain_manager(|manager| manager.load_elite_archive(&elite_filename))
            .map_err(|e| format!("Failed to load elite archive: {}", e))?;

        if let Some(data) = elite_data {
            self.set_elite_archive(data);
        }

        Ok(())
    }

    /// Load only the elite archive (for loading trained weights)
    pub fn load_elite_archive(&mut self, filename: &str) -> Result<(), String> {
        use crate::ai::python_bridge::with_brain_manager;

        let elite_data = with_brain_manager(|manager| manager.load_elite_archive(filename))
            .map_err(|e| format!("Failed to load elite archive: {}", e))?;

        if let Some(data) = elite_data {
            self.set_elite_archive(data);
            println!("Loaded {} elite genomes", self.elite_archive.len());

            // Respawn agents using elite genomes
            self.respawn_with_elites();
            Ok(())
        } else {
            Err("No elite data found in file".to_string())
        }
    }

    /// Respawn all agents using elite genomes
    fn respawn_with_elites(&mut self) {
        use crate::ai::python_bridge::with_brain_manager;

        if self.elite_archive.is_empty() {
            return;
        }

        // Clear existing agents
        let agent_ids: Vec<String> = self.agents.keys().cloned().collect();
        for id in agent_ids {
            with_brain_manager(|manager| {
                let _ = manager.remove_brain(&id);
            });
        }
        self.agents.clear();

        // Spawn new agents with elite genomes
        let mut rng = rand::thread_rng();
        use rand::Rng;

        for (i, elite) in self.elite_archive.iter().enumerate() {
            let id = format!("elite_agent_{}", i);
            let position = self.random_valid_position();

            let mut agent = crate::agent::Agent::new(id.clone(), position, elite.generation);
            agent.fitness = 0.0;

            let genome_clone = elite.genome.clone();
            with_brain_manager(|manager| {
                let _ = manager.create_brain(&id, 8, Some(genome_clone));
            });

            self.agents.insert(id, agent);
        }

        // Fill up to initial population with mutated elites
        while self.agents.len() < 50 {
            let elite_idx = rng.gen_range(0..self.elite_archive.len());
            let elite = &self.elite_archive[elite_idx];

            let id = format!("spawn_agent_{}", self.agents.len());
            let position = self.random_valid_position();

            let mut agent = crate::agent::Agent::new(id.clone(), position, elite.generation + 1);
            agent.fitness = 0.0;

            let genome_clone = elite.genome.clone();
            with_brain_manager(|manager| {
                let _ = manager.create_brain(&id, 8, Some(genome_clone));
                let _ = manager.mutate_brain(&id, 0.2);
            });

            self.agents.insert(id, agent);
        }

        println!("Respawned {} agents using elite genomes", self.agents.len());
    }
}

impl Default for Statistics {
    fn default() -> Self {
        Self {
            population: 0,
            avg_fitness: 0.0,
            avg_fitness_mature: 0.0,
            max_fitness: 0.0,
            avg_generation: 0.0,
            max_generation: 0,
            births_this_period: 0,
            deaths_this_period: 0,
            total_ticks: 0,
            mature_population: 0,
            avg_age: 0.0,
            max_age: 0,
            avg_offspring_count: 0.0,
            youth_count: 0,
            prime_count: 0,
            mature_count: 0,
            elder_count: 0,
            senescent_count: 0,
            avg_metabolism: 1.0,
            unique_lineages: 1,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct WorldSnapshot {
    pub tick: u64,
    pub world: World,
    pub agents: Vec<Agent>,
    pub food: Vec<Food>,
    pub predators: Vec<Predator>,
    pub statistics: Statistics,
}
