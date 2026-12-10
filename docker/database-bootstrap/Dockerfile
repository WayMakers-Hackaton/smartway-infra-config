# syntax=docker/dockerfile:1
ARG BACKEND_IMAGE=smartway-backend:local
FROM ${BACKEND_IMAGE} AS certificates

FROM alpine:3.25@sha256:69447917796609cfd4bc55d0e4989e311549510ca3c5ee4eb768e25dce5f78bc
RUN apk add --no-cache postgresql17-client ca-certificates \
    && id postgres
COPY --from=certificates --chmod=0444 /app/rds-ca.pem /rds-ca.pem
COPY --chmod=0555 bootstrap.sh /opt/smartway/bootstrap.sh
USER postgres
ENTRYPOINT ["/bin/sh", "/opt/smartway/bootstrap.sh"]
