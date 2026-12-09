FROM elixir:1.20.5-otp-29-slim AS build
ENV MIX_ENV=prod
WORKDIR /app

# Compiler toolchain, in case exqlite has no precompiled NIF for the platform.
RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
COPY config ./config
RUN mix deps.get --only prod && mix deps.compile

COPY lib ./lib
COPY priv ./priv
RUN mix release

FROM elixir:1.20.5-otp-29-slim
WORKDIR /app

# Run as an unprivileged user; /data holds the SQLite file and should be a volume.
RUN useradd --system --create-home --home-dir /home/app app \
    && mkdir /data \
    && chown app:app /data

COPY --from=build --chown=app:app /app/_build/prod/rel/shortener ./

ENV PORT=4000 \
    DB_PATH=/data/shortener.db
VOLUME /data
EXPOSE 4000
USER app
CMD ["bin/shortener", "start"]
