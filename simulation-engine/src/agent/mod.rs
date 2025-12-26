pub mod sensors;

use nalgebra::Vector2;
use serde::{Deserialize, Serialize};
use rand::Rng;

/// Gender for sexual reproduction
#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
pub enum Gender {
    Male,
    Female,
}

impl Gender {
    /// Randomly assign gender with 50/50 probability
    pub fn random() -> Self {
        if rand::thread_rng().gen_bool(0.5) {
            Gender::Male
        } else {
            Gender::Female
        }
    }
}

// =============================================================================
// LIFE CYCLE CONSTANTS (must match simulation/mod.rs)
// =============================================================================
const MIN_REPRODUCTION_AGE: u32 = 90;      // 1.5 seconds - must prove basic survival
const MAX_REPRODUCTION_AGE: u32 = 2700;    // 45 seconds - fertility window ends (extended for larger world)
const PRIME_AGE_END: u32 = 600;            // 10 seconds - peak energy absorption ends
const ELDER_AGE_START: u32 = 1800;         // 30 seconds - reduced absorption floor
const PRIME_ABSORPTION_RATE: f32 = 1.0;    // 100% during prime years
const ELDER_ABSORPTION_RATE: f32 = 0.70;   // 70% floor for elders

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Agent {
    pub id: String,
    pub position: Vector2<f32>,
    pub velocity: Vector2<f32>,
    pub rotation: f32,
    pub energy: f32,
    pub max_energy: f32,
    pub generation: u32,
    pub color: String,
    pub radius: f32,
    pub max_speed: f32,
    pub fitness: f32,
    pub age: u32,
    #[serde(skip)]
    pub genome_id: Option<i32>,  // NEAT genome ID
    pub offspring_count: u32,     // Number of children produced (reproductive success)
    pub lineage_depth: u32,       // How many generations from original ancestor
    pub gender: Gender,           // Male or Female for sexual reproduction
    pub metabolism: f32,          // Heritable trait: energy burn rate multiplier (0.8 - 1.2)
}

impl Agent {
    pub fn new(id: String, position: Vector2<f32>, generation: u32) -> Self {
        let mut rng = rand::thread_rng();

        // Randomly assign gender
        let gender = Gender::random();

        // Random base color
        let r = rng.gen_range(100..255);
        let g = rng.gen_range(100..255);
        let b = rng.gen_range(100..255);

        // Apply gender tint: males blue-ish, females pink-ish
        let color = apply_gender_tint(r, g, b, gender);

        // Random metabolism for initial agents (heritable trait)
        let metabolism = rng.gen_range(0.9..1.1);

        Self {
            id,
            position,
            velocity: Vector2::zeros(),
            rotation: 0.0,
            energy: 100.0,
            max_energy: 100.0,
            generation,
            color,
            radius: 5.0,
            max_speed: 50.0,  // Increased for more visible movement
            fitness: 0.0,
            age: 0,
            genome_id: None,
            offspring_count: 0,
            lineage_depth: 0,
            gender,
            metabolism,
        }
    }

    /// Create offspring with inherited metabolism from parents
    pub fn new_offspring(
        id: String,
        position: Vector2<f32>,
        generation: u32,
        gender: Gender,
        parent1_metabolism: f32,
        parent2_metabolism: f32,
    ) -> Self {
        let mut rng = rand::thread_rng();

        // Random base color
        let r = rng.gen_range(100..255);
        let g = rng.gen_range(100..255);
        let b = rng.gen_range(100..255);

        // Apply gender tint
        let color = apply_gender_tint(r, g, b, gender);

        // Inherit metabolism: average of parents with small mutation
        let inherited_metabolism = (parent1_metabolism + parent2_metabolism) / 2.0;
        let mutation: f32 = rng.gen_range(-0.05..0.05);
        let metabolism = (inherited_metabolism + mutation).clamp(0.8, 1.2);

        Self {
            id,
            position,
            velocity: Vector2::zeros(),
            rotation: 0.0,
            energy: 100.0,
            max_energy: 100.0,
            generation,
            color,
            radius: 5.0,
            max_speed: 50.0,
            fitness: 0.0,
            age: 0,
            genome_id: None,
            offspring_count: 0,
            lineage_depth: 0,
            gender,
            metabolism,
        }
    }

    /// Deplete energy over time
    pub fn deplete_energy(&mut self, amount: f32) {
        self.energy -= amount;
        if self.energy < 0.0 {
            self.energy = 0.0;
        }
    }

    /// Add energy (from eating food) with age-based absorption decay
    /// Young agents absorb 100%, absorption decreases with age, floors at 70% for elders
    pub fn add_energy(&mut self, amount: f32) {
        // Calculate age-based absorption rate
        let absorption_rate = self.get_absorption_rate();

        // Apply absorption - older agents get less energy from food
        let absorbed_amount = amount * absorption_rate;

        self.energy += absorbed_amount;
        if self.energy > self.max_energy {
            self.energy = self.max_energy;
        }

        // Fitness tracks actual energy absorbed (reflects biological efficiency)
        self.fitness += absorbed_amount;
    }

    /// Calculate energy absorption rate based on age
    /// Prime (0-600 ticks): 100% absorption
    /// Decline (600-1800 ticks): Linear decay from 100% to 70%
    /// Elder (1800+ ticks): 70% floor
    pub fn get_absorption_rate(&self) -> f32 {
        if self.age <= PRIME_AGE_END {
            PRIME_ABSORPTION_RATE
        } else if self.age <= ELDER_AGE_START {
            // Linear interpolation from 100% to 70%
            let age_in_decline = (self.age - PRIME_AGE_END) as f32;
            let decline_duration = (ELDER_AGE_START - PRIME_AGE_END) as f32;
            let decay_progress = age_in_decline / decline_duration;
            PRIME_ABSORPTION_RATE - (PRIME_ABSORPTION_RATE - ELDER_ABSORPTION_RATE) * decay_progress
        } else {
            ELDER_ABSORPTION_RATE
        }
    }

    /// Check if agent is alive
    pub fn is_alive(&self) -> bool {
        self.energy > 0.0
    }

    /// Check if agent can reproduce (within fertility window)
    /// Fertility window: age 90-2700 ticks (1.5 - 45 seconds)
    /// Requires 60% energy (lowered for larger world)
    pub fn can_reproduce(&self) -> bool {
        // Must be within fertility window AND have enough energy
        let within_fertility_window = self.age >= MIN_REPRODUCTION_AGE && self.age <= MAX_REPRODUCTION_AGE;
        let has_enough_energy = self.energy > self.max_energy * 0.60;

        within_fertility_window && has_enough_energy
    }

}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Food {
    pub id: String,
    pub position: Vector2<f32>,
    pub energy: f32,
    pub radius: f32,
}

impl Food {
    pub fn new(id: String, position: Vector2<f32>, energy: f32) -> Self {
        Self {
            id,
            position,
            energy,
            radius: 3.0,
        }
    }

    /// Check if an agent is close enough to eat this food
    pub fn is_colliding_with(&self, agent_pos: &Vector2<f32>, agent_radius: f32) -> bool {
        let distance = (self.position - agent_pos).magnitude();
        distance < (self.radius + agent_radius)
    }
}

// ============================================================================
// Color Helper Functions
// ============================================================================

// ============================================================================
// Predator - Moving threats that hunt agents
// ============================================================================

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Predator {
    pub id: String,
    pub position: Vector2<f32>,
    pub velocity: Vector2<f32>,
    pub radius: f32,
    pub speed: f32,
    pub detection_radius: f32,
    pub color: String,
}

impl Predator {
    pub fn new(id: String, position: Vector2<f32>) -> Self {
        Self {
            id,
            position,
            velocity: Vector2::zeros(),
            radius: 8.0,  // Slightly larger than agents
            speed: 40.0,  // 80% of agent max speed - catchable but escapable
            detection_radius: 250.0,  // Can "see" agents from far away
            color: "#CC2222".to_string(),  // Dark red
        }
    }

    /// Update predator position based on simple AI
    /// - If agent within detection_radius: chase closest agent
    /// - Otherwise: wander randomly
    pub fn update(&mut self, agents: &[&Agent], world_width: f32, world_height: f32, dt: f32) {
        let mut rng = rand::thread_rng();

        // Find closest agent within detection radius
        let mut closest_agent: Option<&Agent> = None;
        let mut closest_distance = self.detection_radius;

        for agent in agents {
            let distance = (agent.position - self.position).magnitude();
            if distance < closest_distance {
                closest_distance = distance;
                closest_agent = Some(agent);
            }
        }

        if let Some(target) = closest_agent {
            // Chase the closest agent
            let direction = (target.position - self.position).normalize();
            self.velocity = direction * self.speed;
        } else {
            // Wander randomly - change direction occasionally
            if rng.gen::<f32>() < 0.02 {  // 2% chance per tick to change direction
                let angle: f32 = rng.gen_range(0.0..std::f32::consts::TAU);
                self.velocity = Vector2::new(angle.cos(), angle.sin()) * self.speed * 0.5;
            }
        }

        // Update position
        self.position += self.velocity * dt;

        // Bounce off walls
        if self.position.x < self.radius {
            self.position.x = self.radius;
            self.velocity.x = -self.velocity.x;
        } else if self.position.x > world_width - self.radius {
            self.position.x = world_width - self.radius;
            self.velocity.x = -self.velocity.x;
        }

        if self.position.y < self.radius {
            self.position.y = self.radius;
            self.velocity.y = -self.velocity.y;
        } else if self.position.y > world_height - self.radius {
            self.position.y = world_height - self.radius;
            self.velocity.y = -self.velocity.y;
        }
    }

    /// Check if predator is colliding with an agent
    pub fn is_colliding_with(&self, agent_pos: &Vector2<f32>, agent_radius: f32) -> bool {
        let distance = (self.position - agent_pos).magnitude();
        distance < (self.radius + agent_radius)
    }
}

// ============================================================================
// Color Helper Functions
// ============================================================================

/// Apply gender tint to RGB color
/// Males get a blue tint, females get a pink/red tint
fn apply_gender_tint(r: u8, g: u8, b: u8, gender: Gender) -> String {
    match gender {
        Gender::Male => {
            // Blue tint: reduce red/green, boost blue
            let r = r.saturating_sub(20);
            let g = g.saturating_sub(10);
            let b = b.saturating_add(30).min(255);
            format!("#{:02X}{:02X}{:02X}", r, g, b)
        }
        Gender::Female => {
            // Pink tint: boost red, reduce green, keep blue
            let r = r.saturating_add(30).min(255);
            let g = g.saturating_sub(20);
            let b = b.saturating_sub(10);
            format!("#{:02X}{:02X}{:02X}", r, g, b)
        }
    }
}

/// Parse a hex color string into RGB components
pub fn parse_hex_color(color: &str) -> (u8, u8, u8) {
    let color = color.trim_start_matches('#');
    if color.len() != 6 {
        return (150, 150, 150); // Default gray
    }

    let r = u8::from_str_radix(&color[0..2], 16).unwrap_or(150);
    let g = u8::from_str_radix(&color[2..4], 16).unwrap_or(150);
    let b = u8::from_str_radix(&color[4..6], 16).unwrap_or(150);

    (r, g, b)
}

/// Blend two parent colors and apply gender tint for offspring
pub fn blend_colors(color1: &str, color2: &str, gender: Gender) -> String {
    let (r1, g1, b1) = parse_hex_color(color1);
    let (r2, g2, b2) = parse_hex_color(color2);

    // Average the parent colors
    let r = ((r1 as u16 + r2 as u16) / 2) as u8;
    let g = ((g1 as u16 + g2 as u16) / 2) as u8;
    let b = ((b1 as u16 + b2 as u16) / 2) as u8;

    // Apply gender tint to the blended color
    apply_gender_tint(r, g, b, gender)
}
