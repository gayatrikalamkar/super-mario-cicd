FROM abhipraydh96/super-mario:latest

# Patch the old OS packages so the Trivy image scan passes
USER root
RUN apt-get update \
 && apt-get -y upgrade \
 && apt-get clean \
 && rm -rf /var/lib/apt/lists/*

ARG GIT_SHA=local
LABEL org.opencontainers.image.revision=$GIT_SHA

EXPOSE 80