# Contributing to the Nodex plugins

Thanks for helping out. Bug reports, fixes, support for more games and documentation improvements are all welcome.

## Reporting a bug

Open an issue with the plugin and its version, the game and the version of its mod platform (such as SourceMod), what
happened and what you expected to happen. Include the server's log lines from the plugin if there are any.

Security issues don't belong in a public issue: see [`SECURITY.md`](SECURITY.md).

## The plugins API

Every plugin speaks the [Nodex game protocol](protocol/README.md). Use its event types where one fits. An event only one
game has starts with the game's short name, such as `tf:uber_deployed`, and belongs on the game's page in
[`protocol/examples/`](protocol/examples/README.md) too.

## Setting up

Each top-level folder is one plugin platform, with its own `README.md`. To work on the SourceMod plugin you need Go
(1.27 or later) to install [sptest](https://github.com/ampersoftware/sptest), which compiles the plugin with the real
SourcePawn compiler and runs it on a fake SourceMod server, with no game server:

```shell
git clone https://github.com/ampersoftware/nodex-plugins.git
cd nodex-plugins
go install github.com/ampersoftware/sptest/cmd/sptest@latest
sptest test sourcemod/scripting/...
```

The first run downloads SourceMod 1.12's compiler and includes into your user cache directory (`SPTEST_CACHE`
overrides where).

## Checks

Every pull request runs these. Run them before you push:

- **Tests** ([`run-tests.yml`](.github/workflows/run-tests.yml)): `sptest test sourcemod/scripting/...` must pass.
- **SourceMod** ([`sourcemod.yml`](.github/workflows/sourcemod.yml)): the plugin must compile with SourceMod 1.12's
  `spcomp` with warnings treated as errors (`-E`).

## Conventions

The plugins keep a consistent shape. A pull request is much easier to review when it follows it:

- New-style SourcePawn (`#pragma semicolon 1`, `#pragma newdecls required`), 4-space indentation.
- Every function that is not a SourceMod forward is prefixed `Nodex_`, callbacks included (`Nodex_On…`).
- Never block the game thread: requests to the agent use callbacks.
- Track players by userid, never by client index, because a client index is reused and its forwards fire again on
  every map change.
- Comments explain why something is done, not what it does. Log messages are lowercase sentences.
- Behaviour changes come with tests in the `*_test.sp` file of the part they change, such as
  `sourcemod/scripting/tests/chat_test.sp`.

## Pull requests

- Keep each pull request to one change, and add tests for it.
- Write the title as a plain sentence describing the change, such as "Report the team a player joined". Titles become
  the release notes as they are.
- Changes that users won't notice (CI, refactors, internal tests) can carry the `skip-changelog` label to stay out of
  the release notes.

## Adding a platform

Each platform lives in its own top-level folder, with a `README.md` covering its events, configuration and build. It
needs a CI workflow that compiles it on every pull request and push to `main` and publishes a release on a tag
`<platform>-v<version>`, a job in [`run-tests.yml`](.github/workflows/run-tests.yml) that runs its tests, and a mention
in the root [`README.md`](README.md).

## Releasing

Maintainers publish a platform's plugin by pushing a tag `<platform>-v<version>`, such as `sourcemod-v0.2.0`, after
bumping the plugin's own version to match (`PLUGIN_VERSION` in `sourcemod/scripting/nodex.sp`). The platform's workflow
builds the release zip and publishes it with generated release notes.
