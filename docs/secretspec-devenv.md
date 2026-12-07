# secretspec + devenv + keyring — working guide

Project-agnostic. Covers migrating a project that uses `.env`, starting
a fresh project, and the loop for adding one more secret later.

Placeholders: `<KEY>` = a secret name, `<CMD>` = whatever you run.

---

## The model

```
secretspec.toml   →   keyring   →   devenv.nix   →   env vars
   what it needs      the value      the mapping      at runtime
   (committed)        (machine)      (committed)      (ephemeral)
```

Four things, four jobs:

| Layer | Job | In git? |
|---|---|---|
| `secretspec.toml` | declares names, not values | yes |
| keyring | stores values, encrypted, per machine | never |
| `devenv.nix` | turns declared secrets into env vars | yes |
| `direnv` | fires devenv when you `cd` in | n/a |

devenv does **not** replace direnv. direnv is the trigger; devenv is the
environment. Neither replaces secretspec; it only resolves values.

---

## Once per machine

Do this on any new machine, once, ever.

```nu
secretspec config init          # pick: keyring / development
```

Writes `~/.config/secretspec/config.toml`. Applies to every project.

The `keyring` provider needs a running Secret Service. Check it:

```nu
busctl --user list | rg -i secret     # want: org.freedesktop.secrets
```

If that's empty, no keyring backend is running — fix that before going
further, or the first write fails with `Secret Service: no result found`.

---

## Path A — project that already has `.env`

```nu
cd <project>

secretspec init --from dotenv   # .env names → secretspec.toml (no values)
secretspec import dotenv        # .env values → keyring
secretspec check                # all declared secrets resolve?
```

Then wire devenv (below), verify, and only then delete `.env`.

---

## Path B — new project

```nu
cd <project>
secretspec init                 # empty secretspec.toml scaffold
```

Declare what you need:

```toml
[project]
name = "<project>"
revision = "1.0"

[profiles.default]
<KEY> = { description = "what it's for", required = true }

# non-secret config: a committed default is fine
LOG_LEVEL = { default = "debug", required = false }

[profiles.development]
# inherits default; only override what differs
```

Store the values:

```nu
secretspec set <KEY>            # prompts, writes to keyring
secretspec check
```

**Never put a real secret in `default =`.** Defaults are committed
plaintext. They're for config with a sane local value (`sqlite:///dev.db`,
`redis://localhost:6379`), not credentials.

---

## Wiring devenv

Three files.

**`devenv.yaml`**

```yaml
secretspec:
  enable: true
  provider: keyring
  profile: development
```

**`devenv.nix`** — try the zero-duplication form first:

```nix
{ config, ... }: {
  env = config.secretspec.secrets;
}
```

Every secret declared in `secretspec.toml` becomes an env var of the same
name — add a secret to the toml and nothing here needs touching. If devenv
rejects that attrset, fall back to an explicit list:

```nix
{ config, lib, ... }:
let
  keys = [ "<KEY_A>" "<KEY_B>" ];
in {
  env = lib.genAttrs keys (n: config.secretspec.secrets.${n});
}
```

**`.envrc`**

```
use devenv
```

Then:

```nu
direnv allow
cd ..; cd <project>             # force the trigger; first build is slow
```

**`.gitignore`**

```
.devenv*
devenv.local.nix
.direnv/
.env
```

---

## The loop: adding one more secret

This is the repeat case. With `env = config.secretspec.secrets;` it's
three steps, and `devenv.nix` is never edited:

```nu
# 1. declare it
#    secretspec.toml → [profiles.default]
#    <KEY> = { description = "...", required = true }

secretspec set <KEY>            # 2. store the value
direnv reload                   # 3. pick it up
```

With the explicit-list form, add the name to `keys` between steps 1 and 2.

---

## Two ways to consume secrets

| | scope | files needed |
|---|---|---|
| `secretspec run -- <CMD>` | one process | none beyond the toml |
| devenv + direnv | whole shell, on `cd` | yaml + nix + envrc |

`secretspec run` is tighter and needs no setup — good for CI, scripts,
and one-off commands. devenv is for when you want the vars present
interactively, the way a sourced `.env` used to behave.

They coexist. Use `run` in a justfile recipe even in a devenv project.

---

## One secret, many projects

Default keyring layout is `secretspec/{project}` + `{profile}:{key}`, so
each project gets its own copy — a second project asks for the same API
key again.

To share one entry, alias a provider URI that **omits `{project}`**:

```toml
[providers]
shared = "keyring://secretspec/shared/{profile}/{key}"

[profiles.default]
<KEY> = { description = "...", required = true, providers = ["shared"] }
```

Project-level `[providers]` wins over `~/.config/secretspec/config.toml`
on name conflicts, so a checked-in mapping can't be shadowed by stale
local config.

**Caveat:** devenv 2.1.2 has an open report of full provider URIs being
collapsed to the bare provider name. Verify a shared URI with the CLI
before blaming your config:

```nu
secretspec get <KEY> --provider 'keyring://secretspec/shared/{profile}/{key}'
```

---

## New machine, new clone

The values have to arrive somehow — that step can't be removed, only
shrunk. Ranked:

1. **Nothing** — `secretspec check` prompts for each missing secret and
   writes them to the keyring. Explicit, listed up front, no runtime
   surprise.
2. **Shared alias** (above) — reduces N projects to one entry per secret
   per machine.
3. **Synced provider** — put values in a password manager and chain it:
   ```toml
   [providers]
   vault = "onepassword://Private"
   [profiles.default]
   <KEY> = { required = true, providers = ["vault", "keyring"] }
   ```
   Tries the synced store, falls back to the local keyring. New machine =
   one sign-in, then everything resolves. Only worth it if you already
   use such a manager.

---

## Command reference

```nu
secretspec config init                  # once per machine
secretspec init [--from dotenv]         # once per project
secretspec import dotenv                # .env values → keyring
secretspec check                        # all resolve? prompts if not
secretspec set <KEY>                    # store one value
secretspec get <KEY>                    # print one value (hits scrollback)
secretspec run -- <CMD>                 # inject into one process
secretspec audit                        # local access log

devenv init                             # scaffold yaml/nix/envrc
devenv shell                            # enter by hand, no direnv
devenv up                               # start declared processes
devenv test                             # run declared tests

direnv allow                            # after .envrc changes
direnv reload                           # after devenv.nix changes
```

Peek at every declared secret without dumping full values:

```nu
open secretspec.toml | get profiles.default | columns
| each {|k| {key: $k, head: (secretspec get $k | str substring 0..10)} }
```

---

## When it breaks

| Symptom | Cause / fix |
|---|---|
| `Secret Service: no result found` | Daemon runs but holds no keyring. Needs PAM-created + unlocked login keyring; re-login after enabling it. |
| Vars missing after editing `devenv.nix` | `direnv reload`. If `.envrc` changed, `direnv allow` again. |
| Vars missing after adding to `secretspec.toml` | You're on the explicit-list form and didn't add the name to `keys`. |
| Secret missing in one project only | Per-project namespacing. `secretspec set <KEY>` there, or move to a shared alias. |
| Wrong values resolving | Profile mismatch. `development` inherits `default`; override per run with `--profile`. |
| Works with CLI, fails under devenv | Provider URI collapse (see caveat). Fall back to per-project storage. |

---

## Migration checklist

```
[ ] secretspec config init          (machine, once)
[ ] secretspec init --from dotenv
[ ] secretspec import dotenv
[ ] secretspec check                → all green
[ ] devenv.yaml + devenv.nix + .envrc
[ ] direnv allow, re-enter dir
[ ] one real run against a live API
[ ] .gitignore updated
[ ] delete .env, drop the loader call
[ ] cd out → var is gone (proves scoping)
[ ] commit secretspec.toml + devenv.* + .envrc
```
