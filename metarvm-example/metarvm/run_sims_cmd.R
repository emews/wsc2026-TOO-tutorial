source('run_sim.R')
source('utils.R')
library(odin)
library(MetaRVM)
library(data.table)
library(optparse)
library(jsonlite)
options(odin.verbose=F)
# read in file
option_list <- list(
  make_option(c("-j", "--json"), type="character", 
              default=NULL, help="Input json",metavar = "character"),
  make_option(c('-p','--prop_seed'),type='integer',default=NULL,
              help = "Initial proportion seed",metavar='character')
)
# json in form: [{"ts":0.5386,"n_init_infected":0.8874,"seed":2,"sim_id":1},{"ts":0.1399,"n_init_infected":0.2203,"seed":3,"sim_id":2}]
# 2. Parse arguments
opt <- parse_args(OptionParser(option_list=option_list))
js <- opt$json
init_proportion_seed <- opt$prop_seed
ground_truth <- fread('sims_ground_truth_multiple.csv')[prop_seed==init_proportion_seed,]

df_pars <- as.data.table(fromJSON(js))
if (ncol(df_pars) == 1){
  as.data.table(t(df_pars))
}

# scale to native
X <- scale_to_native(X01 = as.matrix(df_pars[,c(1,2)],ncol=2))
X <- data.table(X)
if (ncol(X) == 1){
  X <- data.table::transpose(X)
}

df_pars <- cbind(
  X,
  df_pars$seed,
  df_pars$sim_id
)
if (!('sim_id' %in% names(df_pars)) & ncol(df_pars)<4){
  df_pars[,sim_id:=.I]
}
names(df_pars) <- c("ts","n_init_infected","seed","sim_id")

batch <- run_sim_err_batch(df_pars,ground_truth = ground_truth)

df_Y <- batch$Y
df_sims <- batch$sims


toJSON(list(
  Y = df_Y,
  sims = df_sims
))