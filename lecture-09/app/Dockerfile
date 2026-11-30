FROM --platform=$BUILDPLATFORM golang:1.25-alpine AS build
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
