<p align="center">
  <img src="art/nodex_github.png" alt="Nodex">
</p>

<p align="center">
  <strong>Nodex Plugins</strong>
</p>

<p align="center">
  <a href="https://github.com/ampersoftware/nodex-plugins/actions/workflows/run-tests.yml"><img src="https://github.com/ampersoftware/nodex-plugins/actions/workflows/run-tests.yml/badge.svg" alt="Tests"></a>
  <a href="https://github.com/ampersoftware/nodex-plugins/actions/workflows/sourcemod.yml"><img src="https://github.com/ampersoftware/nodex-plugins/actions/workflows/sourcemod.yml/badge.svg" alt="SourceMod"></a>
  <a href="https://github.com/ampersoftware/nodex-plugins/releases"><img src="https://img.shields.io/github/v/release/ampersoftware/nodex-plugins" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="License: MIT"></a>
</p>

<p align="center">
  <a href="#contributing">Contributing</a> ·
  <a href="#license">License</a> ·
  <a href="#acknowledgements">Acknowledgements</a>
</p>

---

Nodex is a control panel for running dedicated game servers on your own hardware. The agent on each node runs the
servers, but it only sees them from the outside, through their consoles and query ports. These plugins run inside the
game. They report what happens there, such as joins, chat, kills and rounds, and what is on the map right now, to the
agent, which passes it on to the panel. The [Nodex game protocol](protocol/README.md) describes what they send.

So far there is one plugin, for [SourceMod](sourcemod/README.md). It supports Team Fortress 2, Counter-Strike: Source,
Counter-Strike: Global Offensive, Day of Defeat: Source, Left 4 Dead and Left 4 Dead 2.

# Contributing

Issues and pull requests are welcome. [`CONTRIBUTING.md`](CONTRIBUTING.md) covers setting up, the checks every pull
request must pass and the conventions the plugins follow. In short, for the SourceMod plugin:

```shell
go install github.com/ampersoftware/sptest/cmd/sptest@latest
sptest test sourcemod/scripting/...   # the first run downloads the SourceMod 1.12 toolchain
```

To report a security issue, follow [`SECURITY.md`](SECURITY.md) instead of opening an issue.

# License

The plugins are open source under the [MIT license](LICENSE).

# Acknowledgements

The plugins are not affiliated with AlliedModders or Valve. SourceMod and SourcePawn are the work
of [AlliedModders](https://www.sourcemod.net/). The SourceMod plugin talks HTTP
through [REST in Pawn](https://github.com/ErikMinekus/sm-ripext) and is tested
with [sptest](https://github.com/ampersoftware/sptest).
