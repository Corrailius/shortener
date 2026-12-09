import Config

# Runtime settings, read from the environment on every boot (also inside
# releases, where config.exs is frozen at build time).

if db_path = System.get_env("DB_PATH") do
  config :shortener, Shortener.Repo, database: db_path
end

if port = System.get_env("PORT") do
  case Integer.parse(port) do
    {n, ""} when n in 1..65_535 -> config :shortener, port: n
    _ -> raise "PORT must be an integer between 1 and 65535, got: #{inspect(port)}"
  end
end

if base_url = System.get_env("BASE_URL") do
  config :shortener, base_url: base_url
end
