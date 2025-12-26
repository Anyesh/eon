"""
Agent brain manager using NEAT (NeuroEvolution of Augmenting Topologies).

NEAT evolves both the topology and weights of neural networks.
Key features:
- Starts with minimal networks and grows complexity
- Speciation protects innovation
- Per-agent genomes (no shared policy problem)
- Works with sparse rewards (fitness = food eaten)
"""

import os
from typing import Optional, Dict, List, Tuple
from datetime import datetime

# Import NEAT components
import sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from neat import Population, NeatConfig

# Directory for saving/loading brain states
SAVE_DIR = "../saves"


class BrainManager:
    """
    Manages all agent brains using NEAT.
    Provides interface for Rust to interact with Python.
    """

    def __init__(self):
        # NEAT configuration
        self.config = NeatConfig(
            num_inputs=19,  # 8 rays * 2 channels + 3 state vars (energy, vx, vy)
            num_outputs=2,  # dx, dy movement
            population_size=150,
            # Mutation rates
            weight_mutation_rate=0.8,
            weight_mutation_power=0.5,
            add_node_rate=0.03,
            add_connection_rate=0.05,
            # Speciation
            compatibility_threshold=0.8,
            compatibility_weight_coefficient=0.8,
            max_stagnation=15,
            # Reproduction
            survival_threshold=0.2,
            elitism=2,
            crossover_rate=0.75
        )

        # NEAT population
        self.population = Population(self.config)

        # Track active agents (genome_id -> is_alive)
        self.active_agents: Dict[int, bool] = {}

        self._initialized = False

        print("BrainManager initialized with NEAT")

    def initialize_population(self):
        """Initialize the NEAT population with minimal genomes."""
        if self._initialized:
            return

        self.population.initialize()

        # Mark all initial genomes as active
        for genome_id in self.population.get_genome_ids():
            self.active_agents[genome_id] = True

        self._initialized = True
        print(f"Population initialized: {len(self.active_agents)} agents")

    def create_brain(self, agent_id: int, num_vision_rays: int = 8, genome=None) -> bool:
        """
        Create a new brain for an agent.

        Args:
            agent_id: Unique agent identifier
            num_vision_rays: Number of vision rays (not used - config determines this)
            genome: Ignored - NEAT creates its own genomes

        Returns:
            True if created successfully
        """
        # Ensure population is initialized
        if not self._initialized:
            self.initialize_population()

        # If this is an existing genome ID, just mark it active
        if agent_id in self.population.genomes:
            self.active_agents[agent_id] = True
            return True

        # Create new genome (will be minimal structure)
        new_id = self.population.create_genome()
        self.active_agents[new_id] = True

        return True

    def create_offspring_brain(self, offspring_id: int, parent_id: int,
                                num_vision_rays: int = 8, mutation_rate: float = 0.3) -> bool:
        """
        Create a brain for offspring by mutating parent's genome.

        Args:
            offspring_id: Unique identifier for offspring
            parent_id: Parent agent identifier
            num_vision_rays: Ignored (config determines structure)
            mutation_rate: Ignored (NEAT uses its own mutation rates)

        Returns:
            True if created successfully
        """
        # Create offspring genome from parent
        new_id = self.population.create_genome(parent_id)

        # Track the mapping (offspring_id from Rust -> new_id in NEAT)
        # For simplicity, we'll use NEAT's internal IDs
        self.active_agents[new_id] = True

        return True

    def remove_brain(self, agent_id: int) -> bool:
        """Remove a brain when agent dies."""
        if agent_id in self.active_agents:
            self.active_agents[agent_id] = False
            return True
        return False

    def think(self, agent_id: int, vision_signals: list, energy: float,
              velocity_x: float, velocity_y: float) -> Tuple[float, float]:
        """
        Get movement decision from an agent's brain.

        Args:
            agent_id: Agent identifier (genome_id in NEAT)
            vision_signals: List of vision channel values (16 values for 8 rays * 2 channels)
            energy: Current energy (0-100)
            velocity_x: Current velocity X
            velocity_y: Current velocity Y

        Returns:
            Tuple of (move_x, move_y) between -1 and 1
        """
        # Ensure population is initialized
        if not self._initialized:
            self.initialize_population()

        # Normalize inputs
        energy_norm = energy / 100.0
        vel_x_norm = velocity_x / 50.0  # max_speed = 50
        vel_y_norm = velocity_y / 50.0

        # Combine all inputs: vision (16) + energy (1) + velocity (2) = 19
        inputs = list(vision_signals) + [energy_norm, vel_x_norm, vel_y_norm]

        # Run forward pass through NEAT network
        outputs = self.population.forward(agent_id, inputs)

        return outputs  # (move_x, move_y)

    def batch_think(self, batch_data: list) -> list:
        """
        Process multiple agents in batch.

        Args:
            batch_data: List of tuples (agent_id, vision_signals, energy, vx, vy)

        Returns:
            List of tuples (move_x, move_y)
        """
        results = []
        for agent_id, vision_signals, energy, vx, vy in batch_data:
            result = self.think(agent_id, vision_signals, energy, vx, vy)
            results.append(result)
        return results

    def set_fitness(self, agent_id: int, fitness: float):
        """Set the fitness for an agent."""
        self.population.set_fitness(agent_id, fitness)

    def get_fitness(self, agent_id: int) -> float:
        """Get the fitness of an agent."""
        return self.population.get_fitness(agent_id)


    def get_genome_ids(self) -> List[int]:
        """Get all genome IDs in the current population."""
        return self.population.get_genome_ids()

    def get_stats(self) -> dict:
        """Get current population statistics."""
        return self.population.get_stats()

    def save_brains(self, filename: str = None) -> str:
        """
        Save NEAT population to file.

        Args:
            filename: Optional filename. If None, generates timestamped filename.

        Returns:
            The filename that was used for saving
        """
        os.makedirs(SAVE_DIR, exist_ok=True)

        if filename is None:
            timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
            filename = f"neat_population_{timestamp}.json"

        filepath = os.path.join(SAVE_DIR, filename)
        self.population.save(filepath)

        return filename

    def load_brains(self, filename: str) -> bool:
        """
        Load NEAT population from file.

        Args:
            filename: Filename to load from (in saves directory)

        Returns:
            True if loaded successfully, False otherwise
        """
        filepath = os.path.join(SAVE_DIR, filename)

        success = self.population.load(filepath)

        if success:
            # Update active agents
            self.active_agents.clear()
            for genome_id in self.population.get_genome_ids():
                self.active_agents[genome_id] = True
            self._initialized = True

        return success

    def list_saves(self) -> List[str]:
        """
        List all available save files.

        Returns:
            List of save filenames
        """
        if not os.path.exists(SAVE_DIR):
            return []

        files = [f for f in os.listdir(SAVE_DIR) if f.endswith('.json')]
        files.sort(reverse=True)  # Most recent first
        return files



    def get_generation(self) -> int:
        """Get current generation number."""
        return self.population.generation

    def get_best_fitness(self) -> float:
        """Get the best fitness ever achieved."""
        return self.population.best_fitness_ever

    def get_learning_mode(self) -> str:
        """Get current learning mode (always 'neat')."""
        return 'neat'

    def create_genome(self, parent_id: Optional[int] = None) -> int:
        """Create a new genome, optionally as offspring of a parent."""
        return self.population.create_genome(parent_id)

    def create_offspring_crossover(self, parent1_id: int, parent2_id: int) -> int:
        """Create offspring by crossing over two parents."""
        return self.population.create_offspring_crossover(parent1_id, parent2_id)

    def remove_genome(self, genome_id: int) -> bool:
        """Remove a genome from the population."""
        if genome_id in self.active_agents:
            del self.active_agents[genome_id]
        return self.population.remove_genome(genome_id)

    def genome_exists(self, genome_id: int) -> bool:
        """Check if a genome exists in the population."""
        return self.population.genome_exists(genome_id)

    def get_genetic_diversity(self) -> float:
        """Get genetic diversity of the population (0.0 = clones, 1.0 = max diversity)."""
        return self.population.get_genetic_diversity()

    def get_unique_lineages(self) -> int:
        """Get number of unique genetic lineages (species)."""
        return self.population.get_unique_lineages()


# Global instance for Rust to use
_brain_manager = BrainManager()


def get_brain_manager() -> BrainManager:
    """Get the global brain manager instance."""
    return _brain_manager
