# Shortener

A lightweight URL shortener built with Elixir, Plug and Bandit.

## Features

- HTML interface in the browser at `/`
- Plain-text POST endpoint for scripts and curl
- SQLite persistence, with the schema managed by an Ecto migration
- Validation of URLs (http/https only, no credentials, no whitespace, max 2048 bytes)
- Per-IP rate limiting on `POST /`
- Automated tests with Mix

## Requirements

- Elixir 1.20+
- Erlang/OTP 28+ (CI and the Docker image use OTP 29)

## Run locally

```bash
mix deps.get
mix test
mix run --no-halt
```

Then open <http://localhost:4000>.

On Windows (PowerShell), make sure Elixir is on your `PATH` first, for example:

```powershell
$env:PATH = "C:\elixir-install\otp\bin;C:\elixir-install\elixir\bin;$env:PATH"
```

Migrations run automatically when the application starts, before the web
server accepts requests.

## Configuration

| Variable   | Default                  | Purpose                                                      |
|------------|--------------------------|--------------------------------------------------------------|
| `PORT`     | `4000`                   | Port to listen on                                            |
| `DB_PATH`  | `shortener_<env>.db`     | Location of the SQLite file                                  |
| `BASE_URL` | derived from the request | Public base URL used in returned short links, e.g. `https://sho.rt` |

Set `BASE_URL` when running behind a reverse proxy or TLS terminator, otherwise
the returned links reflect the address the app itself sees. The rate limit is
configured in `config/config.exs` (`:rate_limit`, default 30 POSTs per minute
per IP). Behind a proxy, rewrite `conn.remote_ip` to the real client address or
all clients will share one bucket.

## Usage

### Browser interface

Open the app in a browser and paste a URL into the form.

### CLI/API

```bash
curl --data-urlencode "url=https://elixir-lang.org" http://localhost:4000
# http://localhost:4000/AbC123x
```

Follow the redirect:

```bash
curl -I http://localhost:4000/AbC123x
```

(On Windows PowerShell, use `curl.exe`.)

| Method   | Path     | Result                                                      |
|----------|----------|-------------------------------------------------------------|
| GET      | `/`      | HTML page with a form                                       |
| POST     | `/`      | `201` with the short URL, `400` if invalid, `429` if rate limited |
| GET/HEAD | `/:code` | `302` redirect, or `404` if the code is unknown             |

Only `http` and `https` URLs are accepted. The destination is not checked for
reachability, and the server never fetches it.

## Persistence

Short links live in SQLite. The schema comes from the migration in
`priv/repo/migrations/`. The database file is `shortener_dev.db` in development
and `shortener_test.db` in tests (both git-ignored); set `DB_PATH` to put it
elsewhere. Data survives restarts.

## Test

```bash
mix test
mix format --check-formatted
```

## Docker

```bash
docker build -t shortener .
docker run -p 4000:4000 -v shortener-data:/data shortener
```

The container stores the database at `/data/shortener.db` (`DB_PATH`); mount a
volume on `/data` or links are lost when the container is removed. The process
runs as an unprivileged user.

## CI/CD

GitHub Actions checks formatting, compiles with warnings as errors, audits
dependencies (`mix hex.audit`), runs the tests, then builds the Docker image,
scans it with Trivy and, on pushes, publishes it to GHCR. Actions are pinned to
commit SHAs.
