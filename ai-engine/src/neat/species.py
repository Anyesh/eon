"""
NEAT Species management.

Species group similar genomes together, protecting innovation
and allowing structural mutations time to optimize.
"""

import random
from typing import Dict, List, Optional
from dataclasses import dataclass, field

from .genome import Genome, crossover
from .config import NeatConfig


@dataclass
class Species:
    """A species is a group of similar genomes."""
    id: int
    representative: Genome  # Used for distance comparisons
    members: List[Genome] = field(default_factory=list)
    best_fitness: float = 0.0
    generations_without_improvement: int = 0
    age: int = 0

    def update_representative(self):
        """Update representative to a random member."""
        if self.members:
            self.representative = random.choice(self.members)

    def get_best(self) -> Optional[Genome]:
        """Get the best genome in this species."""
        if not self.members:
            return None
        return max(self.members, key=lambda g: g.fitness)

    def get_average_fitness(self) -> float:
        """Get average fitness of all members."""
        if not self.members:
            return 0.0
        return sum(g.fitness for g in self.members) / len(self.members)

    def get_adjusted_fitness_sum(self) -> float:
        """Get sum of adjusted fitnesses."""
        return sum(g.adjusted_fitness for g in self.members)


class SpeciesManager:
    """Manages all species in the population."""

    def __init__(self, config: NeatConfig):
        self.config = config
        self.species: Dict[int, Species] = {}
        self.next_species_id = 0

    def speciate(self, genomes: List[Genome]):
        """
        Assign each genome to a species based on genetic distance.

        Algorithm:
        1. Update representatives from previous generation
        2. For each genome, find first species within threshold
        3. If no species found, create new species
        """
        # Update representatives for existing species
        for species in self.species.values():
            species.update_representative()
            species.members.clear()

        # Assign each genome to a species
        for genome in genomes:
            species_found = False

            for species in self.species.values():
                distance = genome.distance(species.representative)
                if distance < self.config.compatibility_threshold:
                    species.members.append(genome)
                    genome.species_id = species.id
                    species_found = True
                    break

            if not species_found:
                # Create new species with this genome as representative
                new_species = Species(
                    id=self.next_species_id,
                    representative=genome.copy()
                )
                new_species.members.append(genome)
                genome.species_id = new_species.id
                self.species[new_species.id] = new_species
                self.next_species_id += 1

        # Remove empty species
        empty_species = [sid for sid, s in self.species.items() if not s.members]
        for sid in empty_species:
            del self.species[sid]

    def adjust_fitness(self):
        """
        Adjust fitness by sharing within species.
        This encourages diversity by reducing fitness for large species.
        """
        for species in self.species.values():
            species_size = len(species.members)
            for genome in species.members:
                genome.adjusted_fitness = genome.fitness / species_size

    def update_stagnation(self):
        """Track species improvement for stagnation detection."""
        for species in self.species.values():
            species.age += 1
            best = species.get_best()

            if best and best.fitness > species.best_fitness:
                species.best_fitness = best.fitness
                species.generations_without_improvement = 0
            else:
                species.generations_without_improvement += 1

    def remove_stagnant_species(self) -> List[int]:
        """Remove species that haven't improved in too long."""
        # Sort species by best fitness
        sorted_species = sorted(self.species.values(),
                               key=lambda s: s.best_fitness,
                               reverse=True)

        removed = []
        for i, species in enumerate(sorted_species):
            # Protect top species
            if i < self.config.species_elitism:
                continue

            # Remove stagnant species
            if species.generations_without_improvement > self.config.max_stagnation:
                removed.append(species.id)

        for sid in removed:
            del self.species[sid]

        return removed

    def get_offspring_counts(self, population_size: int) -> Dict[int, int]:
        """
        Determine how many offspring each species should produce.
        Based on adjusted fitness share.
        """
        total_adjusted = sum(s.get_adjusted_fitness_sum() for s in self.species.values())

        if total_adjusted == 0:
            # Equal distribution if no fitness
            count = population_size // len(self.species)
            return {sid: count for sid in self.species.keys()}

        counts = {}
        total_allocated = 0

        for sid, species in self.species.items():
            share = species.get_adjusted_fitness_sum() / total_adjusted
            count = int(share * population_size)
            # Ensure minimum size
            count = max(count, self.config.min_species_size)
            counts[sid] = count
            total_allocated += count

        # Adjust for rounding
        if total_allocated < population_size:
            # Add extras to best species
            best_species = max(self.species.values(), key=lambda s: s.best_fitness)
            counts[best_species.id] += population_size - total_allocated
        elif total_allocated > population_size:
            # Remove from worst species
            worst_species = min(self.species.values(), key=lambda s: s.best_fitness)
            counts[worst_species.id] -= total_allocated - population_size
            counts[worst_species.id] = max(counts[worst_species.id], 1)

        return counts

    def reproduce(self, offspring_counts: Dict[int, int], next_genome_id: int) -> List[Genome]:
        """
        Create offspring for each species.

        Uses elitism, crossover, and mutation.
        """
        offspring = []
        current_id = next_genome_id

        for sid, count in offspring_counts.items():
            if sid not in self.species:
                continue

            species = self.species[sid]
            if not species.members:
                continue

            # Sort by fitness
            sorted_members = sorted(species.members, key=lambda g: g.fitness, reverse=True)

            # Elitism - keep best unchanged
            elites = min(self.config.elitism, len(sorted_members))
            for i in range(elites):
                if len(offspring) < count:
                    elite_copy = sorted_members[i].copy()
                    elite_copy.id = current_id
                    current_id += 1
                    offspring.append(elite_copy)

            # Survival selection - only top percentage can reproduce
            num_survivors = max(1, int(len(sorted_members) * self.config.survival_threshold))
            survivors = sorted_members[:num_survivors]

            # Generate remaining offspring
            while len([o for o in offspring if o.species_id == sid or o.species_id is None]) < count:
                if random.random() < self.config.crossover_rate and len(survivors) >= 2:
                    # Crossover
                    parent1 = random.choice(survivors)
                    parent2 = random.choice(survivors)
                    child = crossover(parent1, parent2, current_id)
                else:
                    # Mutation only
                    parent = random.choice(survivors)
                    child = parent.copy()
                    child.id = current_id

                child.mutate()
                child.fitness = 0.0
                child.adjusted_fitness = 0.0
                offspring.append(child)
                current_id += 1

                if len(offspring) >= sum(offspring_counts.values()):
                    break

            if len(offspring) >= sum(offspring_counts.values()):
                break

        return offspring

    def get_best_genome(self) -> Optional[Genome]:
        """Get the best genome across all species."""
        best = None
        for species in self.species.values():
            species_best = species.get_best()
            if species_best and (best is None or species_best.fitness > best.fitness):
                best = species_best
        return best

    def get_stats(self) -> dict:
        """Get statistics about current species."""
        return {
            'num_species': len(self.species),
            'species_sizes': [len(s.members) for s in self.species.values()],
            'species_best_fitness': [s.best_fitness for s in self.species.values()],
            'species_ages': [s.age for s in self.species.values()]
        }
