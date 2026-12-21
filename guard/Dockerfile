FROM ubuntu:24.04
# uid 1000 ("ubuntu") already exists in this image: we run as that user
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends procps iproute2 tzdata \
 && rm -rf /var/lib/apt/lists/* \
 && mkdir -p /data && chown 1000:1000 /data
COPY guard.sh /app/
USER 1000:1000
ENTRYPOINT ["bash", "/app/guard.sh"]
