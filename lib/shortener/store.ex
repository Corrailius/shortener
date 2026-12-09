defmodule Shortener.Store do
  @moduledoc """
  Persistence for short links. The table is created by the migration in
  `priv/repo/migrations/`; there is no in-memory cache, SQLite is the single
  source of truth.
  """

  alias Shortener.Repo

  @max_attempts 10

  @doc "Stores `url` under a fresh random code and returns the code."
  def put(url), do: put(url, @max_attempts)

  defp put(_url, 0), do: raise("could not generate a unique code")

  defp put(url, attempts_left) do
    code = generate_code()

    # The insert itself is the uniqueness check, so concurrent requests can
    # never overwrite each other or crash on a duplicate key.
    case Repo.query!(
           "INSERT INTO links (code, url) VALUES (?1, ?2) ON CONFLICT(code) DO NOTHING RETURNING code",
           [code, url]
         ) do
      %{rows: [[^code]]} -> code
      %{rows: []} -> put(url, attempts_left - 1)
    end
  end

  @doc "Returns the URL for `code`, or `nil` if unknown. Database errors raise."
  def get(code) do
    case Repo.query!("SELECT url FROM links WHERE code = ?1", [code]) do
      %{rows: [[url]]} -> url
      %{rows: []} -> nil
    end
  end

  defp generate_code do
    :crypto.strong_rand_bytes(5) |> Base.url_encode64(padding: false)
  end
end
