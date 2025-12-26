"""
NEAT Genome - represents the genotype of a neural network.

A genome consists of:
- Node genes: Define the nodes (neurons) in the network
- Connection genes: Define the connections between nodes with weights

Key concepts:
- Innovation numbers: Historical markers for crossover alignment
- Node types: INPUT, OUTPUT, HIDDEN
- Enabled/disabled connections for structural mutations
"""

import random
import copy
from dataclasses import dataclass, field
from typing import Dict, List, Optional, Tuple
from enum import Enum

from .config import NeatConfig, get_innovation_tracker


class NodeType(Enum):
    INPUT = 0
    OUTPUT = 1
    HIDDEN = 2
    BIAS = 3  # Constant 1.0 input


@dataclass
class NodeGene:
    """Represents a node (neuron) in the network."""
    id: int
    type: NodeType
    bias: float = 0.0
    activation: str = 'tanh'

    def copy(self) -> 'NodeGene':
        return NodeGene(
            id=self.id,
            type=self.type,
            bias=self.bias,
            activation=self.activation
        )


@dataclass
class ConnectionGene:
    """Represents a connection between two nodes."""
    innovation: int  # Historical marking for crossover
    in_node: int  # Source node ID
    out_node: int  # Target node ID
    weight: float
    enabled: bool = True

    def copy(self) -> 'ConnectionGene':
        return ConnectionGene(
            innovation=self.innovation,
            in_node=self.in_node,
            out_node=self.out_node,
            weight=self.weight,
            enabled=self.enabled
        )


class Genome:
    """
    NEAT Genome - the genetic representation of a neural network.
    """

    def __init__(self, config: NeatConfig, genome_id: int = 0):
        self.config = config
        self.id = genome_id
        self.nodes: Dict[int, NodeGene] = {}  # node_id -> NodeGene
        self.connections: Dict[int, ConnectionGene] = {}  # innovation -> ConnectionGene
        self.fitness: float = 0.0
        self.adjusted_fitness: float = 0.0
        self.species_id: Optional[int] = None

    def initialize_minimal(self):
        """
        Create a minimal fully-connected network.
        All inputs connected directly to outputs (no hidden nodes).
        """
        tracker = get_innovation_tracker()

        # Create input nodes (IDs 0 to num_inputs-1)
        for i in range(self.config.num_inputs):
            self.nodes[i] = NodeGene(
                id=i,
                type=NodeType.INPUT,
                bias=0.0,
                activation='identity'  # Input nodes just pass through
            )

        # Create output nodes (IDs num_inputs to num_inputs+num_outputs-1)
        output_start = self.config.num_inputs
        for i in range(self.config.num_outputs):
            node_id = output_start + i
            self.nodes[node_id] = NodeGene(
                id=node_id,
                type=NodeType.OUTPUT,
                bias=0.0,
                activation=self.config.output_activation
            )

        # Create connections from all inputs to all outputs
        for in_id in range(self.config.num_inputs):
            for out_offset in range(self.config.num_outputs):
                out_id = output_start + out_offset

                if random.random() < self.config.initial_connection_probability:
                    innovation = tracker.get_innovation(in_id, out_id)
                    weight = random.gauss(0, 1)
                    self.connections[innovation] = ConnectionGene(
                        innovation=innovation,
                        in_node=in_id,
                        out_node=out_id,
                        weight=weight,
                        enabled=True
                    )

    def mutate(self):
        """Apply all mutation operators to this genome."""
        # Weight mutations (most common)
        if random.random() < self.config.weight_mutation_rate:
            self._mutate_weights()

        # Bias mutations
        if random.random() < self.config.bias_mutation_rate:
            self._mutate_biases()

        # Structural mutations (less common)
        if random.random() < self.config.add_connection_rate:
            self._mutate_add_connection()

        if random.random() < self.config.add_node_rate:
            self._mutate_add_node()

    def _mutate_weights(self):
        """Mutate connection weights."""
        for conn in self.connections.values():
            if random.random() < self.config.weight_replace_rate:
                # Replace with new random weight
                conn.weight = random.gauss(0, 1)
            else:
                # Perturb existing weight
                conn.weight += random.gauss(0, self.config.weight_mutation_power)

            # Clamp to bounds
            conn.weight = max(self.config.weight_min,
                            min(self.config.weight_max, conn.weight))

    def _mutate_biases(self):
        """Mutate node biases."""
        for node in self.nodes.values():
            if node.type in (NodeType.OUTPUT, NodeType.HIDDEN):
                if random.random() < self.config.bias_replace_rate:
                    node.bias = random.gauss(0, 1)
                else:
                    node.bias += random.gauss(0, self.config.bias_mutation_power)

                node.bias = max(self.config.bias_min,
                              min(self.config.bias_max, node.bias))

    def _mutate_add_connection(self):
        """Add a new connection between two previously unconnected nodes."""
        tracker = get_innovation_tracker()

        # Get possible source nodes (inputs and hidden)
        possible_inputs = [n.id for n in self.nodes.values()
                         if n.type in (NodeType.INPUT, NodeType.HIDDEN)]

        # Get possible target nodes (outputs and hidden)
        possible_outputs = [n.id for n in self.nodes.values()
                          if n.type in (NodeType.OUTPUT, NodeType.HIDDEN)]

        if not possible_inputs or not possible_outputs:
            return

        # Try to find an unconnected pair
        for _ in range(20):  # Max attempts
            in_node = random.choice(possible_inputs)
            out_node = random.choice(possible_outputs)

            # Don't connect to self
            if in_node == out_node:
                continue

            # Don't create cycles (input -> hidden is ok, hidden -> input is not)
            if self.nodes[in_node].type == NodeType.HIDDEN and \
               self.nodes[out_node].type == NodeType.INPUT:
                continue

            # Check if connection already exists
            existing = any(c.in_node == in_node and c.out_node == out_node
                          for c in self.connections.values())
            if existing:
                continue

            # Add new connection
            innovation = tracker.get_innovation(in_node, out_node)
            self.connections[innovation] = ConnectionGene(
                innovation=innovation,
                in_node=in_node,
                out_node=out_node,
                weight=random.gauss(0, 1),
                enabled=True
            )
            return

    def _mutate_add_node(self):
        """
        Add a new node by splitting an existing connection.

        Old: A --w--> B
        New: A --1--> C --w--> B

        The old connection is disabled, and two new connections are created.
        The weight to the new node is 1, preserving the original behavior initially.
        """
        if not self.connections:
            return

        # Choose a random enabled connection to split
        enabled_connections = [c for c in self.connections.values() if c.enabled]
        if not enabled_connections:
            return

        conn = random.choice(enabled_connections)

        # Disable the old connection
        conn.enabled = False

        tracker = get_innovation_tracker()

        # Create new hidden node
        new_node_id = tracker.get_new_node_id()
        self.nodes[new_node_id] = NodeGene(
            id=new_node_id,
            type=NodeType.HIDDEN,
            bias=0.0,
            activation=self.config.default_activation
        )

        # Create connection from input to new node (weight = 1)
        innov1 = tracker.get_innovation(conn.in_node, new_node_id)
        self.connections[innov1] = ConnectionGene(
            innovation=innov1,
            in_node=conn.in_node,
            out_node=new_node_id,
            weight=1.0,
            enabled=True
        )

        # Create connection from new node to output (weight = old weight)
        innov2 = tracker.get_innovation(new_node_id, conn.out_node)
        self.connections[innov2] = ConnectionGene(
            innovation=innov2,
            in_node=new_node_id,
            out_node=conn.out_node,
            weight=conn.weight,
            enabled=True
        )

    def copy(self) -> 'Genome':
        """Create a deep copy of this genome."""
        new_genome = Genome(self.config, self.id)
        new_genome.nodes = {k: v.copy() for k, v in self.nodes.items()}
        new_genome.connections = {k: v.copy() for k, v in self.connections.items()}
        new_genome.fitness = self.fitness
        new_genome.adjusted_fitness = self.adjusted_fitness
        new_genome.species_id = self.species_id
        return new_genome

    def distance(self, other: 'Genome') -> float:
        """
        Calculate genetic distance to another genome.
        Used for speciation.

        Distance = c1 * (E + D) / N + c2 * W

        Where:
        - E = number of excess genes
        - D = number of disjoint genes
        - W = average weight difference of matching genes
        - N = number of genes in larger genome (1 if < 20 genes)
        - c1, c2 = coefficients from config
        """
        # Get all innovation numbers
        self_innovations = set(self.connections.keys())
        other_innovations = set(other.connections.keys())

        # Matching genes (same innovation number)
        matching = self_innovations & other_innovations

        # Disjoint and excess genes
        all_innovations = self_innovations | other_innovations
        non_matching = all_innovations - matching

        if not all_innovations:
            return 0.0

        # Calculate weight difference for matching genes
        weight_diff = 0.0
        if matching:
            for innov in matching:
                weight_diff += abs(self.connections[innov].weight -
                                 other.connections[innov].weight)
            weight_diff /= len(matching)

        # N = max genes, but at least 1
        n = max(len(self.connections), len(other.connections), 1)
        if n < 20:
            n = 1  # Don't normalize for small genomes

        # Calculate distance
        distance = (self.config.compatibility_disjoint_coefficient * len(non_matching) / n +
                   self.config.compatibility_weight_coefficient * weight_diff)

        return distance

    def size(self) -> Tuple[int, int]:
        """Return (num_nodes, num_connections)."""
        return len(self.nodes), len(self.connections)

    def complexity(self) -> int:
        """Return a measure of genome complexity."""
        return len(self.nodes) + len(self.connections)

    def get_max_innovation(self) -> int:
        """Get the highest innovation number in this genome."""
        if not self.connections:
            return -1
        return max(self.connections.keys())

    def to_dict(self) -> dict:
        """Serialize genome to dictionary for saving."""
        return {
            'id': self.id,
            'fitness': self.fitness,
            'nodes': [
                {
                    'id': n.id,
                    'type': n.type.value,
                    'bias': n.bias,
                    'activation': n.activation
                }
                for n in self.nodes.values()
            ],
            'connections': [
                {
                    'innovation': c.innovation,
                    'in_node': c.in_node,
                    'out_node': c.out_node,
                    'weight': c.weight,
                    'enabled': c.enabled
                }
                for c in self.connections.values()
            ]
        }

    @classmethod
    def from_dict(cls, data: dict, config: NeatConfig) -> 'Genome':
        """Deserialize genome from dictionary."""
        genome = cls(config, data['id'])
        genome.fitness = data.get('fitness', 0.0)

        for node_data in data['nodes']:
            genome.nodes[node_data['id']] = NodeGene(
                id=node_data['id'],
                type=NodeType(node_data['type']),
                bias=node_data['bias'],
                activation=node_data['activation']
            )

        for conn_data in data['connections']:
            genome.connections[conn_data['innovation']] = ConnectionGene(
                innovation=conn_data['innovation'],
                in_node=conn_data['in_node'],
                out_node=conn_data['out_node'],
                weight=conn_data['weight'],
                enabled=conn_data['enabled']
            )

        return genome


def crossover(parent1: Genome, parent2: Genome, child_id: int) -> Genome:
    """
    Create offspring by crossing over two parent genomes.

    NEAT crossover rules:
    - Matching genes: randomly inherit from either parent
    - Disjoint/excess genes: inherit from fitter parent only
    - If equal fitness, inherit disjoint/excess from both randomly
    """
    # Ensure parent1 is the fitter one (or equal)
    if parent2.fitness > parent1.fitness:
        parent1, parent2 = parent2, parent1

    child = Genome(parent1.config, child_id)

    # Inherit nodes from fitter parent
    child.nodes = {k: v.copy() for k, v in parent1.nodes.items()}

    # Also add any hidden nodes from parent2 that we might inherit connections for
    for node_id, node in parent2.nodes.items():
        if node_id not in child.nodes and node.type == NodeType.HIDDEN:
            # Will add if we inherit a connection that uses this node
            pass

    # Crossover connections
    p1_innovations = set(parent1.connections.keys())
    p2_innovations = set(parent2.connections.keys())

    for innov in p1_innovations | p2_innovations:
        if innov in p1_innovations and innov in p2_innovations:
            # Matching gene - randomly choose parent
            if random.random() < 0.5:
                child.connections[innov] = parent1.connections[innov].copy()
            else:
                child.connections[innov] = parent2.connections[innov].copy()

            # Randomly disable if either parent has it disabled
            if not parent1.connections[innov].enabled or \
               not parent2.connections[innov].enabled:
                if random.random() < 0.75:
                    child.connections[innov].enabled = False

        elif innov in p1_innovations:
            # Disjoint/excess from fitter parent - always inherit
            child.connections[innov] = parent1.connections[innov].copy()

        else:
            # Disjoint/excess from less fit parent
            # Only inherit if fitnesses are equal
            if parent1.fitness == parent2.fitness:
                if random.random() < 0.5:
                    child.connections[innov] = parent2.connections[innov].copy()

    # Ensure all nodes referenced by connections exist
    for conn in child.connections.values():
        if conn.in_node not in child.nodes:
            if conn.in_node in parent2.nodes:
                child.nodes[conn.in_node] = parent2.nodes[conn.in_node].copy()
        if conn.out_node not in child.nodes:
            if conn.out_node in parent2.nodes:
                child.nodes[conn.out_node] = parent2.nodes[conn.out_node].copy()

    return child
