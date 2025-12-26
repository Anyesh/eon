"""
NEAT Population manager.

Manages the complete evolutionary process:
- Initial population creation
- Fitness evaluation
- Speciation
- Selection and reproduction
- Statistics tracking
"""

import json
import os
from typing import Dict, List, Optional, Callable
from datetime import datetime

from .genome import Genome
from .network import NeatNetwork
from .species import SpeciesManager
from .config import NeatConfig, get_innovation_tracker


class Population:
    """
    NEAT Population - manages evolution of neural network genomes.
    """

    def __init__(self, config: Optional[NeatConfig] = None):
        self.config = config or NeatConfig()
        self.genomes: Dict[int, Genome] = {}  # genome_id -> Genome
        self.networks: Dict[int, NeatNetwork] = {}  # genome_id -> Network
        self.species_manager = SpeciesManager(self.config)
        self.generation = 0
        self.next_genome_id = 0
        self.best_genome: Optional[Genome] = None
        self.best_fitness_ever = 0.0

        # Statistics
        self.stats_history: List[dict] = []

    def initialize(self):
        """Create initial population of minimal genomes."""
        tracker = get_innovation_tracker()

        for _ in range(self.config.population_size):
            genome = Genome(self.config, self.next_genome_id)
            genome.initialize_minimal()
            self.genomes[self.next_genome_id] = genome
            self.networks[self.next_genome_id] = NeatNetwork(genome)
            self.next_genome_id += 1

        # Set innovation tracker state based on initial genomes
        max_innovation = max(g.get_max_innovation() for g in self.genomes.values())
        max_node = max(max(g.nodes.keys()) for g in self.genomes.values())
        tracker.set_initial_state(max_node, max_innovation)

        # Initial speciation
        self.species_manager.speciate(list(self.genomes.values()))

        print(f"Initialized population with {len(self.genomes)} genomes")
        print(f"Initial species: {len(self.species_manager.species)}")

    def get_network(self, genome_id: int) -> Optional[NeatNetwork]:
        """Get the network for a genome."""
        return self.networks.get(genome_id)

    def create_genome(self, parent_id: Optional[int] = None) -> int:
        """
        Create a new genome, optionally as offspring of a parent.

        Returns the new genome ID.
        """
        if parent_id is not None and parent_id in self.genomes:
            # Create offspring by mutating parent
            parent = self.genomes[parent_id]
            genome = parent.copy()
            genome.id = self.next_genome_id
            genome.fitness = 0.0
            genome.mutate()
        else:
            # Create new minimal genome
            genome = Genome(self.config, self.next_genome_id)
            genome.initialize_minimal()

        self.genomes[self.next_genome_id] = genome
        self.networks[self.next_genome_id] = NeatNetwork(genome)

        genome_id = self.next_genome_id
        self.next_genome_id += 1

        return genome_id

    def remove_genome(self, genome_id: int) -> bool:
        """Remove a genome from the population."""
        if genome_id in self.genomes:
            del self.genomes[genome_id]
            if genome_id in self.networks:
                del self.networks[genome_id]
            return True
        return False

    def create_offspring_crossover(self, parent1_id: int, parent2_id: int) -> int:
        """
        Create offspring by crossing over two parent genomes.

        This implements sexual reproduction where the child inherits
        genes from both parents according to NEAT crossover rules.

        Args:
            parent1_id: Genome ID of first parent
            parent2_id: Genome ID of second parent

        Returns:
            The new genome ID of the offspring
        """
        from .genome import crossover

        # Handle missing parents - fallback to mutation-only reproduction
        if parent1_id not in self.genomes and parent2_id not in self.genomes:
            # Both missing, create new minimal genome
            genome = Genome(self.config, self.next_genome_id)
            genome.initialize_minimal()
        elif parent1_id not in self.genomes:
            # Only parent2 available, clone and mutate
            parent = self.genomes[parent2_id]
            genome = parent.copy()
            genome.id = self.next_genome_id
            genome.fitness = 0.0
            genome.mutate()
        elif parent2_id not in self.genomes:
            # Only parent1 available, clone and mutate
            parent = self.genomes[parent1_id]
            genome = parent.copy()
            genome.id = self.next_genome_id
            genome.fitness = 0.0
            genome.mutate()
        else:
            # Both parents available - crossover!
            parent1 = self.genomes[parent1_id]
            parent2 = self.genomes[parent2_id]

            # Create child through crossover
            genome = crossover(parent1, parent2, self.next_genome_id)
            genome.mutate()  # Post-crossover mutation for variation

        # Register the new genome
        self.genomes[self.next_genome_id] = genome
        self.networks[self.next_genome_id] = NeatNetwork(genome)

        genome_id = self.next_genome_id
        self.next_genome_id += 1

        return genome_id

    def set_fitness(self, genome_id: int, fitness: float):
        """Set the fitness for a genome."""
        if genome_id in self.genomes:
            self.genomes[genome_id].fitness = fitness

            # Track best ever
            if fitness > self.best_fitness_ever:
                self.best_fitness_ever = fitness
                self.best_genome = self.genomes[genome_id].copy()

    def get_fitness(self, genome_id: int) -> float:
        """Get the fitness of a genome."""
        if genome_id in self.genomes:
            return self.genomes[genome_id].fitness
        return 0.0

    def forward(self, genome_id: int, inputs: list) -> tuple:
        """
        Run forward pass for a genome.

        Args:
            genome_id: The genome/agent ID
            inputs: List of input values

        Returns:
            Tuple of output values
        """
        import numpy as np

        if genome_id not in self.networks:
            return (0.0, 0.0)

        network = self.networks[genome_id]
        outputs = network.forward(np.array(inputs, dtype=np.float32))

        return tuple(float(o) for o in outputs)


    def get_stats(self) -> dict:
        """Get current population statistics."""
        fitnesses = [g.fitness for g in self.genomes.values()]
        complexities = [g.complexity() for g in self.genomes.values()]

        return {
            'generation': self.generation,
            'population_size': len(self.genomes),
            'num_species': len(self.species_manager.species),
            'best_fitness': max(fitnesses) if fitnesses else 0,
            'avg_fitness': sum(fitnesses) / len(fitnesses) if fitnesses else 0,
            'best_fitness_ever': self.best_fitness_ever,
            'avg_complexity': sum(complexities) / len(complexities) if complexities else 0
        }

    def save(self, filepath: str):
        """Save population to file."""
        data = {
            'version': 1,
            'timestamp': datetime.now().isoformat(),
            'generation': self.generation,
            'next_genome_id': self.next_genome_id,
            'best_fitness_ever': self.best_fitness_ever,
            'config': {
                'num_inputs': self.config.num_inputs,
                'num_outputs': self.config.num_outputs,
                'population_size': self.config.population_size
            },
            'genomes': [g.to_dict() for g in self.genomes.values()],
            'best_genome': self.best_genome.to_dict() if self.best_genome else None,
            'stats_history': self.stats_history[-100:]  # Keep last 100
        }

        os.makedirs(os.path.dirname(filepath) if os.path.dirname(filepath) else '.', exist_ok=True)
        with open(filepath, 'w') as f:
            json.dump(data, f)

        print(f"Saved population to {filepath}")

    def load(self, filepath: str) -> bool:
        """Load population from file."""
        if not os.path.exists(filepath):
            print(f"File not found: {filepath}")
            return False

        try:
            with open(filepath, 'r') as f:
                data = json.load(f)

            self.generation = data['generation']
            self.next_genome_id = data['next_genome_id']
            self.best_fitness_ever = data['best_fitness_ever']
            self.stats_history = data.get('stats_history', [])

            # Load genomes
            self.genomes.clear()
            self.networks.clear()

            for genome_data in data['genomes']:
                genome = Genome.from_dict(genome_data, self.config)
                self.genomes[genome.id] = genome
                self.networks[genome.id] = NeatNetwork(genome)

            # Load best genome
            if data.get('best_genome'):
                self.best_genome = Genome.from_dict(data['best_genome'], self.config)

            # Re-speciate
            self.species_manager.speciate(list(self.genomes.values()))

            print(f"Loaded population from {filepath}")
            print(f"  Generation: {self.generation}")
            print(f"  Genomes: {len(self.genomes)}")
            print(f"  Best fitness ever: {self.best_fitness_ever}")

            return True

        except Exception as e:
            print(f"Error loading population: {e}")
            return False

    def get_genome_ids(self) -> List[int]:
        """Get all genome IDs in the population."""
        return list(self.genomes.keys())

    def genome_exists(self, genome_id: int) -> bool:
        """Check if a genome exists in the population."""
        return genome_id in self.genomes

    def get_genetic_diversity(self) -> float:
        """
        Calculate genetic diversity of the population.

        Returns a value between 0.0 (all clones) and 1.0 (maximum diversity).
        Uses connection weight variance and structural differences.
        """
        if len(self.genomes) < 2:
            return 0.0

        genomes = list(self.genomes.values())

        # Calculate average pairwise distance
        total_distance = 0.0
        num_pairs = 0

        for i, g1 in enumerate(genomes):
            for g2 in genomes[i+1:]:
                # Structural difference: different connections
                g1_innovations = set(g1.connections.keys())
                g2_innovations = set(g2.connections.keys())

                union = g1_innovations | g2_innovations
                intersection = g1_innovations & g2_innovations

                if len(union) > 0:
                    structural_diff = 1.0 - (len(intersection) / len(union))
                else:
                    structural_diff = 0.0

                # Weight difference for shared connections
                weight_diff = 0.0
                if intersection:
                    for inn in intersection:
                        w1 = g1.connections[inn].weight
                        w2 = g2.connections[inn].weight
                        weight_diff += abs(w1 - w2)
                    weight_diff /= len(intersection)

                # Combined distance (weight structural more heavily)
                distance = 0.7 * structural_diff + 0.3 * min(weight_diff, 1.0)
                total_distance += distance
                num_pairs += 1

        if num_pairs == 0:
            return 0.0

        return total_distance / num_pairs

    def get_unique_lineages(self) -> int:
        """
        Count unique genetic lineages based on structural similarity.

        Returns the approximate number of distinct "families" in the population.
        """
        if len(self.genomes) == 0:
            return 0

        # Re-speciate to get accurate count (species drift over time)
        self.species_manager.speciate(list(self.genomes.values()))

        # Return species count as lineages
        return len(self.species_manager.species)
