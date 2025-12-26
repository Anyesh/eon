"""
Simple feedforward neural network for agent brains.

For Phase 2, agents will have:
- Inputs: Vision rays (detecting food, obstacles, agents)
- Outputs: Movement direction (dx, dy)
"""

import numpy as np


class SimpleNeuralNetwork:
    """
    A simple feedforward neural network without using PyTorch.
    Faster for small networks and easier to serialize for genetic algorithms.
    """

    def __init__(self, input_size, hidden_sizes, output_size):
        """
        Initialize neural network with given architecture.

        Args:
            input_size: Number of input neurons (sensor data)
            hidden_sizes: List of hidden layer sizes (e.g., [16, 16])
            output_size: Number of output neurons (movement commands)
        """
        self.input_size = input_size
        self.hidden_sizes = hidden_sizes
        self.output_size = output_size

        # Initialize weights and biases randomly
        self.weights = []
        self.biases = []

        # Build network layers
        layer_sizes = [input_size] + hidden_sizes + [output_size]

        for i in range(len(layer_sizes) - 1):
            # Xavier initialization for better learning
            weight = np.random.randn(layer_sizes[i], layer_sizes[i + 1]) * np.sqrt(2.0 / layer_sizes[i])
            bias = np.zeros(layer_sizes[i + 1])

            self.weights.append(weight)
            self.biases.append(bias)

    def forward(self, inputs):
        """
        Forward pass through the network.

        Args:
            inputs: numpy array of shape (input_size,)

        Returns:
            numpy array of shape (output_size,) with network outputs
        """
        x = np.array(inputs, dtype=np.float32)

        # Pass through hidden layers with ReLU activation
        for i in range(len(self.weights) - 1):
            x = np.dot(x, self.weights[i]) + self.biases[i]
            x = np.maximum(0, x)  # ReLU activation

        # Output layer with tanh activation (outputs between -1 and 1)
        x = np.dot(x, self.weights[-1]) + self.biases[-1]
        x = np.tanh(x)

        return x

    def get_weights_flat(self):
        """
        Get all weights and biases as a flat numpy array.
        Useful for genetic algorithms.

        Returns:
            1D numpy array with all network parameters
        """
        params = []
        for w, b in zip(self.weights, self.biases):
            params.append(w.flatten())
            params.append(b.flatten())
        return np.concatenate(params)

    def set_weights_flat(self, flat_weights):
        """
        Set all weights and biases from a flat numpy array.
        Useful for genetic algorithms.

        Args:
            flat_weights: 1D numpy array with all network parameters
        """
        idx = 0
        for i in range(len(self.weights)):
            w_size = self.weights[i].size
            b_size = self.biases[i].size

            # Extract and reshape weights
            self.weights[i] = flat_weights[idx:idx + w_size].reshape(self.weights[i].shape)
            idx += w_size

            # Extract biases
            self.biases[i] = flat_weights[idx:idx + b_size]
            idx += b_size

    def get_num_params(self):
        """Get total number of parameters in the network."""
        total = 0
        for w, b in zip(self.weights, self.biases):
            total += w.size + b.size
        return total


def create_agent_brain(num_vision_rays=8, hidden_layers=[24, 16]):
    """
    Create a neural network brain for an agent.

    Args:
        num_vision_rays: Number of vision rays the agent has
        hidden_layers: List of hidden layer sizes

    Returns:
        SimpleNeuralNetwork instance
    """
    # Input: vision rays with MULTI-CHANNEL encoding
    # Each ray provides 2 channels: food_proximity, danger_proximity
    # Additional inputs: current energy level, current velocity (vx, vy)
    input_size = (num_vision_rays * 2) + 3  # (8 rays * 2 channels) + 3 = 19

    # Output: movement direction (dx, dy)
    output_size = 2

    return SimpleNeuralNetwork(input_size, hidden_layers, output_size)


def batch_forward(networks, batch_inputs):
    """
    Run forward pass for multiple networks in parallel.

    Args:
        networks: List of SimpleNeuralNetwork instances
        batch_inputs: List of input arrays

    Returns:
        List of output arrays
    """
    outputs = []
    for network, inputs in zip(networks, batch_inputs):
        outputs.append(network.forward(inputs))
    return outputs
