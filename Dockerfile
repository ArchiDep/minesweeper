# Frontend build
# ==============
#
# Compiles the Elm program, scripts and styles into "priv/static". The result is
# the same on every architecture, so it is built once, on the builder's own
# architecture, even for an image of another architecture.

FROM --platform=$BUILDPLATFORM node:26.13.1-trixie-slim AS frontend

WORKDIR /app

# The certificates are needed by the Elm compiler to download its packages.
RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates && \
    rm -rf /var/lib/apt/lists/*

COPY package.json package-lock.json ./
COPY assets/package.json ./assets/
RUN npm ci --workspace assets

COPY assets/ ./assets/
RUN npm run build

# Backend build
# =============
#
# Compiles the application and assembles a Mix release that includes the
# frontend and the Erlang runtime.

FROM elixir:1.20.5-otp-29-slim AS backend

# The release includes the Erlang runtime, so this stage runs on the image's
# architecture, emulated when it is not the builder's. Under emulation, the
# Erlang VM crashes at startup unless its JIT maps its code into memory once
# rather than twice; "+JMsingle true" does that, for this stage only.
ENV ERL_FLAGS="+JMsingle true" \
    MIX_ENV=prod

WORKDIR /app

# The certificates are needed to download Hex and the dependencies.
RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates && \
    rm -rf /var/lib/apt/lists/* && \
    mix local.hex --force && \
    mix local.rebar --force

# Dependencies change less often than the application, so they are fetched and
# compiled first, in their own cached layers.
COPY mix.exs mix.lock ./
RUN mix deps.get --only prod

COPY config/config.exs config/prod.exs ./config/
RUN mix deps.compile

COPY lib ./lib/
COPY priv ./priv/
COPY --from=frontend /app/priv/static ./priv/static/
COPY config/runtime.exs ./config/

RUN mix do compile + phx.digest + release

# Production image
# ================

FROM debian:trixie-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates libncurses6 libstdc++6 openssl && \
    rm -rf /var/lib/apt/lists/*

# RELEASE_DISTRIBUTION=none keeps the release from starting the Erlang port
# mapper (epmd), which is not needed. RELEASE_TMP moves the files the release
# writes at startup out of its own directory, which the application cannot
# write to.
ENV LANG=C.UTF-8 \
    RELEASE_DISTRIBUTION=none \
    RELEASE_TMP=/tmp

RUN useradd --system --no-create-home --shell /usr/sbin/nologin minesweeper

WORKDIR /app

COPY --from=backend /app/_build/prod/rel/minesweeper ./

USER minesweeper:minesweeper

CMD ["/app/bin/minesweeper", "start"]

EXPOSE 3000
