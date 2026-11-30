FROM --platform=$BUILDPLATFORM golang:1.27.3-alpine@sha256:fa3d596898d9f126af7c01d14ee7597bab3f39cccf392ef36b69fe77cd681f18 AS build
WORKDIR /src
COPY --from=podinfo-source . .
RUN go get github.com/go-jose/go-jose/v4@v4.1.6 golang.org/x/net@v0.62.0
ARG TARGETOS TARGETARCH
ENV CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH
RUN go build -trimpath -buildvcs=false -ldflags="-s -w -X github.com/stefanprodan/podinfo/pkg/version.REVISION=fd3a834ed8d14b80ea334cf8a2fddd4597924da6" -o /out/podinfo ./cmd/podinfo && \
    go build -trimpath -buildvcs=false -ldflags="-s -w" -o /out/podcli ./cmd/podcli

FROM ghcr.io/stefanprodan/podinfo:6.17.0@sha256:fa2f27c1a8561097e5144bfc0853eba6054d743b68b03de4cad4675616ddefb0
COPY --from=build --chown=app:app /out/podinfo /home/app/podinfo
COPY --from=build --chown=app:app /out/podcli /usr/local/bin/podcli
ARG VARIANT=release
LABEL devsecops.variant="$VARIANT"
