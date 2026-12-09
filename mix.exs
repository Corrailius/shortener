defmodule Shortener.MixProject do
  use Mix.Project

  def project do
    [
      app: :shortener,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {Shortener.Application, []}
    ]
  end

  defp deps do
    [
      {:plug, ">= 1.20.4 and < 2.0.0"},
      {:bandit, "~> 1.14"},
      {:ecto_sql, "~> 3.14"},
      {:ecto_sqlite3, "~> 0.27.0"},
      {:mix_audit, "~> 2.1", only: [:dev, :test], runtime: false}
    ]
  end
end
