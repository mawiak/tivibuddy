# TiviBuddy sync server. Build from the repository root:
#   docker build -f server/Dockerfile -t tivibuddy-server .
# Multi-platform builds compile natively on the build machine for each
# target (Dart cross-compilation), no emulation needed.

ARG DART_VERSION=3.13.7

FROM --platform=$BUILDPLATFORM dart:${DART_VERSION} AS build
ARG TARGETARCH
ARG VERSION=dev
WORKDIR /src
COPY packages/tivibuddy_sync/pubspec.* packages/tivibuddy_sync/
COPY server/pubspec.* server/
RUN cd server && dart pub get
COPY packages/tivibuddy_sync packages/tivibuddy_sync
COPY server server
RUN cd server \
  && dart pub get --offline \
  && case "$TARGETARCH" in amd64) arch=x64 ;; *) arch="$TARGETARCH" ;; esac \
  && mkdir -p /out \
  && dart compile exe bin/server.dart --target-os=linux --target-arch="$arch" \
       -DVERSION="$VERSION" \
       -o /out/tivibuddy-server

# Minimal runtime files (libc, certificates) of the target platform.
FROM dart:${DART_VERSION} AS runtime

FROM scratch
COPY --from=runtime /runtime/ /
COPY --from=build /out/tivibuddy-server /app/tivibuddy-server
ENV PORT=8080
EXPOSE 8080
USER 65534:65534
HEALTHCHECK --interval=30s --timeout=10s --start-period=10s --retries=3 \
  CMD ["/app/tivibuddy-server", "healthcheck"]
ENTRYPOINT ["/app/tivibuddy-server"]
CMD ["serve"]
