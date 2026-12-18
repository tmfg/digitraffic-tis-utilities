# Dependabot updates only images named in FROM lines, so each merged image has its own stage
FROM eclipse-temurin:25-jre-noble@sha256:22979b66470fe2b26bfe2716793388ddcc131cc6965772f1d0383c8154138fdd AS java
FROM ghcr.io/mobilitydata/gtfs-validator:9.0.1 AS gtfs-validator

FROM python:3.15.2-slim-bookworm AS app
# Apply Debian security updates that the base image does not hold yet
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*
ENV JAVA_HOME=/opt/java/openjdk

COPY --from=java $JAVA_HOME $JAVA_HOME
COPY --from=gtfs-validator /gtfs-validator-cli.jar /gtfs-validator-cli.jar

### copy of ENVs from merged images
ENV PATH /usr/local/bin:$PATH
ENV PYTHON_VERSION 3.14
ENV PATH="${JAVA_HOME}/bin:${PATH}"
# both
ENV LANG=C.UTF-8

USER root
WORKDIR /
# add generic wrapper
ADD ./wrapper /
# add rule specific override, will override parts of wrapper
ADD ./gtfs-canonical/rule.py /
RUN pip install --trusted-host pypi.python.org -r requirements.txt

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

ENTRYPOINT ["python", "app.py", "--rule-name", "gtfs.canonical"]
