"""
NEAT configuration parameters.
"""

from dataclasses import dataclass, field
from typing import List


@dataclass
class NeatConfig:
    """Configuration for NEAT algorithm."""

    # Network structure
    num_inputs: int = 19  # 8 rays * 2 channels + 3 state vars
    num_outputs: int = 2  # dx, dy movement

    # Initial topology
    # Start with direct input->output connections (minimal network)
    initial_connection_probability: float = 1.0  # Connect all inputs to outputs initially

    # Mutation rates
    weight_mutation_rate: float = 0.8  # Probability of mutating weights
    weight_mutation_power: float = 0.5  # Standard deviation for weight perturbation
    weight_replace_rate: float = 0.1  # Probability of replacing weight entirely

    add_node_rate: float = 0.03  # Probability of adding a new node
    add_connection_rate: float = 0.05  # Probability of adding a new connection

    # Node mutation
    bias_mutation_rate: float = 0.7
    bias_mutation_power: float = 0.5
    bias_replace_rate: float = 0.1

    # Activation mutation
    activation_mutation_rate: float = 0.0  # Keep fixed for simplicity

    # Weight bounds
    weight_min: float = -30.0
    weight_max: float = 30.0
    bias_min: float = -30.0
    bias_max: float = 30.0

    # Speciation
    compatibility_threshold: float = 0.8  # Distance threshold for same species (tuned for weight-based diversity)
    compatibility_disjoint_coefficient: float = 1.0
    compatibility_weight_coefficient: float = 0.8

    # Species management
    species_elitism: int = 2  # Number of species protected from extinction
    min_species_size: int = 2  # Minimum members to keep a species
    max_stagnation: int = 15  # Generations without improvement before extinction

    # Reproduction
    survival_threshold: float = 0.2  # Top percentage of species that reproduce
    elitism: int = 2  # Number of best genomes copied unchanged

    # Crossover
    crossover_rate: float = 0.75  # Probability of crossover vs mutation-only
    interspecies_crossover_rate: float = 0.001  # Rare cross-species breeding

    # Population
    population_size: int = 150

    # Activation functions available
    activation_functions: List[str] = field(default_factory=lambda: ['tanh'])
    default_activation: str = 'tanh'
    output_activation: str = 'tanh'  # Bounded output for movement


# Global innovation number tracker
class InnovationTracker:
    """Tracks innovation numbers for new genes across the population."""

    def __init__(self):
        self.innovation_number = 0
        self.node_id = 0
        # Cache to reuse innovation numbers for same structural changes
        self.innovations = {}  # (in_node, out_node) -> innovation_number

    def get_innovation(self, in_node: int, out_node: int) -> int:
        """Get or create innovation number for a connection."""
        key = (in_node, out_node)
        if key not in self.innovations:
            self.innovations[key] = self.innovation_number
            self.innovation_number += 1
        return self.innovations[key]

    def get_new_node_id(self) -> int:
        """Get a new unique node ID."""
        node_id = self.node_id
        self.node_id += 1
        return node_id

    def reset_for_generation(self):
        """Reset innovation cache for new generation."""
        # Keep innovation numbers, but clear cache so same mutations
        # in different genomes get same innovation number within generation
        self.innovations.clear()

    def set_initial_state(self, max_node_id: int, max_innovation: int):
        """Set initial state after creating initial population."""
        self.node_id = max_node_id + 1
        self.innovation_number = max_innovation + 1


# Global tracker instance
_innovation_tracker = InnovationTracker()


def get_innovation_tracker() -> InnovationTracker:
    """Get the global innovation tracker."""
    return _innovation_tracker
