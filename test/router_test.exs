defmodule Shortener.RouterTest do
  use ExUnit.Case, async: false
  import Plug.Test
  import Plug.Conn

  @opts Shortener.Router.init([])

  setup do
    Shortener.Repo.query!("DELETE FROM links")
    Shortener.RateLimiter.reset()
    :ok
  end

  defp post_form(body, headers \\ []) do
    conn =
      conn(:post, "/", body)
      |> put_req_header("content-type", "application/x-www-form-urlencoded")

    headers
    |> Enum.reduce(conn, fn {k, v}, acc -> put_req_header(acc, k, v) end)
    |> Shortener.Router.call(@opts)
  end

  defp post_url(url, headers \\ []), do: post_form("url=" <> URI.encode_www_form(url), headers)

  defp code_from(conn), do: conn.resp_body |> String.trim() |> String.split("/") |> List.last()

  test "homepage renders the form" do
    conn =
      conn(:get, "/")
      |> put_req_header("accept", "text/html")
      |> Shortener.Router.call(@opts)

    assert conn.status == 200
    assert conn.resp_body =~ "YBoost Shortener"
    assert conn.resp_body =~ "<form"
  end

  test "homepage CSP allows its inline styles and same-origin form, nothing else" do
    conn = conn(:get, "/") |> Shortener.Router.call(@opts)
    [csp] = get_resp_header(conn, "content-security-policy")

    assert csp =~ "default-src 'none'"
    assert csp =~ "style-src 'unsafe-inline'"
    assert csp =~ "form-action 'self'"
    refute csp =~ "script-src"
  end

  test "non-HTML responses keep the strict CSP" do
    conn = conn(:get, "/AAAAAAA") |> Shortener.Router.call(@opts)

    assert get_resp_header(conn, "content-security-policy") ==
             ["default-src 'none'; frame-ancestors 'none'"]
  end

  test "shortens a URL and redirects to it" do
    url = "https://www.youtube.com/watch?v=abc&t=10s&list=PL1"
    conn = post_url(url)
    assert conn.status == 201

    conn = conn(:get, "/#{code_from(conn)}") |> Shortener.Router.call(@opts)

    assert conn.status == 302
    assert get_resp_header(conn, "location") == [url]
  end

  test "HEAD on a short code redirects like GET" do
    code = post_url("https://example.com/head") |> code_from()
    conn = conn(:head, "/#{code}") |> Shortener.Router.call(@opts)

    assert conn.status == 302
    assert get_resp_header(conn, "location") == ["https://example.com/head"]
  end

  test "short URL omits the default port and keeps the scheme" do
    conn =
      conn(:post, "https://short.example/", "url=" <> URI.encode_www_form("https://example.com/"))
      |> put_req_header("content-type", "application/x-www-form-urlencoded")
      |> Shortener.Router.call(@opts)

    assert conn.status == 201
    assert conn.resp_body =~ ~r|\Ahttps://short\.example/[A-Za-z0-9_-]{7}\n\z|
  end

  test "short URL keeps a non-default port" do
    conn =
      conn(:post, "http://localhost:4000/", "url=" <> URI.encode_www_form("https://example.com/"))
      |> put_req_header("content-type", "application/x-www-form-urlencoded")
      |> Shortener.Router.call(@opts)

    assert conn.resp_body =~ ~r|\Ahttp://localhost:4000/[A-Za-z0-9_-]{7}\n\z|
  end

  test "BASE_URL overrides the request-derived URL" do
    Application.put_env(:shortener, :base_url, "https://sho.rt/")
    on_exit(fn -> Application.put_env(:shortener, :base_url, nil) end)

    conn = post_url("https://example.com/")
    assert conn.resp_body =~ ~r|\Ahttps://sho\.rt/[A-Za-z0-9_-]{7}\n\z|
  end

  test "browser POST returns the HTML page after shortening" do
    url = "https://www.example.com/super/route"
    conn = post_url(url, [{"accept", "text/html"}])

    assert conn.status == 201
    assert conn.resp_body =~ "Votre lien raccourci"
    assert conn.resp_body =~ url
  end

  test "browser POST without a url param is a 400, not a crash" do
    conn = post_form("", [{"accept", "text/html"}])
    assert conn.status == 400
    assert conn.resp_body =~ "provide a valid http(s) url"
  end

  test "browser POST with a non-string url param is a 400, not a crash" do
    conn = post_form("url[]=https%3A%2F%2Fexample.com", [{"accept", "text/html"}])
    assert conn.status == 400
  end

  test "rejects invalid and dangerous URLs" do
    for bad <- ["notaurl", "ftp://example.com/f", "javascript:alert(1)", ""] do
      assert post_url(bad).status == 400
    end
  end

  test "rejects URLs longer than 2048 bytes" do
    too_long = "https://example.com/?q=" <> String.duplicate("a", 2048)
    assert post_url(too_long).status == 400

    ok = "https://example.com/?q=" <> String.duplicate("a", 2000)
    assert post_url(ok).status == 201
  end

  test "rejects header injection, whitespace and credentials" do
    for bad <- [
          "https://example.com/a\r\nSet-Cookie: x=1",
          "https://example.com/a b",
          "https://user:pass@example.com/"
        ] do
      assert post_url(bad).status == 400
    end
  end

  test "SQL injection payloads are stored as data, never executed" do
    evil = "https://example.com/?q='%20OR%201=1;DROP%20TABLE%20links;--"
    conn = post_url(evil)
    assert conn.status == 201

    conn = conn(:get, "/#{code_from(conn)}") |> Shortener.Router.call(@opts)
    assert get_resp_header(conn, "location") == [evil]

    # Well-formed length, hostile characters are rejected before the database...
    assert (conn(:get, "/%27%20OR%201=1--") |> Shortener.Router.call(@opts)).status == 404
    # ...and a well-formed code that does not exist reaches the query and 404s.
    assert (conn(:get, "/AAAAAAA") |> Shortener.Router.call(@opts)).status == 404
  end

  test "unknown codes return 404" do
    assert (conn(:get, "/nope") |> Shortener.Router.call(@opts)).status == 404
    assert (conn(:get, "/AAAAAAA") |> Shortener.Router.call(@opts)).status == 404
  end

  test "the former forward routes no longer exist" do
    code = post_url("http://127.0.0.1:9/") |> code_from()

    for path <- ["/forward/#{code}", "/f/#{code}"] do
      assert (conn(:get, path) |> Shortener.Router.call(@opts)).status == 404
    end
  end

  test "responses carry security headers" do
    conn = conn(:get, "/nope") |> Shortener.Router.call(@opts)
    assert get_resp_header(conn, "x-content-type-options") == ["nosniff"]
    assert ["text/plain" <> _] = get_resp_header(conn, "content-type")
  end

  test "unsupported content types are rejected with a plain error" do
    request =
      conn(:post, "/", ~s({"url":"https://example.com"}))
      |> put_req_header("content-type", "application/json")

    # Plug.ErrorHandler sends the response, then re-raises the exception.
    assert_raise Plug.Parsers.UnsupportedMediaTypeError, fn ->
      Shortener.Router.call(request, @opts)
    end

    assert_received {ref, {415, headers, _body}} when is_reference(ref)
    assert {"x-content-type-options", "nosniff"} in headers
  end

  test "POST is rate limited per client, GET is not" do
    Application.put_env(:shortener, :rate_limit, limit: 2, window_ms: 60_000)

    on_exit(fn ->
      Application.put_env(:shortener, :rate_limit, limit: 10_000, window_ms: 60_000)
    end)

    assert post_url("https://example.com/1").status == 201
    assert post_url("https://example.com/2").status == 201

    limited = post_url("https://example.com/3")
    assert limited.status == 429
    assert [retry] = get_resp_header(limited, "retry-after")
    assert String.to_integer(retry) >= 1

    assert (conn(:get, "/") |> Shortener.Router.call(@opts)).status == 200
  end
end

defmodule Shortener.StoreTest do
  use ExUnit.Case, async: false

  alias Shortener.Store

  setup do
    Shortener.Repo.query!("DELETE FROM links")
    :ok
  end

  test "put/1 returns a 7-character url-safe code that get/1 resolves" do
    code = Store.put("https://example.com/a")
    assert code =~ ~r/\A[A-Za-z0-9_-]{7}\z/
    assert Store.get(code) == "https://example.com/a"
  end

  test "get/1 returns nil for unknown codes" do
    assert Store.get("AAAAAAA") == nil
  end

  test "concurrent puts never collide or crash" do
    codes =
      1..200
      |> Task.async_stream(fn i -> Store.put("https://example.com/#{i}") end, max_concurrency: 20)
      |> Enum.map(fn {:ok, code} -> code end)

    assert length(Enum.uniq(codes)) == 200
  end
end
