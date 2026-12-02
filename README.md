# Minesweeper

A [minesweeper][minesweeper] web application. The backend has been developed
with the [Phoenix web framework][phoenix] written in [Elixir][elixir]. The
frontend has been developed in [Elm][elm-lang], a functional language that
compiles to JavaScript.

[![build](https://github.com/MediaComem/minesweeper/actions/workflows/build.yml/badge.svg)](https://github.com/MediaComem/minesweeper/actions/workflows/build.yml)
[![license](https://img.shields.io/github/license/MediaComem/minesweeper)](https://opensource.org/licenses/MIT)

<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->

- [Requirements](#requirements)
- [Initial setup](#initial-setup)
- [Run the automated tests](#run-the-automated-tests)
- [Run the application in development mode](#run-the-application-in-development-mode)
- [Run the application in production mode](#run-the-application-in-production-mode)
- [Updating](#updating)
- [Configuration](#configuration)
  - [Environment variables](#environment-variables)
- [Run the application with Docker Compose](#run-the-application-with-docker-compose)
- [Run the end-to-end tests](#run-the-end-to-end-tests)

<!-- END doctoc generated TOC please keep comment here to allow auto update -->

## Requirements

To run the application, you will need:

- [PostgreSQL][postgresql] 15-19

Additionally, to compile the backend and frontend, you will need:

- [Elixir][elixir] 1.20.x with [Erlang/OTP][erlang] 29
- [Node.js][node] 26

## Initial setup

- Create a PostgreSQL user named `minesweeper` for the application (**be sure to
  remember the password you type**, you will need it later):

  ```bash
  $> sudo -u postgres createuser --interactive --pwprompt minesweeper
  Enter password for new role:
  Enter it again:
  Shall the new role be a superuser? (y/n) n
  Shall the new role be allowed to create databases? (y/n) n
  Shall the new role be allowed to create more new roles? (y/n) n
  ```

  > You should answer no to all questions. The `minesweeper` user does not need
  > any special privileges.

- Create a PostgreSQL database named `minesweeper` and owned by the
  `minesweeper` user:

  ```bash
  $> sudo -u postgres createdb --owner minesweeper minesweeper
  ```

- Clone the repository:

  ```bash
  $> git clone https://github.com/MediaComem/minesweeper.git
  ```

- Download dependencies:

  ```bash
  $> cd minesweeper
  $> mix deps.get
  ```

- Compile the application (_this might take a while the first time_):

  ```bash
  $> mix compile
  ```

- Install frontend dependencies:

  ```bash
  $> mix frontend.install
  ```

- Configure the application. **You can do this in one of two ways:**
  - Set any of the [documented environment variables](#environment-variables),
    for example:

    ```bash
    export MINESWEEPER_DATABASE_URL="ecto://minesweeper:mysecretpassword@localhost:5432/minesweeper"
    export MINESWEEPER_HTTP_PORT=3000
    export MINESWEEPER_SECRET_KEY_BASE="mysecretkey"
    ```

  - Create a local configuration file based on the provided sample:

    ```bash
    cp config/local.sample.exs config/local.exs
    ```

    Edit `config/local.exs` with your favorite editor:

    ```bash
    nano config/local.exs
    vim config/local.exs
    ```

    Read the instructions contained in the file and fill in the database
    connection URL and web endpoint settings.

    > The `config/local.exs` file will be ignored by Git.
    >
    > Configuration parameters provided this way will be bundled in the
    > compiled production release.

  > You can use both the local configuration file and environment variables, in
  > which case the environment variables specified at runtime will always
  > override the corresponding settings in the configuration file.

## Run the automated tests

Follow these instructions to execute the project's [automated test
suite][automated-tests]:

- Create a separate PostgreSQL test database named `minesweeper-test` also owned
  by the `minesweeper` user:

  ```bash
  $> sudo -u postgres createdb --owner minesweeper minesweeper-test
  ```

- Compile the application in test mode (_this might take a while the first
  time_):

  ```bash
  $> MIX_ENV=test mix compile
  ```

- Run the automated tests, which also migrate the test database:

  ```bash
  $> MIX_ENV=test mix test
  ```

You should see no errors. Every green dot represents a passed test.

The frontend has its own unit tests, written with [elm-test][elm-test]. They
need neither the database nor the backend. Run them with:

```bash
$> npm test
```

> For more information, read the [tests' source code in the `test`
> directory](./test) and the [frontend's tests in the `assets/tests`
> directory](./assets/tests).

## Run the application in development mode

In development mode, the application does not migrate its database by itself.
Apply the database migrations first, and again whenever you get changes that
include new ones:

```bash
$> mix ecto.migrate
```

You can then run the application in development mode (with live reload) using
the following command:

```bash
$> mix phx.server
```

The application runs on port 3000 by default. If that port is already in use,
you can use the `http.port` parameter in the local configuration file or the
`$MINESWEEPER_HTTP_PORT` environment variable to switch to another port, for
example:

```bash
$> MINESWEEPER_HTTP_PORT=3001 mix phx.server
```

Visit `http://<your-server-address>:<port>` in your browser and you should see
the application running.

> Once you are done, you can stop the `mix phx.server` command running in your
> terminal by typing Ctrl-C twice.

## Run the application in production mode

- Compile the application in production mode (_this might take a while the first time_):

  ```bash
  $> MIX_ENV=prod mix compile
  ```

- Build the frontend in production mode:

  ```bash
  $> MIX_ENV=prod mix do frontend.build + phx.digest
  ```

  Your reverse proxy can serve the compiled assets out of the `priv/static`
  directory.

- Assemble a [mix release][mix-release] to run the application in production
  mode:

  ```bash
  $> MIX_ENV=prod mix release
  ```

You can run the production manually by executing the following command from the
repository:

```bash
_build/prod/rel/minesweeper/bin/minesweeper start
```

Again, if port 3000 is already in use, you can use the `http.port` parameter in
the local configuration file or the `$MINESWEEPER_HTTP_PORT` environment
variable to switch to another port, for example:

```bash
$> MINESWEEPER_HTTP_PORT=3001 _build/prod/rel/minesweeper/bin/minesweeper start
```

> To run the application with a process manager like [systemd][systemd], you can
> run the same command except that it should be an absolute path. For example:
>
> ```bash
> $> /path/to/minesweeper/_build/prod/rel/minesweeper/bin/minesweeper start
> ```

The release applies any pending database migrations when it starts.

## Updating

To update the application after getting the latest changes, execute the
following commands in the application's directory:

```bash
# Update backend & frontend dependencies
$> mix do deps.get + frontend.update

# Rebuild the frontend in production mode and reassemble the Mix release
$> MIX_ENV=prod mix do frontend.build + phx.digest + release --overwrite
```

You may then restart the application, which applies any pending database
migrations when it starts.

## Configuration

You can configure the application in two ways:

- Either create a `config/local.exs` file in the application's directory (see
  the `config/local.sample.exs` sample file).
- Or use the environment variables documented below.

You may also use both. The parameters in the local configuration file are
bundled in the compiled production release. Note that the environment variables,
if present at runtime, will always take precedence and override the
corresponding parameters from the configuration file.

### Environment variables

| Environment variable                         | Default value                              | Description                                                                                              |
| :------------------------------------------- | :----------------------------------------- | :------------------------------------------------------------------------------------------------------- |
| `MINESWEEPER_DATABASE_URL` or `DATABASE_URL` | `ecto://minesweeper@localhost/minesweeper` | Database connection URL (format is `ecto://<username>[:<password>]@<host>[:<port>]/<database-name>`)     |
| `MINESWEEPER_HTTP_PORT` or `PORT`            | `3000`                                     | The port the HTTP server listens on.                                                                     |
| `MINESWEEPER_SECRET_KEY_BASE`                | -                                          | A secret key used as a base to generate secrets for encrypting and signing data (e.g. cookies & tokens). |
| `MINESWEEPER_URL`                            | `http://localhost:3000`                    | The base URL at which the application is publicly available.                                             |
| `MINESWEEPER_MAX_COMPLETED_GAMES`            | `20`                                       | The number of won or lost games that are kept. Older ones are deleted when a game ends.                  |
| `MINESWEEPER_MAX_GAME_DURATION`              | `3600`                                     | The number of seconds after which a game expires. It can then no longer be played, and is deleted.       |
| `MINESWEEPER_MAX_ONGOING_GAMES`              | `100`                                      | The number of games that can be played at the same time. No new game can be started beyond that.         |

> You can generate a strong secret key base by running the `mix phx.gen.secret`
> command in the project's directory.

## Run the application with Docker Compose

You can also run the application in production mode, with its database, using
[Docker Compose][docker-compose]. You only need [Docker][docker] for this.

- Create a `.env` file in the application's directory with a password for the
  database and a secret key base (this file is ignored by Git):

  ```bash
  $> echo "MINESWEEPER_DATABASE_PASSWORD=$(openssl rand -hex 16)" >> .env
  $> echo "MINESWEEPER_SECRET_KEY_BASE=$(openssl rand -hex 64)" >> .env
  ```

  > The database password is only applied when the database is first created.
  > If you change it later, also delete the database's volume with `docker
compose down --volumes` (which deletes all games).

- Build and start the application (_this might take a while the first time_):

  ```bash
  $> docker compose up --build
  ```

Visit `http://localhost:3000` in your browser. If port 3000 is already in use,
set `MINESWEEPER_HTTP_PORT` to another port in the `.env` file.

> Once you are done, stop the containers by typing Ctrl-C.

## Run the end-to-end tests

The [end-to-end tests][e2e-tests] use [Playwright][playwright] to play whole
games in Chromium, Firefox and WebKit, against the application running with
Docker Compose. You need Node.js and Docker, and the `.env` file described in
the previous section.

- Install the dependencies and the browsers:

  ```bash
  $> npm ci
  $> npx playwright install
  ```

- Run the tests:

  ```bash
  $> npm run e2e
  ```

  Playwright builds and starts the application with `docker compose up --build`
  and stops it at the end. If the application is already running with Docker
  Compose, the tests use it instead.

- If a test fails, open the report, which includes a trace of each failed test:

  ```bash
  $> npm run e2e:report
  ```

> For more information, read the [tests' source code in the `e2e`
> directory](./e2e).

[automated-tests]: https://en.wikipedia.org/wiki/Test_automation
[docker]: https://www.docker.com
[docker-compose]: https://docs.docker.com/compose/
[e2e-tests]: https://playwright.dev/docs/intro
[elixir]: https://elixir-lang.org
[elm-lang]: https://elm-lang.org
[elm-test]: https://github.com/elm-explorations/test
[erlang]: https://www.erlang.org
[minesweeper]: https://en.wikipedia.org/wiki/Minesweeper_(video_game)
[mix-release]: https://hexdocs.pm/mix/1.12/Mix.Tasks.Release.html
[node]: https://nodejs.org
[npm]: https://www.npmjs.com
[phoenix]: https://www.phoenixframework.org
[playwright]: https://playwright.dev
[postgresql]: https://www.postgresql.org
[systemd]: https://en.wikipedia.org/wiki/Systemd
