mod agent;
mod ai;
mod network;
mod simulation;
mod world;

use simulation::{SimulationControl, SimulationState};
use std::env;
use std::sync::Arc;
use std::time::Instant;
use tokio::sync::RwLock;

const WORLD_WIDTH: f32 = 1500.0;
const WORLD_HEIGHT: f32 = 1500.0;
const INITIAL_AGENTS: usize = 80;
const WEBSOCKET_PORT: u16 = 8080;

// Training mode constants
const TRAINING_LOG_INTERVAL: u64 = 6000; // Log every 6000 ticks (~100 real seconds worth)
const TRAINING_SAVE_INTERVAL: u64 = 60000; // Auto-save every 60000 ticks
const TRAINING_TARGET_TICKS: u64 = 1_000_000; // Default training duration

#[tokio::main]
async fn main() -> Result<(), Box<dyn std::error::Error>> {
    let args: Vec<String> = env::args().collect();

    // Check for help
    if args.iter().any(|arg| arg == "--help" || arg == "-h") {
        print_usage();
        return Ok(());
    }

    // Check for training mode
    let training_mode = args.iter().any(|arg| arg == "--train" || arg == "-t");
    let eval_mode = args.iter().any(|arg| arg == "--eval" || arg == "-e");
    let target_ticks = args
        .iter()
        .position(|arg| arg == "--ticks")
        .and_then(|i| args.get(i + 1))
        .and_then(|s| s.parse().ok())
        .unwrap_or(TRAINING_TARGET_TICKS);

    // Check for load file
    let load_file = args
        .iter()
        .position(|arg| arg == "--load" || arg == "-l")
        .and_then(|i| args.get(i + 1))
        .cloned();

    if training_mode {
        run_training_mode(target_ticks).await
    } else {
        run_visualization_mode(load_file, eval_mode).await
    }
}

fn print_usage() {
    println!("Eon Life Simulation");
    println!();
    println!("USAGE:");
    println!("  simulation_engine [OPTIONS]");
    println!();
    println!("OPTIONS:");
    println!("  --train, -t          Headless training mode (max speed, evolution ON)");
    println!("  --ticks <N>          Training duration (default: 1,000,000)");
    println!("  --load, -l <FILE>    Load saved brains");
    println!("  --eval, -e           Evaluation mode (no reproduction, watch only)");
    println!("  --help, -h           Show this help");
    println!();
    println!("EXAMPLES:");
    println!("  simulation_engine                              # Fresh start, evolution ON");
    println!("  simulation_engine --train --ticks 1000000      # Headless training");
    println!("  simulation_engine --load evolved_brains.json   # Load + continue evolution");
    println!("  simulation_engine --load brains.json --eval    # Load + watch only (frozen)");
}

/// Headless training mode - maximum speed, no rendering
async fn run_training_mode(target_ticks: u64) -> Result<(), Box<dyn std::error::Error>> {
    println!("=== Eon Life Simulation - TRAINING MODE ===");
    println!("Running headless at maximum speed...");
    println!("Target: {} ticks", target_ticks);
    println!();

    // Initialize Python AI engine
    println!("Initializing Python AI engine...");
    ai::python_bridge::init_brain_manager()?;
    println!("AI engine ready!");

    // Create simulation state (no need for Arc/RwLock in single-threaded training)
    let mut state = SimulationState::new(WORLD_WIDTH, WORLD_HEIGHT, INITIAL_AGENTS);

    println!("World: {}x{}", WORLD_WIDTH, WORLD_HEIGHT);
    println!("Initial agents: {}", INITIAL_AGENTS);
    println!();
    println!("Starting training...");
    println!("=========================================");

    let start_time = Instant::now();
    let mut last_log_tick = 0u64;
    let mut last_save_tick = 0u64;
    let mut best_fitness_ever = 0.0f32;
    let mut best_generation_ever = 0u32;

    // Main training loop - no delays, maximum speed
    while state.tick < target_ticks {
        state.tick();

        // Track best stats
        if state.statistics.max_fitness > best_fitness_ever {
            best_fitness_ever = state.statistics.max_fitness;
        }
        if state.statistics.max_generation > best_generation_ever {
            best_generation_ever = state.statistics.max_generation;
        }

        // Log progress periodically
        if state.tick - last_log_tick >= TRAINING_LOG_INTERVAL {
            let elapsed = start_time.elapsed().as_secs_f32();
            let ticks_per_sec = state.tick as f32 / elapsed;
            let progress = (state.tick as f32 / target_ticks as f32) * 100.0;
            let eta_secs = (target_ticks - state.tick) as f32 / ticks_per_sec;

            println!(
                "[Tick {:>8}] {:>5.1}% | Pop: {:>3} ({:>3} mature) | Gen: {:>5.1} (best: {}) | Fitness - Mature: {:>6.1} / Max: {:>6.1} (best ever: {:.1}) | Age: {:.0} | {:.0} ticks/sec | ETA: {:.0}s",
                state.tick,
                progress,
                state.statistics.population,
                state.statistics.mature_population,
                state.statistics.avg_generation,
                best_generation_ever,
                state.statistics.avg_fitness_mature,
                state.statistics.max_fitness,
                best_fitness_ever,
                state.statistics.avg_age,
                ticks_per_sec,
                eta_secs
            );

            state.reset_period_stats();
            last_log_tick = state.tick;
        }

        // Auto-save population periodically
        if state.tick - last_save_tick >= TRAINING_SAVE_INTERVAL {
            let filename = format!("checkpoint_{}.json", state.tick);
            ai::python_bridge::with_brain_manager(|manager| {
                match manager.save_brains(Some(&filename)) {
                    Ok(_) => println!("  → Checkpoint saved: {}", filename),
                    Err(e) => eprintln!("  → Save failed: {}", e),
                }
            });
            last_save_tick = state.tick;
        }
    }

    // Final stats
    let total_time = start_time.elapsed().as_secs_f32();

    println!();
    println!("=========================================");
    println!("TRAINING COMPLETE!");
    println!("=========================================");
    println!("Total ticks: {}", state.tick);
    println!("Total time: {:.1}s", total_time);
    println!(
        "Average speed: {:.0} ticks/second",
        state.tick as f32 / total_time
    );
    println!();
    println!("Evolution Results (Continuous Natural Selection):");
    println!("  Final population: {}", state.statistics.population);
    println!("  Mature agents: {}", state.statistics.mature_population);
    println!("  Max lineage depth: {} generations", best_generation_ever);
    println!("  Best fitness achieved: {:.1}", best_fitness_ever);
    println!(
        "  Avg fitness (mature): {:.1}",
        state.statistics.avg_fitness_mature
    );
    println!();
    println!("Note: Brains evolved through natural selection,");
    println!("not generational wipes. Structural innovations");
    println!("(add_node: 3%, add_connection: 5%) occur at birth.");

    // Final save
    println!();
    println!("Saving evolved genomes...");
    ai::python_bridge::with_brain_manager(|manager| {
        match manager.save_brains(Some("evolved_brains.json")) {
            Ok(_) => println!("  → Saved to: evolved_brains.json"),
            Err(e) => eprintln!("  → Save failed: {}", e),
        }
    });

    println!();
    println!("To visualize, run: cargo run --release -- --load evolved_brains.json");

    Ok(())
}

/// Normal visualization mode with Godot client
async fn run_visualization_mode(
    load_file: Option<String>,
    eval_mode: bool,
) -> Result<(), Box<dyn std::error::Error>> {
    if eval_mode {
        println!("=== Eon Life Simulation - EVALUATION MODE ===");
        println!("Reproduction DISABLED. Watching trained agents only.");
    } else {
        println!("=== Eon Life Simulation - Continuous Evolution ===");
        println!("Agents evolve through natural selection.");
    }
    println!();
    println!("Initializing simulation...");

    // Initialize Python AI engine
    println!("Initializing Python AI engine...");
    ai::python_bridge::init_brain_manager()?;
    println!("AI engine ready!");

    // Create simulation state and control
    let simulation = Arc::new(RwLock::new(SimulationState::new(
        WORLD_WIDTH,
        WORLD_HEIGHT,
        INITIAL_AGENTS,
    )));
    let control = SimulationControl::new();

    // Set eval mode if specified (disables reproduction)
    if eval_mode {
        simulation.write().await.eval_mode = true;
    }

    // Load trained population if specified
    if let Some(ref filename) = load_file {
        println!("Loading trained population from: {}", filename);
        let loaded = ai::python_bridge::with_brain_manager(|manager| manager.load_brains(filename));
        match loaded {
            Ok(true) => {
                println!("Successfully loaded population!");
                // Reinitialize agents with loaded genomes
                let genome_ids: Vec<i32> = ai::python_bridge::with_brain_manager(|manager| {
                    manager.get_genome_ids().unwrap_or_default()
                });
                let mut state = simulation.write().await;
                state.agents.clear();
                for genome_id in genome_ids {
                    let id = format!("genome_{}", genome_id);
                    let position = nalgebra::Vector2::new(
                        rand::random::<f32>() * WORLD_WIDTH * 0.8 + WORLD_WIDTH * 0.1,
                        rand::random::<f32>() * WORLD_HEIGHT * 0.8 + WORLD_HEIGHT * 0.1,
                    );
                    let mut agent = agent::Agent::new(id.clone(), position, 0);
                    agent.genome_id = Some(genome_id);
                    state.agents.insert(id, agent);
                }
                println!(
                    "Initialized {} agents with trained genomes",
                    state.agents.len()
                );
            }
            Ok(false) => eprintln!("Warning: Failed to load population (file not found?)"),
            Err(e) => eprintln!("Warning: Failed to load population: {}", e),
        }
    }

    println!("World: {}x{}", WORLD_WIDTH, WORLD_HEIGHT);
    println!("Initial agents: {}", INITIAL_AGENTS);

    // Clone for simulation loop
    let sim_loop = simulation.clone();
    let control_loop = control.clone();

    // Spawn simulation loop task
    tokio::spawn(async move {
        println!("Starting simulation loop at 60 ticks/second...");

        let base_interval_ms = 16u64; // ~60 FPS base

        loop {
            // Adjust interval based on speed
            let speed = control_loop.get_speed();
            let interval_ms = (base_interval_ms as f32 / speed).max(4.0) as u64;
            tokio::time::sleep(tokio::time::Duration::from_millis(interval_ms)).await;

            // Skip if paused
            if control_loop.is_paused() {
                continue;
            }

            let mut state = sim_loop.write().await;
            state.tick();

            // Print statistics every 60 ticks (1 second at 1x speed)
            if state.tick % 60 == 0 {
                let paused_str = if control_loop.is_paused() {
                    " [PAUSED]"
                } else {
                    ""
                };
                println!(
                    "[Tick {}] Pop: {} ({} mature, age: {:.0}) | Fitness - Mature: {:.1} / Max: {:.1} | Offspring: {:.1} | Births: {} | Deaths: {} | Food: {} | Speed: {:.1}x{}",
                    state.tick,
                    state.statistics.population,
                    state.statistics.mature_population,
                    state.statistics.avg_age,
                    state.statistics.avg_fitness_mature,
                    state.statistics.max_fitness,
                    state.statistics.avg_offspring_count,
                    state.statistics.births_this_period,
                    state.statistics.deaths_this_period,
                    state.food.len(),
                    speed,
                    paused_str
                );
                // Reset period counters after logging
                state.reset_period_stats();
            }
        }
    });

    // Start WebSocket server (this blocks)
    println!("Starting WebSocket server on port {}...", WEBSOCKET_PORT);
    network::start_server(simulation, control, WEBSOCKET_PORT).await?;

    Ok(())
}
