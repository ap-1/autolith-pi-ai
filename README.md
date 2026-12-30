# autolith-pi-ai

An [Autolith](https://github.com/lambda-symbolics/autolith) lode that adds a `pi-anthropic` provider, which uses an Anthropic OAuth subscription through [`pi-ai`](https://www.npmjs.com/package/@oh-my-pi/pi-ai) instead of an API key.

> [!WARNING]
> `pi-ai` identifies itself as Claude Code when it sends requests with an OAuth subscription. This obviously carries a higher risk of getting your account banned than using Claude Code directly, but at least you won't have to install Claude Code.

## Setup

Put the `autolith-pi-ai` command on `PATH` (`packages.default` in the flake) and declare the lode in `~/.config/autolith/init.lisp`:

```lisp
(declare-lode :system "autolith-pi-ai" :source '(:file "/path/to/autolith-pi-ai/"))
```

Sign in from a terminal, then select a model in Autolith:

```sh
autolith-pi-ai login
```

```lisp
(model "pi-anthropic/claude-opus-5-5")
```

The login is stored in `~/.local/state/autolith/pi-anthropic-auth.db`.

## How it works

Autolith's own Anthropic client builds the requests and reads the responses. The lode sends them to `autolith-pi-ai serve`, a `pi-ai` gateway on a random loopback port that requires a per-process token. It starts on first use and exits with Autolith.

## Development

```sh
nix develop
cd helper
bun install --frozen-lockfile
bun run check
```

After changing dependencies, run `bun2nix -o bun.nix` in `helper`.
