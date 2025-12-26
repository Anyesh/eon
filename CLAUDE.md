# Eon - Artificial Life Simulator

Primitive agents discover survival through evolution. No hardcoded behaviors - everything emerges from natural selection.

## Architecture

```
Rust Simulation (60 ticks/sec)
  ├── Vision rays → Python NEAT brain → movement
  ├── Energy/food/reproduction mechanics
  └── WebSocket → Godot client (visualization)
```

**Stack:** Rust (simulation) + Python/PyO3 (NEAT brains) + Godot 4.5.1 (client)

## Quick Start

```bash
# Run simulation
cd simulation-engine && cargo run --release

# Headless training (faster)
cargo run --release -- --train --ticks 1000000

# Load evolved brains
cargo run --release -- --load evolved_brains.json
```

## Core Mechanics

### Energy System
- Food gives 40-60 energy (modified by absorption rate)
- Base drain: 0.04/tick + movement cost + idle penalty
- Metabolism trait (0.8-1.2) scales energy burn rate
- Death when energy ≤ 0

### Life Cycle

| Stage | Age (ticks) | Age (sec) | Notes |
|-------|-------------|-----------|-------|
| Youth | 0-90 | 0-1.5 | Cannot reproduce |
| Prime | 90-600 | 1.5-10 | 100% food absorption |
| Mature | 600-2700 | 10-45 | Absorption decays to 70% |
| Elder | 2700-3600 | 45-60 | Cannot reproduce, 70% absorption |
| Senescent | 3600+ | 60+ | +50-100% energy drain |

### Reproduction
- Requires: age 90-2700, energy > 60%
- Sexual: male + female within 70 units
- Cost: 20 energy per parent
- Offspring inherits: NEAT genome (crossover + mutation), metabolism (avg + mutation)

### Predators
- 4 predators spawn in the world (moving red threats)
- Chase nearest agent within 250 unit detection radius
- Speed: 40 (80% of agent max speed - escapable)
- On contact: 50 energy drain (survivable if healthy)
- Wander randomly when no agents nearby

### NEAT Brain
- **Inputs (19):** 8 vision rays × 2 channels (food, danger) + energy + velocity_x + velocity_y
- **Danger channel:** Predators (1.0), Obstacles (0.8), Walls (0.5)
- **Outputs (2):** move_x, move_y (-1 to 1)
- **Mutations at birth:** 80% weight change, 5% add connection, 3% add node

## Configuration

### World (main.rs)
```rust
WORLD_SIZE: 1500×1500
INITIAL_AGENTS: 80
```

### Population (simulation/mod.rs)
```rust
MAX_POPULATION: 200      // Hard cap
CARRYING_CAPACITY: 100   // Soft limit, reproduction slows above this
MAX_FOOD: 450
INITIAL_PREDATORS: 4     // Moving threats
PREDATOR_DAMAGE: 50      // Energy drain on contact
```

### Life Cycle (simulation/mod.rs)
```rust
MIN_REPRODUCTION_AGE: 90    // 1.5 sec
MAX_REPRODUCTION_AGE: 2700  // 45 sec (fertility window)
PRIME_AGE_END: 600          // 10 sec (full absorption until here)
SENESCENCE_AGE_START: 3600  // 60 sec (+50% energy drain)
DEEP_SENESCENCE_AGE: 4200   // 70 sec (+100% energy drain)
```

### Agent (agent/mod.rs)
```rust
ELDER_AGE_START: 1800       // 30 sec (absorption floors at 70%)
PRIME_ABSORPTION_RATE: 1.0  // 100%
ELDER_ABSORPTION_RATE: 0.70 // 70% floor
```

### Metabolism
- Inherited from parents: `(p1 + p2) / 2 + random(-0.05, 0.05)`
- Range: 0.8 (efficient) to 1.2 (fast burn)
- Affects: energy depletion rate

## Key Files

| File | Purpose |
|------|---------|
| `simulation-engine/src/main.rs` | Entry point, world size |
| `simulation-engine/src/simulation/mod.rs` | Main loop, life cycle, reproduction |
| `simulation-engine/src/agent/mod.rs` | Agent struct, energy absorption |
| `simulation-engine/src/ai/python_bridge.rs` | Rust ↔ Python NEAT interface |
| `ai-engine/src/neat/` | NEAT genome, network, population |
| `godot-client/scripts/Main.gd` | Visualization client |

## Evolution Flow

1. Agents spawn with random NEAT genomes
2. Brain processes vision → outputs movement
3. Find food → gain energy → survive longer
4. Avoid predators → don't lose energy
5. Find mate → reproduce → pass genes (with mutations)
6. Age → absorption decays → eventually die
7. Bad genes die out, good genes spread

**No fitness function.** Survival IS the fitness. Natural selection handles the rest.

## Controls (Godot Client)

- **Space:** Pause/Resume
- **+/-:** Speed (0.25x - 20x)
- **WASD/Arrows:** Pan camera
- **Mouse wheel:** Zoom
- **Ctrl+S:** Save simulation

## Technical Notes

### Why boom-bust cycles?
Population peaks at ~150, then declines as agents age past fertility (2700 ticks). When pop drops below 20, system respawns with cloned + fresh genes. This creates evolutionary pressure and prevents stagnation.

### Why metabolism trait?
Creates diverse survival strategies. High metabolism agents burn energy faster but may be more active. Low metabolism agents are efficient but slower. Natural selection finds the balance.

### Why age-based absorption decay?
Prevents immortal "optimal" agents from dominating forever. Forces gene propagation while young. Creates realistic life cycle pressure.

### Hall of Fame
Top 50 genomes (fitness ≥ 30) are preserved permanently. Used for respawning when population crashes. Ensures evolution never loses good discoveries.

### Why predators?
Static obstacles don't create enough evolutionary pressure. Predators add moving threats that require:
- Spatial awareness (detect predator in vision)
- Evasive behavior (move away from danger)
- Risk/reward balance (food vs. safety)
Agents that can't learn to avoid predators die quickly, creating strong selection pressure for avoidance behavior.
