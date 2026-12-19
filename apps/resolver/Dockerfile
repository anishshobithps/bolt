FROM bufbuild/buf:1.76.0 AS buf

FROM golang:1.27.5-trixie AS build
COPY --from=buf /usr/local/bin/buf /usr/local/bin/buf
RUN go install google.golang.org/protobuf/cmd/protoc-gen-go@v1.36.12 \
 && go install google.golang.org/grpc/cmd/protoc-gen-go-grpc@v1.6.2
WORKDIR /src
COPY apps/resolver/go.mod apps/resolver/go.sum ./apps/resolver/
RUN cd apps/resolver && go mod download
COPY buf.yaml deploy/buf.gen.go.yaml ./
COPY proto ./proto
COPY apps/resolver ./apps/resolver
RUN buf generate --template buf.gen.go.yaml \
 && cd apps/resolver \
 && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/resolver ./cmd/resolver

FROM debian:trixie-slim AS ytdlp
ARG TARGETARCH
ARG YTDLP_VERSION=2026.12.12
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl \
 && case "$TARGETARCH" in arm64) asset=yt-dlp_linux_aarch64 ;; *) asset=yt-dlp_linux ;; esac \
 && curl -fsSL -o /yt-dlp "https://github.com/yt-dlp/yt-dlp/releases/download/${YTDLP_VERSION}/${asset}" \
 && chmod +x /yt-dlp

FROM denoland/deno:bin-2.9.9 AS deno

FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 --create-home bolt
COPY --from=ytdlp /yt-dlp /usr/local/bin/yt-dlp
COPY --from=deno /deno /usr/local/bin/deno
COPY --from=build /out/resolver /usr/local/bin/resolver
USER bolt
ENV BOLT_RESOLVER_ADDR=0.0.0.0:50052 \
    XDG_CACHE_HOME=/tmp/cache
EXPOSE 50052
ENTRYPOINT ["/usr/local/bin/resolver"]
