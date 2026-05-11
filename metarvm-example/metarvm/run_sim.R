library(MetaRVM)
library(ggplot2)
library(data.table)

seed_lookup_table <- fread('seed_lookup_table.csv',colClasses = 'integer')
pop_proportions_dict <- yaml::read_yaml('init_proportions.yaml')
#rng_dict <- yaml::read_yaml('ground_truth_rng_streams.yaml')
rng_dict <- yaml::read_yaml('experimental_rng_streams.yaml')
ground_truth_multiple <- fread('sims_ground_truth_multiple.csv')

distribute_init_infected_and_setup_sim <- function(pars,config_obj){
  pop_size <- config_obj$config_data$S_ini + config_obj$config_data$I_symp_ini
  original_seed <- .Random.seed
  # temporarily set random seed
  set.seed(123)
  npop <- config_obj$config_data$N_pop
  n_init_infected <- as.integer(pars[2])
  parameter_seed <- as.integer(pars[3])
  
  tbl_seed <- seed_lookup_table[seed==parameter_seed,]

  # based on pop
  pop_seed <- tbl_seed[,prop_seed]
  rng_seed <- rng_dict[[as.character(tbl_seed[,rng_stream])]]
  
  
  
  
  
  pop_proportions <- pop_proportions_dict[[as.character(pop_seed)]]
  I_pop = round(n_init_infected * pop_proportions)
  argmax <- which.max(pop_proportions)
  idxs <- setdiff(1:npop,argmax)
  iter = 0
  cond = sum(I_pop)!=n_init_infected | iter > 1000
  while(cond){
    if (sum(I_pop)>n_init_infected){
      idx <- sample(idxs,size=1)
      I_pop[idx] = I_pop[idx] - 1
      I_pop[idx] = max(I_pop[idx],0)
    }
    if (sum(I_pop)<n_init_infected){
      idx <- sample(idxs,size=1)
      I_pop[idx] = I_pop[idx] + 1
      I_pop[idx] = min(I_pop[idx],sum(I_pop))
    }
    iter <- iter + 1
    cond <- sum(I_pop)!=n_init_infected | iter > 1000
  }
  # reset random seed
  .Random.seed <- original_seed
  
  # alter config object with new ts and I0 and new rng seed
  config_obj$config_data$ts <- matrix(data = rep(pars[1],npop),nrow = 1)
  config_obj$config_data$E_ini <- I_pop
  config_obj$config_data$S_ini <- pop_size - I_pop
  
  config_obj$config_data$random_seed <- rng_seed
  return(config_obj)
}

#' run a simulation
#' pars is a vector of ts,n_init_infected,pop_seed
run_sim <- function(pars){
sim_id <- pars[4]
base_config <- parse_config("model_config.yaml", return_object = TRUE)

config_obj <- distribute_init_infected_and_setup_sim(pars, config_obj = base_config)

# we will use the low-level `meta_sim` function here to run the simulation

nsteps <- floor(config_obj$config_data$sim_length / config_obj$config_data$delta_t)
day_name <- weekdays(config_obj$config_data$start_date)
start_day <- dplyr::case_when(
  day_name == "Monday"    ~ 0,
  day_name == "Tuesday"   ~ 1,
  day_name == "Wednesday" ~ 2,
  day_name == "Thursday"  ~ 3,
  day_name == "Friday"    ~ 4,
  day_name == "Saturday"  ~ 5,
  day_name == "Sunday"    ~ 6,
  TRUE ~ NA_integer_
)

set.seed(config_obj$config_data$random_seed)
o <- meta_sim(is.stoch = 1,
              nsteps = nsteps,
              N_pop = config_obj$config_data$N_pop,
              S0 = config_obj$config_data$S_ini,
              I0 = config_obj$config_data$I_symp_ini,
              P0 = config_obj$config_data$P_ini,
              V0 = config_obj$config_data$V_ini,
              R0 = config_obj$config_data$R_ini,
              H0 = config_obj$config_data$H_ini,
              D0 = config_obj$config_data$D_ini,
              E0 = config_obj$config_data$E_ini,
              Ia0 = config_obj$config_data$I_asymp_ini,
              Ip0 = config_obj$config_data$I_presymp_ini,
              m_weekday_day = config_obj$config_data$m_wd_d,
              m_weekday_night = config_obj$config_data$m_wd_n,
              m_weekend_day = config_obj$config_data$m_we_d,
              m_weekend_night = config_obj$config_data$m_we_n,
              start_day = start_day,
              delta_t = config_obj$config_data$delta_t,
              vac_mat = config_obj$config_data$vac_mat,
              ts = config_obj$config_data$ts[1, ],
              dv = config_obj$config_data$dv[1, ],
              de = config_obj$config_data$de[1, ],
              pea = config_obj$config_data$pea[1, ],
              dp = config_obj$config_data$dp[1, ],
              da = config_obj$config_data$da[1, ],
              ds = config_obj$config_data$ds[1, ],
              psr = config_obj$config_data$psr[1, ],
              dh = config_obj$config_data$dh[1, ],
              phr = config_obj$config_data$phr[1, ],
              dr = config_obj$config_data$dr[1, ],
              ve = config_obj$config_data$ve[1, ])
o$instance <- 1

# attach attributes to raw output
results_obj <- MetaRVMResults$new(o, config_obj)



# Summarize cases 
exposure_res <- results_obj$subset_data(
  disease_states = c("n_SE", "n_VE","I_all")
)$results

# wide data table
exposure_wide <- as.data.table(exposure_res) |>
  dcast(date + hez + instance ~ disease_state, value.var = "value")
exposure_wide[,total_exposure:=n_SE + n_VE]
#exposure_wide[date==min(date),total_exposure:= total_exposure + I_all]

total_exposure <- copy(exposure_wide)


total_exposure[,sim_id:=sim_id]
total_exposure[,cumulative_infected:=cumsum(total_exposure),by='hez']

return(total_exposure)
}

run_sim_err <- function(pars,ground_truth){
  sim <- run_sim(pars)
  objective <- merge(sim,ground_truth,by=c("date","hez"))
  
  # sum of squared errors by total exposure
  loss_1 = objective[,.(sim_err = sum((total_exposure.x - total_exposure.y)**2)),by="hez"][,sum(sim_err)]
  
  loss = loss_1
  out = list(
    Y = data.table(Y=loss),
    sim = sim
  )
  out
}

run_sim_err_batch <- function(df_pars,ground_truth){
  out <- lapply(1:nrow(df_pars),function(i){
    run_sim_err(pars = unlist(df_pars[i,]),ground_truth = ground_truth)
  })
  Y <- lapply(1:length(out),function(i){out[[i]]$Y}) |>
    rbindlist()
  Y <- cbind(Y,sim_id = df_pars$sim_id)
  sims <- lapply(1:length(out),function(i){out[[i]]$sim}) |>
    rbindlist() |>
    merge(ground_truth[,c("date","hez","total_exposure","I_all","seed","prop_seed")],suffixes=c('','_gt'),by=c("date","hez"))
  return(list(Y=Y,sims=sims))
}

