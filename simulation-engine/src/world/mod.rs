use serde::{Deserialize, Serialize};
use nalgebra::Vector2;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct World {
    pub width: f32,
    pub height: f32,
    pub obstacles: Vec<Obstacle>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Obstacle {
    pub x: f32,
    pub y: f32,
    pub width: f32,
    pub height: f32,
}

impl World {
    pub fn new(width: f32, height: f32) -> Self {
        Self {
            width,
            height,
            obstacles: Vec::new(),
        }
    }

    pub fn add_obstacle(&mut self, obstacle: Obstacle) {
        self.obstacles.push(obstacle);
    }

    /// Check if a position collides with any obstacle
    pub fn collides_with_obstacle(&self, pos: &Vector2<f32>, radius: f32) -> bool {
        for obstacle in &self.obstacles {
            if self.circle_rect_collision(pos, radius, obstacle) {
                return true;
            }
        }
        false
    }

    /// Circle-rectangle collision detection
    fn circle_rect_collision(&self, circle_pos: &Vector2<f32>, radius: f32, rect: &Obstacle) -> bool {
        // Find the closest point on the rectangle to the circle
        let closest_x = circle_pos.x.clamp(rect.x, rect.x + rect.width);
        let closest_y = circle_pos.y.clamp(rect.y, rect.y + rect.height);

        // Calculate distance between circle center and closest point
        let distance_x = circle_pos.x - closest_x;
        let distance_y = circle_pos.y - closest_y;
        let distance_squared = distance_x * distance_x + distance_y * distance_y;

        distance_squared < (radius * radius)
    }
}

impl Obstacle {
    pub fn new(x: f32, y: f32, width: f32, height: f32) -> Self {
        Self { x, y, width, height }
    }
}
