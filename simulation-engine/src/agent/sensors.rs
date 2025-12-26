use crate::agent::{Agent, Food, Predator};
use crate::world::World;
use nalgebra::Vector2;
use std::f32::consts::PI;

const MAX_VISION_DISTANCE: f32 = 200.0; // INCREASED: See 2x further (was 100)

#[derive(Debug, Clone)]
pub struct VisionRay {
    pub angle: f32,
    pub distance: f32,
    pub hit_type: HitType,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum HitType {
    Nothing,
    Food,
    Obstacle,
    Agent,
    Wall,
    Predator,  // Moving threat - highest danger
}

impl Agent {
    /// Cast vision rays around the agent to sense the environment
    pub fn cast_vision_rays(
        &self,
        world: &World,
        all_agents: &[&Agent],
        all_food: &[&Food],
        all_predators: &[&Predator],
        num_rays: usize,
    ) -> Vec<VisionRay> {
        let mut rays = Vec::with_capacity(num_rays);

        for i in 0..num_rays {
            // Calculate ray angle in WORLD coordinates (fixed directions, not agent-relative)
            // Ray 0 = East (0°), Ray 1 = NE (45°), Ray 2 = North (90°), etc.
            // This allows the network to learn consistent mappings like "Ray 0 food → move +X"
            let angle = (i as f32 / num_rays as f32) * 2.0 * PI;

            // Cast ray
            let ray = self.cast_single_ray(angle, world, all_agents, all_food, all_predators);
            rays.push(ray);
        }

        rays
    }

    fn cast_single_ray(
        &self,
        angle: f32,
        world: &World,
        all_agents: &[&Agent],
        all_food: &[&Food],
        all_predators: &[&Predator],
    ) -> VisionRay {
        let direction = Vector2::new(angle.cos(), angle.sin());
        let mut closest_distance = MAX_VISION_DISTANCE;
        let mut hit_type = HitType::Nothing;

        // Check collision with world boundaries
        let wall_dist = self.ray_wall_distance(direction, world);
        if wall_dist < closest_distance {
            closest_distance = wall_dist;
            hit_type = HitType::Wall;
        }

        // Check collision with obstacles
        for obstacle in &world.obstacles {
            if let Some(dist) = self.ray_rect_intersection(direction, obstacle) {
                if dist < closest_distance {
                    closest_distance = dist;
                    hit_type = HitType::Obstacle;
                }
            }
        }

        // Check collision with predators (highest priority threat)
        for predator in all_predators {
            if let Some(dist) = self.ray_circle_intersection(direction, &predator.position, predator.radius) {
                if dist < closest_distance {
                    closest_distance = dist;
                    hit_type = HitType::Predator;
                }
            }
        }

        // Check collision with food
        for food in all_food {
            if let Some(dist) = self.ray_circle_intersection(direction, &food.position, food.radius) {
                if dist < closest_distance {
                    closest_distance = dist;
                    hit_type = HitType::Food;
                }
            }
        }

        // Check collision with other agents
        for agent in all_agents {
            if agent.id == self.id {
                continue; // Skip self
            }
            if let Some(dist) = self.ray_circle_intersection(direction, &agent.position, agent.radius) {
                if dist < closest_distance {
                    closest_distance = dist;
                    hit_type = HitType::Agent;
                }
            }
        }

        VisionRay {
            angle,
            distance: closest_distance,
            hit_type,
        }
    }

    fn ray_wall_distance(&self, direction: Vector2<f32>, world: &World) -> f32 {
        let mut min_dist = MAX_VISION_DISTANCE;

        // Check distance to each wall
        // Left wall (x = 0)
        if direction.x < 0.0 {
            let dist = -self.position.x / direction.x;
            if dist > 0.0 {
                min_dist = min_dist.min(dist);
            }
        }

        // Right wall (x = world.width)
        if direction.x > 0.0 {
            let dist = (world.width - self.position.x) / direction.x;
            if dist > 0.0 {
                min_dist = min_dist.min(dist);
            }
        }

        // Top wall (y = 0)
        if direction.y < 0.0 {
            let dist = -self.position.y / direction.y;
            if dist > 0.0 {
                min_dist = min_dist.min(dist);
            }
        }

        // Bottom wall (y = world.height)
        if direction.y > 0.0 {
            let dist = (world.height - self.position.y) / direction.y;
            if dist > 0.0 {
                min_dist = min_dist.min(dist);
            }
        }

        min_dist
    }

    fn ray_rect_intersection(
        &self,
        direction: Vector2<f32>,
        obstacle: &crate::world::Obstacle,
    ) -> Option<f32> {
        // Simple AABB ray intersection
        let inv_dir = Vector2::new(1.0 / direction.x, 1.0 / direction.y);

        let t1 = (obstacle.x - self.position.x) * inv_dir.x;
        let t2 = (obstacle.x + obstacle.width - self.position.x) * inv_dir.x;
        let t3 = (obstacle.y - self.position.y) * inv_dir.y;
        let t4 = (obstacle.y + obstacle.height - self.position.y) * inv_dir.y;

        let tmin = t1.min(t2).max(t3.min(t4));
        let tmax = t1.max(t2).min(t3.max(t4));

        if tmax < 0.0 || tmin > tmax {
            return None;
        }

        let t = if tmin < 0.0 { tmax } else { tmin };

        if t >= 0.0 && t <= MAX_VISION_DISTANCE {
            Some(t)
        } else {
            None
        }
    }

    fn ray_circle_intersection(
        &self,
        direction: Vector2<f32>,
        circle_pos: &Vector2<f32>,
        circle_radius: f32,
    ) -> Option<f32> {
        // Vector from ray origin to circle center
        let to_circle = circle_pos - self.position;

        // Project onto ray direction
        let projection = to_circle.dot(&direction);

        if projection < 0.0 {
            return None; // Circle is behind the ray
        }

        // Find closest point on ray to circle center
        let closest_point = self.position + direction * projection;
        let distance_to_center = (circle_pos - closest_point).magnitude();

        if distance_to_center <= circle_radius {
            // Calculate intersection distance
            let offset = (circle_radius * circle_radius - distance_to_center * distance_to_center).sqrt();
            let intersection_dist = projection - offset;

            if intersection_dist >= 0.0 && intersection_dist <= MAX_VISION_DISTANCE {
                return Some(intersection_dist);
            }
        }

        None
    }

    /// Get sensor data as a float array for neural network input.
    ///
    /// Uses MULTI-CHANNEL encoding - the industry standard for neuroevolution:
    /// For each ray, returns TWO values:
    /// - food_channel: proximity to food (0-1, higher = closer food)
    /// - danger_channel: proximity to danger (0-1, higher = closer obstacle/wall/predator)
    ///
    /// This encoding is optimal because:
    /// 1. Full information preserved (both distance AND type)
    /// 2. Clean separation of signals (food vs danger are independent channels)
    /// 3. Easy for network to learn: "high food channel → go there, high danger → avoid"
    /// 4. Scales to more complex environments (just add more channels)
    ///
    /// Total inputs: num_rays * 2 (e.g., 8 rays = 16 inputs)
    pub fn get_sensor_data(&self, rays: &[VisionRay]) -> Vec<f32> {
        let mut data = Vec::with_capacity(rays.len() * 2);

        for ray in rays {
            // Proximity: 1.0 = very close, 0.0 = far/max distance
            let proximity = 1.0 - (ray.distance / MAX_VISION_DISTANCE);

            // Channel 1: Food detection (0 if not food, proximity if food)
            let food_channel = match ray.hit_type {
                HitType::Food => proximity,
                _ => 0.0,
            };

            // Channel 2: Danger detection (0 if safe, proximity if obstacle/wall/predator)
            // Predators are the HIGHEST danger - they actively hunt!
            let danger_channel = match ray.hit_type {
                HitType::Predator => proximity,      // Maximum danger - moving threat!
                HitType::Obstacle => proximity * 0.8, // High danger - static obstacle
                HitType::Wall => proximity * 0.5,     // Medium danger - walls
                _ => 0.0,
            };

            data.push(food_channel);
            data.push(danger_channel);
        }

        data
    }
}
