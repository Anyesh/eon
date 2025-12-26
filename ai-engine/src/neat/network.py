"""
NEAT Network - the phenotype (actual neural network) created from a genome.

This converts the genome's graph structure into an executable network.
Uses topological sort to determine evaluation order.
"""

import numpy as np
from typing import Dict, List, Set, Tuple
from collections import defaultdict

from .genome import Genome, NodeGene, ConnectionGene, NodeType


def sigmoid(x):
    """Sigmoid activation function."""
    return 1.0 / (1.0 + np.exp(-np.clip(x, -60, 60)))


def tanh(x):
    """Tanh activation function."""
    return np.tanh(x)


def relu(x):
    """ReLU activation function."""
    return np.maximum(0, x)


def identity(x):
    """Identity (pass-through) function."""
    return x


ACTIVATIONS = {
    'sigmoid': sigmoid,
    'tanh': tanh,
    'relu': relu,
    'identity': identity
}


class NeatNetwork:
    """
    Executable neural network created from a NEAT genome.

    The network is represented as layers for efficient forward pass.
    Topological sort ensures nodes are evaluated in correct order.
    """

    def __init__(self, genome: Genome):
        self.genome = genome
        self.input_ids: List[int] = []
        self.output_ids: List[int] = []
        self.node_order: List[int] = []  # Topological order for evaluation
        self.node_biases: Dict[int, float] = {}
        self.node_activations: Dict[int, callable] = {}
        self.incoming_connections: Dict[int, List[Tuple[int, float]]] = defaultdict(list)

        self._build_network()

    def _build_network(self):
        """Convert genome to executable network structure."""
        # Identify input and output nodes
        for node_id, node in self.genome.nodes.items():
            if node.type == NodeType.INPUT:
                self.input_ids.append(node_id)
            elif node.type == NodeType.OUTPUT:
                self.output_ids.append(node_id)

            self.node_biases[node_id] = node.bias
            self.node_activations[node_id] = ACTIVATIONS.get(node.activation, tanh)

        # Sort input and output IDs for consistent ordering
        self.input_ids.sort()
        self.output_ids.sort()

        # Build adjacency list of enabled connections
        for conn in self.genome.connections.values():
            if conn.enabled:
                self.incoming_connections[conn.out_node].append(
                    (conn.in_node, conn.weight)
                )

        # Topological sort to determine evaluation order
        self.node_order = self._topological_sort()

    def _topological_sort(self) -> List[int]:
        """
        Determine order to evaluate nodes.
        Input nodes first, then hidden/output in dependency order.
        """
        # Start with input nodes (they have no dependencies)
        order = list(self.input_ids)
        visited = set(self.input_ids)

        # Find all nodes that need to be evaluated
        nodes_to_evaluate = set()
        for node_id in self.genome.nodes:
            if node_id not in self.input_ids:
                nodes_to_evaluate.add(node_id)

        # Keep adding nodes whose inputs are all visited
        changed = True
        while changed:
            changed = False
            for node_id in list(nodes_to_evaluate):
                # Check if all input nodes for this node are visited
                all_inputs_ready = True
                for in_node, _ in self.incoming_connections[node_id]:
                    if in_node not in visited:
                        all_inputs_ready = False
                        break

                if all_inputs_ready:
                    order.append(node_id)
                    visited.add(node_id)
                    nodes_to_evaluate.remove(node_id)
                    changed = True

        # Add any remaining nodes (might be disconnected or in cycles)
        # These will just use zero input
        for node_id in nodes_to_evaluate:
            order.append(node_id)

        return order

    def forward(self, inputs: np.ndarray) -> np.ndarray:
        """
        Run forward pass through the network.

        Args:
            inputs: numpy array of shape (num_inputs,)

        Returns:
            numpy array of shape (num_outputs,)
        """
        # Initialize node values
        node_values: Dict[int, float] = {}

        # Set input node values
        for i, node_id in enumerate(self.input_ids):
            if i < len(inputs):
                node_values[node_id] = float(inputs[i])
            else:
                node_values[node_id] = 0.0

        # Evaluate nodes in topological order
        for node_id in self.node_order:
            if node_id in self.input_ids:
                continue  # Already set

            # Sum weighted inputs
            total = self.node_biases.get(node_id, 0.0)
            for in_node, weight in self.incoming_connections[node_id]:
                if in_node in node_values:
                    total += node_values[in_node] * weight

            # Apply activation function
            activation = self.node_activations.get(node_id, tanh)
            node_values[node_id] = activation(total)

        # Collect output values
        outputs = np.zeros(len(self.output_ids), dtype=np.float32)
        for i, node_id in enumerate(self.output_ids):
            outputs[i] = node_values.get(node_id, 0.0)

        return outputs

    def get_complexity(self) -> Tuple[int, int]:
        """Return (num_hidden_nodes, num_enabled_connections)."""
        num_hidden = sum(1 for n in self.genome.nodes.values()
                        if n.type == NodeType.HIDDEN)
        num_connections = sum(1 for c in self.genome.connections.values()
                             if c.enabled)
        return num_hidden, num_connections


class BatchNeatNetwork:
    """
    Optimized network for batch evaluation of multiple inputs.
    Converts the network to matrix operations where possible.
    """

    def __init__(self, genome: Genome):
        self.network = NeatNetwork(genome)

    def forward_batch(self, batch_inputs: np.ndarray) -> np.ndarray:
        """
        Evaluate network on a batch of inputs.

        Args:
            batch_inputs: numpy array of shape (batch_size, num_inputs)

        Returns:
            numpy array of shape (batch_size, num_outputs)
        """
        batch_size = batch_inputs.shape[0]
        outputs = np.zeros((batch_size, len(self.network.output_ids)), dtype=np.float32)

        for i in range(batch_size):
            outputs[i] = self.network.forward(batch_inputs[i])

        return outputs
