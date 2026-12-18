FROM golang:1.27-alpine AS builder

ENV GOPRIVATE=github.com/Origami-Systems/* \
    CGO_ENABLED=0

WORKDIR /app

RUN apk add --no-cache git


# Certificates are the same on every architecture, so this stage runs natively.
FROM --platform=$BUILDPLATFORM golang:1.27-alpine AS certs


FROM scratch AS runtime

WORKDIR /

COPY --from=certs /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/

# USER 65532:65532

EXPOSE 80
