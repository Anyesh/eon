use pyo3::prelude::*;
use pyo3::types::{PyList, PyTuple};
use std::sync::Mutex;

/// Bridge to Python AI engine
pub struct PythonBrainManager {
    brain_manager: Py<PyAny>,
}

impl PythonBrainManager {
    /// Initialize the Python brain manager
    pub fn new() -> Result<Self, PyErr> {
        Python::with_gil(|py| {
            // Add the ai-engine directory to Python path
            let sys = py.import_bound("sys")?;
            let path = sys.getattr("path")?;
            path.call_method1("append", ("../ai-engine/src",))?;

            // Import the brain module
            let brain_module = py.import_bound("brain.brain")?;
            let get_manager = brain_module.getattr("get_brain_manager")?;
            let manager = get_manager.call0()?;

            Ok(PythonBrainManager {
                brain_manager: manager.unbind(),
            })
        })
    }

    /// Create a brain for an agent
    pub fn create_brain(
        &self,
        agent_id: &str,
        num_vision_rays: usize,
        genome: Option<Vec<f32>>,
    ) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);

            let genome_py = match genome {
                Some(g) => pyo3::types::PyList::new_bound(py, &g).into_any(),
                None => py.None().into_bound(py),
            };

            let result = manager.call_method1(
                "create_brain",
                (agent_id, num_vision_rays, genome_py),
            )?;

            result.extract()
        })
    }

    /// Create an offspring brain by mutating parent's genome
    pub fn create_offspring_brain(
        &self,
        offspring_id: &str,
        parent_id: &str,
        num_vision_rays: usize,
        mutation_rate: f32,
    ) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);

            let result = manager.call_method1(
                "create_offspring_brain",
                (offspring_id, parent_id, num_vision_rays, mutation_rate),
            )?;

            result.extract()
        })
    }

    /// Remove a brain when agent dies
    pub fn remove_brain(&self, agent_id: &str) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("remove_brain", (agent_id,))?;
            result.extract()
        })
    }

    /// Get movement decision from a brain
    pub fn think(
        &self,
        agent_id: &str,
        vision_distances: &[f32],
        energy: f32,
        velocity_x: f32,
        velocity_y: f32,
    ) -> Result<(f32, f32), PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);

            let vision_list = PyList::new_bound(py, vision_distances);

            let result = manager.call_method1(
                "think",
                (agent_id, vision_list, energy, velocity_x, velocity_y),
            )?;

            // Extract tuple (move_x, move_y)
            let tuple = result.downcast::<PyTuple>()?;
            let move_x: f32 = tuple.get_item(0)?.extract()?;
            let move_y: f32 = tuple.get_item(1)?.extract()?;

            Ok((move_x, move_y))
        })
    }

    /// Batch process multiple agents for better performance
    pub fn batch_think(
        &self,
        batch_data: Vec<(String, Vec<f32>, f32, f32, f32)>,
    ) -> Result<Vec<(f32, f32)>, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);

            // Convert batch data to Python list
            let batch_py = PyList::empty_bound(py);
            for (agent_id, vision, energy, vx, vy) in batch_data {
                let vision_list = PyList::new_bound(py, &vision);
                let item = PyTuple::new_bound(py, &[
                    agent_id.into_py(py).into_bound(py).into_any(),
                    vision_list.into_any(),
                    energy.into_py(py).into_bound(py).into_any(),
                    vx.into_py(py).into_bound(py).into_any(),
                    vy.into_py(py).into_bound(py).into_any(),
                ]);
                batch_py.append(item)?;
            }

            let result = manager.call_method1("batch_think", (batch_py,))?;

            // Extract results
            let results_list = result.downcast::<PyList>()?;
            let mut results = Vec::new();

            for item in results_list.iter() {
                let tuple = item.downcast::<PyTuple>()?;
                let move_x: f32 = tuple.get_item(0)?.extract()?;
                let move_y: f32 = tuple.get_item(1)?.extract()?;
                results.push((move_x, move_y));
            }

            Ok(results)
        })
    }

    /// Get genome from an agent's brain
    pub fn get_genome(&self, agent_id: &str) -> Result<Option<Vec<f32>>, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("get_genome", (agent_id,))?;

            if result.is_none() {
                return Ok(None);
            }

            let list = result.downcast::<PyList>()?;
            let genome: Vec<f32> = list.extract()?;
            Ok(Some(genome))
        })
    }

    /// Mutate an existing brain's genome
    pub fn mutate_brain(&self, agent_id: &str, mutation_rate: f32) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("mutate_brain", (agent_id, mutation_rate))?;
            result.extract()
        })
    }

    /// Save all brains to a file
    pub fn save_brains(&self, filename: Option<&str>) -> Result<String, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let filename_py: Py<PyAny> = match filename {
                Some(f) => f.into_py(py),
                None => py.None(),
            };
            let result = manager.call_method1("save_brains", (filename_py,))?;
            result.extract()
        })
    }

    /// Load brains from a file
    pub fn load_brains(&self, filename: &str) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("load_brains", (filename,))?;
            result.extract()
        })
    }

    /// List available save files
    pub fn list_saves(&self) -> Result<Vec<String>, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("list_saves")?;
            let list = result.downcast::<PyList>()?;
            list.extract()
        })
    }

    /// Save elite archive
    pub fn save_elite_archive(&self, elite_data: Vec<(f32, u32, Vec<f32>)>, filename: Option<&str>) -> Result<String, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);

            // Convert elite data to Python list
            let elite_list = PyList::empty_bound(py);
            for (fitness, generation, genome) in elite_data {
                let genome_list = PyList::new_bound(py, &genome);
                let tuple = PyTuple::new_bound(py, &[
                    fitness.into_py(py).into_bound(py).into_any(),
                    generation.into_py(py).into_bound(py).into_any(),
                    genome_list.into_any(),
                ]);
                elite_list.append(tuple)?;
            }

            let filename_py: Py<PyAny> = match filename {
                Some(f) => f.into_py(py),
                None => py.None(),
            };

            let result = manager.call_method1("save_elite_archive", (elite_list, filename_py))?;
            result.extract()
        })
    }

    /// Load elite archive
    pub fn load_elite_archive(&self, filename: &str) -> Result<Option<Vec<(f32, u32, Vec<f32>)>>, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("load_elite_archive", (filename,))?;

            if result.is_none() {
                return Ok(None);
            }

            let list = result.downcast::<PyList>()?;
            let mut elites = Vec::new();

            for item in list.iter() {
                let tuple = item.downcast::<PyTuple>()?;
                let fitness: f32 = tuple.get_item(0)?.extract()?;
                let generation: u32 = tuple.get_item(1)?.extract()?;
                let genome_item = tuple.get_item(2)?;
                let genome: Vec<f32> = genome_item.extract()?;
                elites.push((fitness, generation, genome));
            }

            Ok(Some(elites))
        })
    }

    // NEAT-specific methods

    /// Initialize NEAT population
    pub fn initialize_population(&self) -> Result<(), PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            manager.call_method0("initialize_population")?;
            Ok(())
        })
    }

    /// Set fitness for a genome
    pub fn set_fitness(&self, genome_id: i32, fitness: f32) -> Result<(), PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            manager.call_method1("set_fitness", (genome_id, fitness))?;
            Ok(())
        })
    }

    /// Get fitness for a genome
    pub fn get_fitness(&self, genome_id: i32) -> Result<f32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("get_fitness", (genome_id,))?;
            result.extract()
        })
    }

    /// Get all genome IDs in the current population
    pub fn get_genome_ids(&self) -> Result<Vec<i32>, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_genome_ids")?;
            let list = result.downcast::<PyList>()?;
            list.extract()
        })
    }

    /// Get current generation number
    pub fn get_generation(&self) -> Result<i32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_generation")?;
            result.extract()
        })
    }

    /// Get best fitness ever achieved
    pub fn get_best_fitness(&self) -> Result<f32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_best_fitness")?;
            result.extract()
        })
    }

    /// Get NEAT population stats
    pub fn get_stats(&self) -> Result<(i32, i32, f32, f32, f32), PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_stats")?;

            // Extract dict values
            let generation: i32 = result.get_item("generation")?.extract()?;
            let num_species: i32 = result.get_item("num_species")?.extract()?;
            let best_fitness: f32 = result.get_item("best_fitness")?.extract()?;
            let avg_fitness: f32 = result.get_item("avg_fitness")?.extract()?;
            let best_ever: f32 = result.get_item("best_fitness_ever")?.extract()?;

            Ok((generation, num_species, best_fitness, avg_fitness, best_ever))
        })
    }

    /// Get current learning mode (always 'neat')
    pub fn get_learning_mode(&self) -> Result<String, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_learning_mode")?;
            result.extract()
        })
    }

    /// Think using genome ID (integer) instead of string
    pub fn think_neat(
        &self,
        genome_id: i32,
        vision_signals: &[f32],
        energy: f32,
        velocity_x: f32,
        velocity_y: f32,
    ) -> Result<(f32, f32), PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let vision_list = PyList::new_bound(py, vision_signals);

            let result = manager.call_method1(
                "think",
                (genome_id, vision_list, energy, velocity_x, velocity_y),
            )?;

            let tuple = result.downcast::<PyTuple>()?;
            let move_x: f32 = tuple.get_item(0)?.extract()?;
            let move_y: f32 = tuple.get_item(1)?.extract()?;

            Ok((move_x, move_y))
        })
    }

    /// Create a new mutated offspring genome from a parent (asexual reproduction)
    pub fn create_offspring_genome(&self, parent_genome_id: i32) -> Result<i32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("create_genome", (parent_genome_id,))?;
            result.extract()
        })
    }

    /// Create offspring genome by crossing over two parent genomes (sexual reproduction)
    /// The offspring inherits genes from both parents according to NEAT crossover rules
    pub fn create_offspring_crossover(&self, parent1_id: i32, parent2_id: i32) -> Result<i32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("create_offspring_crossover", (parent1_id, parent2_id))?;
            result.extract()
        })
    }

    /// Remove a genome from the population
    pub fn remove_genome(&self, genome_id: i32) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("remove_genome", (genome_id,))?;
            result.extract()
        })
    }

    /// Check if a genome exists in the population
    pub fn genome_exists(&self, genome_id: i32) -> Result<bool, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method1("genome_exists", (genome_id,))?;
            result.extract()
        })
    }

    /// Get genetic diversity of the current population (0.0 = all clones, 1.0 = max diversity)
    pub fn get_genetic_diversity(&self) -> Result<f32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_genetic_diversity")?;
            result.extract()
        })
    }

    /// Get number of unique genetic lineages (species)
    pub fn get_unique_lineages(&self) -> Result<i32, PyErr> {
        Python::with_gil(|py| {
            let manager = self.brain_manager.bind(py);
            let result = manager.call_method0("get_unique_lineages")?;
            result.extract()
        })
    }
}

// Thread-safe global instance
lazy_static::lazy_static! {
    static ref BRAIN_MANAGER: Mutex<Option<PythonBrainManager>> = Mutex::new(None);
}

/// Initialize the global brain manager
pub fn init_brain_manager() -> Result<(), PyErr> {
    let manager = PythonBrainManager::new()?;
    *BRAIN_MANAGER.lock().unwrap() = Some(manager);
    Ok(())
}

/// Get reference to the global brain manager
pub fn with_brain_manager<F, R>(f: F) -> R
where
    F: FnOnce(&PythonBrainManager) -> R,
{
    let guard = BRAIN_MANAGER.lock().unwrap();
    let manager = guard.as_ref().expect("Brain manager not initialized");
    f(manager)
}
