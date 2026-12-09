import Config

config :shortener,
  ecto_repos: [Shortener.Repo],
  start_server: config_env() != :test,
  port: 4000,
  # nil = derive the short URL from the incoming request.
  # Set BASE_URL (see config/runtime.exs) when running behind a proxy.
  base_url: nil,
  # Max POST requests per client IP per window.
  rate_limit: [limit: 30, window_ms: 60_000]

# Single source of truth for the database. DB_PATH (config/runtime.exs)
# overrides `database` at runtime. pool_size is 1 on purpose: SQLite allows a
# single writer, so a larger pool only adds "database is locked" errors.
config :shortener, Shortener.Repo,
  log: false,
  database: "shortener_#{config_env()}.db",
  pool_size: 1

if config_env() == :test do
  config :logger, level: :warning
  config :shortener, rate_limit: [limit: 10_000, window_ms: 60_000]
end
