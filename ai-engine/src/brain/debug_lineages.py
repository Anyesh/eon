# Add to brain.py get_unique_lineages method
_lineage_counter = 0

def debug_lineages(population):
    global _lineage_counter
    _lineage_counter += 1
    result = population.get_unique_lineages()
    if _lineage_counter % 60 == 0:
        print(f"[DEBUG] Lineages: {result}, Genomes: {len(population.genomes)}")
    return result
