## Supporting Files for the MetaRVM Example

*   This subdirectory contains the files to run `metaRVM`. The main file utilized is `run_sims_cmd.R` which runs a set of metaRVM simulations (which is called during the experiments)

The supporting scripts are:
*   `run_sim.R` which sets up and runs a simulation
*   `utils.R` various utility functions used throughout the scripts


### Supporting Files

The supporting files, which are used alongside the R scripts, are:

The metaRVM input files:
*   The daytime/nighttime, weekday/weekdend mixing matrices: `*_mixing_matrix_normalized_hez_n90.csv` which are the mixing matrices for metaRVM
*   `model_config.yaml`: the input file for the fixed model parameters
*   `pop_init.csv`: the population initialization file
*   `vac.csv`: vaccination counts over time for the simulations

And the additional experiment files:
*   `init_proportions.yaml`: input file determining the _distribution_ of initial infections, with keys 1-6 seeding the outbreak in zones 1-6 respectively, and key 7 distributing infections uniformly
*   `seed_lookup_table.csv`: maps the seed parameter to the random number stream and population infection initalization in `init_proportions.yaml`
*   `experimental_rng_streams.yaml`: random number streams used for experiments
*   `ground_truth_rng_streams.yaml`: random number streams used to generate the "ground truth" simulations which are available in `sims_ground_truth_multiple.csv`

### Using Docker
*   We also provide a docker image in case users wish to run the R experiments in an isolated environment
*   The Dockerfile also contains the R dependencies