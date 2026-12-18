FROM maven:3.10.0-eclipse-temurin-26-noble AS build
ARG GITHUB_SHA
COPY ./netex2gtfs-entur /
RUN mvn package -DskipTests -Dsbom.filename=${GITHUB_SHA}

# Dependabot updates only images named in FROM lines
FROM eclipse-temurin:25-jre-noble@sha256:22979b66470fe2b26bfe2716793388ddcc131cc6965772f1d0383c8154138fdd AS java

FROM python:3.15.3-slim-bookworm AS app
# Apply Debian security updates that the base image does not hold yet
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*
ENV JAVA_HOME=/opt/java/openjdk
COPY --from=build /target/conversion-netex2gtfs-entur-jar-with-dependencies.jar /conversion-netex2gtfs-entur.jar
COPY --from=java $JAVA_HOME $JAVA_HOME

### copy of ENVs from merged images

ENV PATH /usr/local/bin:$PATH
ENV PYTHON_VERSION 3.14
# eclipse-temurin:25
ENV PATH="${JAVA_HOME}/bin:${PATH}"
# both
ENV LANG=C.UTF-8

USER root
WORKDIR /
# add generic wrapper
ADD ./wrapper /
# add rule specific override, will override parts of wrapper
ADD ./netex2gtfs-entur/rule.py /
RUN pip install --trusted-host pypi.python.org -r requirements.txt

RUN mkdir -p /app/tmp

# Syft filesystem scan
FROM anchore/syft:v1.57.2@sha256:e97e20b6e6d1699c60296b66ab337941724f9bd06ac279d893eda89601fc4b2a AS sbom-generator
COPY --from=app / /scanroot
ENV SYFT_FILE_METADATA_SELECTION=none
RUN ["/syft", "scan", "dir:/scanroot", "--override-default-catalogers", "image", "-o", "cyclonedx-json=/syft-bom.json"]

# Merge Maven SBOM + Syft SBOM
FROM --platform=linux/amd64 cyclonedx/cyclonedx-cli:0.33.1 AS sbom-merger
ARG GITHUB_SHA
COPY --from=build /target/sbom/${GITHUB_SHA}.json /maven-bom.json
COPY --from=sbom-generator /syft-bom.json /syft-bom.json
RUN cyclonedx merge \
    --input-files /maven-bom.json /syft-bom.json \
    --output-file /merged-bom.json \
    --output-version v1_6

FROM app
ARG GITHUB_SHA
COPY --from=sbom-merger /merged-bom.json /sbom/${GITHUB_SHA}.json

VOLUME ["/app/tmp"]

ENTRYPOINT ["python", "app.py", "--rule-name", "netex2gtfs.entur"]
