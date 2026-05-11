# utils.R
## to do: consider introducing per-hez transmission pars
# scaling functions
scale_to_native <- function(X01,lbounds = c(0.05,2500), ubounds = c(0.5,25000)){
  Xnative <- sapply(1:ncol(X01), function(i) X01[, i] * (ubounds[i] - lbounds[i]) + lbounds[i])
  Xnative 
}
scale_to_01 <- function(Xnative,lbounds = c(0.05,2500), ubounds = c(0.5,25000)){
  X01 <- sapply(1:ncol(Xnative),function(i) (Xnative[,i] - lbounds[i])/(ubounds[i] - lbounds[i]))
  X01
}
#X01 <- randomLHS(n = 100, k = 2)
#Xnative <- scale_to_native(X01)

make_ground_truth <- function(){
  pars = c(0.29,13,5,0)
  pars
}
ground_truth_all_seeds <- function(){
  pars <- make_ground_truth()[1:2]
  df_pars <- merge(data.frame(matrix(pars,nrow = 1)),1:13) |>
    scale_to_native() |>
    as.data.table()
  names(df_pars) <- c("ts","n_init_infected","seed")
  df_pars[,sim_id:=.I]
  df_pars <- df_pars[,c("ts","n_init_infected","seed","sim_id")]
  # run 
  sims <- lapply(1:nrow(df_pars),
                 function(i){
                   run_sim(unlist(df_pars[i,]))
                }
          ) |>
    rbindlist()
  sims
}

run_LHS <- function(){
  set.seed(1)
  lhs_pars <- data.frame(lhs::randomLHS(n = 560, k = 2) |>
                           scale_to_native())
  # merge with seeds
  pars <- as.data.table(lhs_pars)
  pars[,seed:=((.I-1) %/% 8)+1]
  names(pars) <-  c("ts","n_init_infected","seed")
  
  pars[,sim_id:=.I]
  sims <- lapply(1:nrow(pars),
                 function(i){
                   run_sim(unlist(pars[i,]))
                 }
  ) |>
    rbindlist()
  sims |>
    merge(pars,by='sim_id') |>
    merge(fread('seed_lookup_table.csv'),by='seed')
  
}

