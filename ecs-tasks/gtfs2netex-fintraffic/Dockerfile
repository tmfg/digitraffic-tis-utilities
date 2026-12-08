# Dependabot updates only images named in FROM lines, so each merged image has its own stage
FROM python:3.15.2-alpine3.23 AS python
FROM node:24.22.3-alpine3.23 AS node

FROM alpine:3.24 AS app

COPY --from=python / /
COPY --from=node / /
COPY --from=ghcr.io/tmfg/digitraffic-tis-rules-gtfs2netex:0.146.0 /usr/src/app/ /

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

RUN apk add bash \
    && apk cache clean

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
