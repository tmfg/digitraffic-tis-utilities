# Dependabot updates only images named in FROM lines
FROM eclipse-temurin:25-jre-noble@sha256:22979b66470fe2b26bfe2716793388ddcc131cc6965772f1d0383c8154138fdd AS java

FROM python:3.15.2-slim-bookworm AS app
# Apply Debian security updates that the base image does not hold yet
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*
ENV JAVA_HOME=/opt/java/openjdk

COPY --from=java $JAVA_HOME $JAVA_HOME
COPY --from=ghcr.io/tmfg/digitraffic-tis-rules-ssim2netex /app/digitraffic-tis-rules-ssim2netex.jar /digitraffic-tis-rules-ssim2netex.jar
# For locally built image of digitraffic-tis-rules-ssim2netex, use this instead:
#COPY --from=digitraffic-tis-rules-ssim2netex /app/digitraffic-tis-rules-ssim2netex.jar /digitraffic-tis-rules-ssim2netex.jar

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
ADD ./ssim2netex-fintraffic/rule.py /
RUN pip install --trusted-host pypi.python.org -r requirements.txt

RUN mkdir -p /app/tmp

VOLUME ["/app/tmp"]

ENTRYPOINT ["python", "app.py", "--rule-name", "ssim2netex.fintraffic"]
