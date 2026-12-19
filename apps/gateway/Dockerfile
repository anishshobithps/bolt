FROM bufbuild/buf:1.76.0 AS buf

FROM hexpm/elixir:1.20.5-erlang-29.2-debian-trixie-20261218-slim AS build
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential git \
 && rm -rf /var/lib/apt/lists/*
ENV MIX_ENV=prod \
    PATH="/root/.mix/escripts:${PATH}"
COPY --from=buf /usr/local/bin/buf /usr/local/bin/buf
RUN mix local.hex --force \
 && mix local.rebar --force \
 && mix escript.install hex protobuf 0.17.1 --force
WORKDIR /src
COPY apps/gateway/mix.exs apps/gateway/mix.lock ./apps/gateway/
COPY apps/gateway/config ./apps/gateway/config
RUN cd apps/gateway && mix deps.get --only prod && mix deps.compile
COPY buf.yaml deploy/buf.gen.elixir.yaml ./
COPY proto ./proto
COPY apps/gateway/lib ./apps/gateway/lib
COPY apps/gateway/priv ./apps/gateway/priv
RUN buf generate --template buf.gen.elixir.yaml \
 && cd apps/gateway \
 && mix compile --warnings-as-errors \
 && mix release --path /out

FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates libncurses6 libstdc++6 locales openssl \
 && rm -rf /var/lib/apt/lists/* \
 && sed -i 's/^# *en_US.UTF-8/en_US.UTF-8/' /etc/locale.gen \
 && locale-gen \
 && useradd --system --uid 10001 --create-home bolt
ENV LANG=en_US.UTF-8 \
    LC_ALL=en_US.UTF-8
WORKDIR /app
COPY --from=build --chown=bolt:bolt /out ./
USER bolt
ENTRYPOINT ["/app/bin/bolt"]
CMD ["start"]
