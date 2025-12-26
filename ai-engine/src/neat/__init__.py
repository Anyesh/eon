"""
NEAT (NeuroEvolution of Augmenting Topologies) implementation.

Key features:
- Evolves both network topology and weights
- Speciation protects innovation
- Historical markings enable meaningful crossover
- Starts minimal, grows complex as needed
"""

from .genome import Genome
from .network import NeatNetwork
from .population import Population
from .config import NeatConfig

__all__ = ['Genome', 'NeatNetwork', 'Population', 'NeatConfig']
