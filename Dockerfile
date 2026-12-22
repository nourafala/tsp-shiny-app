FROM rocker/shiny:4.4.2

USER root

RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 \
    python3-dev \
    python3-pip \
    python3-venv \
    python3-pandas \
    python3-numpy \
    python3-scipy \
    libcurl4-openssl-dev \
    libssl-dev \
    libxml2-dev \
    libgdal-dev \
    libgeos-dev \
    libproj-dev \
    libudunits2-dev \
    libcairo2-dev \
    libxt-dev \
    libsodium-dev \
    libharfbuzz-dev \
    libfribidi-dev \
    gdal-bin \
    && rm -rf /var/lib/apt/lists/*

RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/python -m pip install --upgrade pip \
    && /opt/venv/bin/pip install pandas numpy scipy

ENV RETICULATE_PYTHON=/usr/bin/python3
ENV TSP_APP_DIR=/srv/shiny-server

RUN R -e "install.packages(c('shiny','reticulate','leaflet','DT','httr'), repos='https://cloud.r-project.org')"

WORKDIR /srv/shiny-server

COPY app_R_corrige.R /srv/shiny-server/app.R
COPY test.py UK_Cities.csv worldcities.csv /srv/shiny-server/
COPY resultats/ /srv/shiny-server/resultats/

RUN mkdir -p /srv/shiny-server/resultats \
    && chown -R shiny:shiny /srv/shiny-server

EXPOSE 3838

CMD ["R", "-e", "shiny::runApp('/srv/shiny-server', host='0.0.0.0', port=3838)"]
