# Dependabot updates only images named in FROM lines, so each merged image has its own stage
FROM node:24.24.0-alpine3.24@sha256:0a86784c21bbebb1d901d01fcfb06659da580c0d7e81a712d93e4fa2fb3a89f0 AS node

FROM python:3.15.2-alpine3.24@sha256:0f9552bb28711333da16915ec146f5e6bb44a7fdac9ced15dc17c2e0206346dd AS app

# Only the node binary is copied. Copying a whole root filesystem would replace the Alpine package database
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=ghcr.io/tmfg/digitraffic-tis-rules-gtfs2netex:0.148.0 /usr/src/app/ /

### copy of ENVs from merged images
ENV PATH=/usr/local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
ENV PATH=/usr/local/bin:$PATH
# both
ENV LANG=C.UTF-8

USER root
WORKDIR /
# add generic wrapper
ADD ./wrapper /
# add rule specific override, will override parts of wrapper
ADD ./gtfs2netex-fintraffic/rule.py /
RUN pip install --trusted-host pypi.python.org -r requirements.txt

# upgrade takes the newest fixed Alpine packages, libstdc++ and libgcc are needed by the node binary
RUN apk upgrade --no-cache \
    && apk add --no-cache bash libstdc++ libgcc

RUN mkdir -p /app/tmp

# Generate SBOM
FROM anchore/syft:v1.57.2@sha256:e97e20b6e6d1699c60296b66ab337941724f9bd06ac279d893eda89601fc4b2a AS sbom-generator
COPY --from=app / /scanroot
ENV SYFT_FILE_METADATA_SELECTION=none
RUN ["/syft", "scan", "dir:/scanroot", "--override-default-catalogers", "image", "-o", "cyclonedx-json=/bom.json"]

# Embed SBOM
FROM app
ARG GITHUB_SHA
COPY --from=sbom-generator /bom.json /sbom/${GITHUB_SHA}.json

VOLUME ["/app/tmp"]

ENTRYPOINT ["python", "app.py", "--rule-name", "gtfs2netex.fintraffic"]
