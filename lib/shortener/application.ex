defmodule Shortener.Application do
  @moduledoc false

  use Application
  require Logger

  @impl true
  def start(_type, _args) do
    # Order matters: the repo starts first, then migrations run, and only then
    # the web server starts accepting requests.
    children =
      [
        Shortener.Repo,
        {Ecto.Migrator, repos: Application.fetch_env!(:shortener, :ecto_repos)},
        Shortener.RateLimiter
      ] ++ web_children()

    case Supervisor.start_link(children, strategy: :one_for_one, name: Shortener.Supervisor) do
      {:ok, pid} = result ->
        log_startup_url()
        result

      error ->
        error
    end
  end

  defp web_children do
    if Application.get_env(:shortener, :start_server, true) do
      [
        {Bandit,
         plug: Shortener.Router,
         port: Application.fetch_env!(:shortener, :port),
         startup_log: false}
      ]
    else
      []
    end
  end

  defp log_startup_url do
    port = Application.fetch_env!(:shortener, :port)
    Logger.info("Shortener is running at http://localhost:#{port}/")
  end
end
