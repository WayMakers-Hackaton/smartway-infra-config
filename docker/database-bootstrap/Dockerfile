# syntax=docker/dockerfile:1
ARG BACKEND_IMAGE=smartway-backend:local
FROM ${BACKEND_IMAGE} AS certificates

FROM postgres:17.7-alpine@sha256:bb377b7239d2774ac8cc76f481596ce96c5a6b5e9d141f6d0a0ee371a6e7c0f2
COPY --from=certificates --chmod=0444 /app/rds-ca.pem /rds-ca.pem
COPY --chmod=0555 bootstrap.sh /opt/smartway/bootstrap.sh
USER postgres
ENTRYPOINT ["/bin/sh", "/opt/smartway/bootstrap.sh"]
