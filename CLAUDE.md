# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A monorepo of game-server plugins that report in-game events to the Nodex agent, the daemon that runs the game
servers.

**This repository is public.** Nothing in it, including code, comments, docs, commit messages and PR text, may mention
private repositories (the agent's or the panel's source, file paths or internals), local machines, local paths or
personal details. Describe the agent only by its public API, as the root `README.md` does.

Each top-level folder is one plugin platform, with its own `CLAUDE.md`, `README.md` and CI workflow
(`.github/workflows/<platform>.yml`). Tests for every platform run in `.github/workflows/run-tests.yml`, as one job
per platform:

| Folder       | Platform       | Games                                                                                                                        |
|--------------|----------------|------------------------------------------------------------------------------------------------------------------------------|
| `sourcemod/` | SourceMod 1.12 | Team Fortress 2, Counter-Strike: Source, Counter-Strike: Global Offensive, Day of Defeat: Source, Left 4 Dead, Left 4 Dead 2 |

`protocol/README.md` documents the agent's plugins API, and `protocol/examples/` shows it for each game. Keep them in
step with the agent whenever the contract changes. `protocol/CLAUDE.md` has the decisions behind it.

## The agent contract

Every plugin speaks the same API, the Nodex game protocol: events to `POST <url>/v1/events` and the live world to
`<url>/v1/world`, with `Authorization: Bearer <token>`. `protocol/README.md` documents the payloads, limits and status
codes. An agent that does not support the protocol yet answers with 422 or 404.

Rules that hold for every plugin:

- **Event types:** the agent validates the payload of every type the protocol lists and answers 422 for a plain type it
  doesn't know, so a new shared type or field needs a change to the agent first. Types only one game has start with its
  short name, such as `tf:uber_deployed`. The agent takes those without checking the payload.
- **Token:** the agent issues a new plugin token (`<server id>.<secret>`) on every server start and revokes it when the
  server goes offline. A plugin must never cache it across restarts.
- **URL and token delivery:** the agent passes both to the server as the environment variables `NODEX_PLUGIN_URL` and
  `NODEX_PLUGIN_TOKEN`. It can also write them into a template's config files through variables bound to
  `plugin-url` and `plugin-token`, before every start. Use the config route on platforms that can't read environment
  variables.
- **Status codes:** 204 means the event was taken. 401 and 422 will never succeed, so drop the event. 429, 5xx and no
  answer can be retried. 409 answers only a `PATCH` of the world: the agent has none, so send all of it with `PUT`.

## Repository files

The repo is MIT-licensed (`LICENSE`). `CONTRIBUTING.md` and `SECURITY.md` are for outside contributors; keep
`CONTRIBUTING.md`'s checks and conventions in step with the platforms' `CLAUDE.md` files. `art/nodex_github.png` is the
README's banner.

## Adding a platform

Add:

- a top-level folder for the plugin, with its own `CLAUDE.md` and `README.md`;
- a CI workflow that compiles on every pull request and push to `main`, and publishes a release on a tag
  `<platform>-v<version>`;
- a job in `.github/workflows/run-tests.yml` that runs its tests;
- the platform and its games to the root `README.md` and to the table in this file.
