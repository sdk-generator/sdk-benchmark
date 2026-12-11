FROM php:8.4.28-fpm-trixie@sha256:1327e83d244197daaedb1047a0517b9effc66313b3c99939c837fdc9d142d3ce
RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends libfcgi-bin \
    && rm -rf /var/lib/apt/lists/*
