# base Python libraries
import os
from tempfile import NamedTemporaryFile
import json
import subprocess
import argparse
# specific to adaptive_ts
import pandas as pd
from scipy.stats.qmc import LatinHypercube
from adaptive_ts.emulator import crnGPEmulator
from adaptive_ts.grid import NormalizingFlowStrategy
from adaptive_ts.workflow import Workflow
from adaptive_ts.dataset import Dataset
from adaptive_ts.utils import make_grid
import numpy as np
from adaptive_ts.seedling_gp import SeedlingGP

parser = argparse.ArgumentParser()
parser.add_argument('--ground_truth_id',default=0,type=int) # number from 1 to 7
args = parser.parse_args()

WORKING_DIR = os.getcwd()
GROUND_TRUTH_ID = args.ground_truth_id # number from 1 to 7

def make_shell_cmd(GROUND_TRUTH_ID,INPUT_JSON):
    '''
    Creates the shell command. Edit it here if you:
    1. Don't want to use Docker
    2. Stored the metarvm folder in a different location
    
    Parameters
    ----------
    GROUND_TRUTH_ID: int from 1 to 7 that determines "ground truth" of experiment
    INPUT_JSON (dict) list representing json inputs to metaRVM (passed by the command line)

    Returns
    -------
    cmd: string that is used as the shell command to run metarvm

    '''
    cmd = f"docker run -it run-metarvm Rscript metarvm/run_sims_cmd.R --json '{INPUT_JSON}' --prop_seed {GROUND_TRUTH_ID}"
    return cmd

def submit_payload_and_return_results(X: np.ndarray,sim_id_offset = 0):
    '''
    Submits payload to MetaRVM runner and returns results
    
    Arguments
    ---------
    X: np.ndarray of nxd inputs where each row contains the ts parameter, n_init_infected, and the seed
    sim_id_offset: sets the simulation id uniquely for each simulation

    Returns
    -------
    dict with fields:
        Y: the sum of squared errors between simulated and ground truth output
        sims: pandas DataFrame of simulations

    '''
    pars = pd.DataFrame(X,columns=['ts','n_init_infected','seed'])
    INPUT_JSON = pars.to_json(orient='records')
    cmd = make_shell_cmd(GROUND_TRUTH_ID,INPUT_JSON)
    res = subprocess.run(cmd,shell=True,capture_output=True,text=True)
    stdout = res.stdout
    s, e = stdout.find('{'), stdout.rfind('\n')
    stdout = stdout[s:e].strip()
    res_json = json.loads(stdout)

    Y = pd.DataFrame(res_json['Y'])
    sims = pd.DataFrame(res_json['sims'])
    # account for R's 1 indexing
    sims['sim_id'] -= 1
    sims['sim_id'] += sim_id_offset
    return {'Y':Y['Y'].values,'sims':sims}



lhs = LatinHypercube(d=2,rng=GROUND_TRUTH_ID) # 123456789


# 700 sims to start
seeds = np.arange(35)+1
X = make_grid(lhs.random(10),seeds.reshape(-1,1))
X = pd.DataFrame(X,columns=['ts','n_init_infected','seed'])
X = X.values
sims_init_path = f'sims_init_{GROUND_TRUTH_ID}.json'
if not os.path.exists(sims_init_path):
    batch = submit_payload_and_return_results(X,sim_id_offset = 1)
    with open(sims_init_path,'w') as stream:
        batch['Y'] = batch['Y'].tolist()
        batch['sims'] = batch['sims'].to_dict(orient='records')
        json.dump(batch,stream)
        batch['Y'] = np.array(batch['Y'])
        batch['sims'] = pd.DataFrame(batch['sims'])
else:
    with open(sims_init_path,'r') as stream:
        batch = json.load(stream)
        batch['Y'] = np.array(batch['Y'])
        batch['sims'] = pd.DataFrame(batch['sims'])

Y, sims = batch['Y'], batch['sims']
sims0 = sims.copy()
budget = 1000
X0, Y0 = X.copy(), Y.copy()
def run_experiments():

    emu = SeedlingGP(rank=5,num_tasks=len(seeds))
    grid = NormalizingFlowStrategy(ndim=2,nseeds=len(seeds),ngrid=1_000,ref=-2,nTS_samp=30,persist=False,n_flow_steps=1000)

    all_sims = [sims0]
    emulator, grid = emu.copy(), grid.copy()
    emu_name, grid_name = emulator.__str__(), grid.__str__()
    print(f'Running {emu_name}, {grid_name}')
    base_output_file = f'metaRVM_experiments/emulator_{emu_name}_grid_{grid_name}_budget_{budget}'
    results_file = base_output_file + f"_results_{GROUND_TRUTH_ID}.csv"
    sims_file = base_output_file + f"_sims_{GROUND_TRUTH_ID}.csv"
    if not os.path.exists(results_file):
        workflow = Workflow(
            emulator = emulator,
            grid_strategy = grid,
            rng = 123456, # 12345
            budget = budget
        )
        
        data = Dataset(X=X0,Y=Y0)
        nsims = len(Y0)
        i = 0
        while nsims < workflow.budget:
            X, Y = data.X, data.Y
            model = workflow.fit_surrogate(X,Y)
            
            print(f'>> fit surrogate')
            newX = workflow.sample_grid_strategy()
            print(f'>> sampled grid')
            print(f"Iter {i+1} batch size {newX.shape[0]} nsims: {nsims}")
            new_out = submit_payload_and_return_results(newX,sim_id_offset = nsims + 1)
            
            i+=1
            all_sims.append(new_out['sims'])
            newY = new_out['Y']
            data.append(X=newX,Y=newY)
            nsims += len(newY)
            data.data['emulator'] = emu_name
            data.data['grid'] = grid_name
            
            data.data.to_csv(results_file,index=False)
            sims_out = pd.concat(all_sims)
            sims_out['emulator'] = emu_name
            sims_out['grid'] = grid_name
            sims_out.to_csv(sims_file,index=False)
        else:
            print(f"Skipping {results_file}")






if __name__ == "__main__":
    with np.errstate(divide='ignore',over='ignore',all='ignore'):
        run_experiments()