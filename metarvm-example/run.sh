# make sure to run this script in interactive mode with the conda environment activated
# i.e. bash -i run.sh
for i in {1..7}
do
    echo "Running ground truth ${i}"
    python run_metarvm.py --ground_truth_id $i 
done