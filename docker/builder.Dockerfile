# Clean Debian stable environment for building the packages.
ARG DEBIAN_IMAGE=debian:trixie
FROM ${DEBIAN_IMAGE}
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      build-essential debhelper dpkg-dev lintian po-debconf ca-certificates \
      php8.4-cli php8.4-curl php8.4-zip \
 && rm -rf /var/lib/apt/lists/*
