# Use a Rocker base image
FROM rocker/r2u


COPY . .
RUN Rscript -e 'install.packages(c("data.table", "odin", "devtools","pkgbuild","dde","optparse","jsonlite"))'
RUN Rscript install_metarvm_docker.R

