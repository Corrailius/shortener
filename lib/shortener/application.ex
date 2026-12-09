defmodule Shortener.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    # Order matters: the repo starts first, then migrations run, and only then
    # does the web server begin accepting requests.
    children =
      [
        Shortener.Repo,
        {Ecto.Migrator, repos: Application.fetch_env!(:shortener, :ecto_repos)},
        Shortener.RateLimiter
      ] ++ web_children()

    Supervisor.start_link(children, strategy: :one_for_one, name: Shortener.Supervisor)
  end

  defp web_children do
    if Application.get_env(:shortener, :start_server, true) do
      [{Bandit, plug: Shortener.Router, port: Application.fetch_env!(:shortener, :port)}]
    else
      []
    end
  end
end
