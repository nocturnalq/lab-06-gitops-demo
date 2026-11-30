FROM --platform=$BUILDPLATFORM golang:1.27.3-alpine@sha256:fa3d596898d9f126af7c01d14ee7597bab3f39cccf392ef36b69fe77cd681f18 AS build
WORKDIR /src
COPY main.go .
ARG TARGETOS TARGETARCH
RUN CGO_ENABLED=0 GOOS="$TARGETOS" GOARCH="$TARGETARCH" go build -trimpath -o /demo main.go

FROM scratch
ARG VARIANT=release
LABEL org.opencontainers.image.title="DevSecOps lecture demo" devsecops.variant="$VARIANT"
COPY --from=build /demo /demo
USER 65532:65532
EXPOSE 8080
ENTRYPOINT ["/demo"]
