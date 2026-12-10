# syntax=docker/dockerfile:1
ARG BACKEND_IMAGE=smartway-backend:local
FROM ${BACKEND_IMAGE} AS certificates

FROM postgres:17-alpine@sha256:cc4e2396139bef278ab10859a6c70354cdf388d845381a01ca0aadce12f104c0
COPY --from=certificates --chmod=0444 /app/rds-ca.pem /rds-ca.pem
COPY --chmod=0555 bootstrap.sh /opt/smartway/bootstrap.sh
USER postgres
ENTRYPOINT ["/bin/sh", "/opt/smartway/bootstrap.sh"]
