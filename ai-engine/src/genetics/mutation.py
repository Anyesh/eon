"""
Genome mutation functions for genetic algorithms.
"""

import numpy as np


def mutate_genome(genome, mutation_rate=0.1, mutation_strength=0.3):
    """
    Mutate a genome by adding random noise to some weights.

    Args:
        genome: List or numpy array of weights
        mutation_rate: Probability that each weight will mutate (0.0 to 1.0)
        mutation_strength: How much to change mutated weights (standard deviation)

    Returns:
        Mutated genome as list
    """
    genome_array = np.array(genome, dtype=np.float32)

    # Create mutation mask - which weights will be mutated
    mutation_mask = np.random.random(genome_array.shape) < mutation_rate

    # Generate random mutations from normal distribution
    mutations = np.random.normal(0, mutation_strength, genome_array.shape).astype(np.float32)

    # Apply mutations only where mask is True
    genome_array[mutation_mask] += mutations[mutation_mask]

    # Clip to reasonable range to prevent extreme values
    genome_array = np.clip(genome_array, -5.0, 5.0)

    return genome_array.tolist()


def crossover_genomes(genome1, genome2, crossover_rate=0.5):
    """
    Create offspring genome by mixing two parent genomes.

    Args:
        genome1: First parent genome
        genome2: Second parent genome
        crossover_rate: Probability of taking gene from first parent

    Returns:
        Offspring genome as list
    """
    g1 = np.array(genome1, dtype=np.float32)
    g2 = np.array(genome2, dtype=np.float32)

    # Randomly select genes from each parent
    mask = np.random.random(g1.shape) < crossover_rate

    offspring = np.where(mask, g1, g2)

    return offspring.tolist()
