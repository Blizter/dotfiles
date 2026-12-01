# Secrets management

Managed with [SecretSpec](https://secretspec.dev). `brew install secretspec`.

- [The two machine-local files](#the-two-machine-local-files)
- [The model](#the-model)
- [Day to day](#day-to-day)
- [Scopes](#scopes)
- [Where the values live](#where-the-values-live)
- [Adopted keychain entries](#adopted-keychain-entries)
- [Derived secrets](#derived-secrets)
- [Bitwarden Secrets Manager](#bitwarden-secrets-manager)
- [Two machines](#two-machines)
- [Things that will bite you](#things-that-will-bite-you)
- [History and leftovers](#history-and-leftovers)

## The two machine-local files

Neither of these is in this repo. Both live only in `~/.config/secretspec/`, mode `600`:

| File | Holds |
| --- | --- |
| `secretspec.toml` | the declarations — which secrets exist, their coordinates, scopes |
| `config.toml` | provider aliases, the default provider and profile for this machine |

They are deliberately **not committed, and not stowed**, for two reasons:

1. **The two laptops need different content.** Bitwarden exists on the personal one only, and
   the relevant secrets differ. A shared file would need profiles and per-machine overrides to
   paper over a difference that simply does not belong in version control.
2. **This repo is public.** The manifest names every service a token exists for, the keychain
   item names, internal hostnames and the Bitwarden project names. None of that is a
   credential, but together it is a map of the infrastructure.

Regenerate them per machine rather than copying them between machines — this document is the
specification. What the manifest needs:

- `[project]` with `name`, `revision = "1.0"`, and `require_reason = "agents"`.
- `[providers]`: `keyring = "keyring://secretspec/shared/{profile}/{key}"` and
  `keyring_cache = "keyring://secretspec/cache/{project}/{profile}/{key}"`. Bitwarden aliases
  belong in `config.toml`, never here.
- `[defaults] providers = ["keyring"]`, or a neutral alias each machine binds itself.
- `[profiles.default]` with one entry per secret: a `description`, `required = false` for
  anything optional, `refs = { keyring = { item = "..." } }` to adopt a pre-existing keychain
  entry, and `composed = "${OTHER}"` for a value that duplicates another.
- `[scopes.*]` listing the secrets each tool needs. A scope must name at least one declared
  secret; an empty one is rejected.

`sspec check --no-prompt` is the acceptance test: every declared secret resolves, no missing
required ones. The sections below describe each of these in detail.

## The model

Three things that used to be one thing are now separate:

1. **Declaration** — *which* secrets exist, what each is for, which ones a tool needs. Lives in
   `$SECRETS_SPEC` (`~/.config/secretspec/secretspec.toml`), machine-local, no values.
2. **Storage** — the values, in the **macOS login keychain** and/or **Bitwarden Secrets
   Manager**. Nothing on disk in this repo, no dotfile, no `.env`.
3. **Delivery** — fetched *per command*, handed only to the process that needs them.

The third point is the change that matters. Previously every secret was exported into every
shell, so every editor, language server, `npm install` and AI agent launched from that
terminal inherited every production token, and a stray `env` or crash dump printed them. Now a
plain shell holds none:

```console
$ echo $DIGITALOCEAN_TOKEN        # nothing: not in the environment

$ with-secrets -s terraform tofu plan     # tofu gets exactly the terraform scope
```

## Day to day

| Command | What it does |
| --- | --- |
| `sspec set FORGEJO_API_TOKEN` | store a value (hidden prompt, straight to storage) |
| `sspec check` | what is declared vs. what is stored; no values printed |
| `sspec check --explain` | how each secret resolved, and from where |
| `sspec delete TAILSCALE_API_KEY` | forget a stored value |
| `sspec cache clear [NAME]` | force a refresh before the cache window expires |
| `with-secrets -s terraform tofu plan` | run one command with one scope's secrets in its env |
| `secrets-env -s sops` | load into *this* shell deliberately (prints names only) |
| `migrate-secrets` | one-shot import of the old plaintext files into the keychain |

`with-secrets` is the one to reach for. `secrets-env` is the escape hatch for a tool that must
be driven across several commands; it prints the names it loaded and nothing else.

**`sspec`, not bare `secretspec`.** It is a thin wrapper that passes `--file $SECRETS_SPEC`.
Several subcommands — `set`, `check`, `config provider login` — run "in a project" and find the
manifest by walking up from the working directory, so outside a project repo bare `secretspec`
fails with *No secretspec.toml found*. Plain `secretspec` still behaves normally inside a repo
that has its own manifest.

**Adding a secret:** `sspec add NAME -d "what it is"` (or edit the manifest and add it to a
scope), then `sspec set NAME`. Commit the manifest change — that is the point: the declaration
travels, the value never does.

**Rotating one:** `sspec set NAME` overwrites in place. No file to edit, nothing to grep for
afterwards.

**Autoload.** `load-secrets` exports nothing by default. `SECRETS_AUTOLOAD=1` before `.zshrc`
restores the old every-shell-holds-everything behaviour, narrowed by `SECRETS_SCOPE` /
`SECRETS_PROFILE`. It costs a keychain read per shell and gives up the isolation above.

## Scopes

A scope is a named subset of the manifest, so a tool is handed only its own credentials.
`with-secrets -s <scope>` also *strips* every other declared secret from the child process,
even one the parent shell exported.

| Scope | Contents |
| --- | --- |
| `terraform` | the `TF_VAR_*` vars plus DigitalOcean and Tailscale |
| `sops` | `SOPS_AGE_KEY_FILE`, `AGE_PUBLIC_KEY` |
| `aws` | the two long-lived AWS keys |

A scope's dependencies are resolved without being exposed: `terraform` exposes
`TF_VAR_forgejo_api_token`, which is composed from `FORGEJO_API_TOKEN` — the input is fetched
to build the value and then dropped, so the child never sees it.

## Where the values live

Provider aliases are declared at the top of the manifest:

- `keyring` — the macOS login keychain, addressed as `secretspec/shared/{profile}/{key}`.
  Deliberately without a `{project}` segment, so a project repo can declare the same names with
  `providers = ["keyring"]` and resolve these same entries instead of storing a second copy.
- `keyring_cache` — `secretspec/cache/{project}/{profile}/{key}`. Its own prefix because a
  cache must address a different store than the provider it caches.

Bitwarden aliases go in `config.toml`, not the manifest; see below.

## Adopted keychain entries

Four secrets predate this setup and already existed in the keychain under kebab-case names.
Rather than keep a second copy under the convention name, the manifest points at them:

| Declared name | Keychain service |
| --- | --- |
| `FORGEJO_API_TOKEN` | `msl-internal-forgejo-token` |
| `TAILSCALE_API_KEY` | `msl-tailscale-api-key` |
| `DIGITALOCEAN_TOKEN` | `digitalocean-api-key` |
| `AGE_PUBLIC_KEY` | `age-public-key` |

```toml
DIGITALOCEAN_TOKEN = { description = "...", refs = { keyring = { item = "digitalocean-api-key" } } }
```

Reads *and writes* target the original entry, so `sspec set` updates the same item that
`get_secret digitalocean-api-key` reads — one value, not two drifting apart on rotation.

The coordinates are scoped to the `keyring` alias rather than written as a bare `ref`, which
would apply to *every* provider: with Bitwarden enabled, a bare ref would send it looking for a
BWS secret literally named `digitalocean-api-key` instead of the flat key `DIGITALOCEAN_TOKEN`.
Verified behaviour, against throwaway manifests:

- coordinates scoped to the **selected** alias resolve through the adopted entry;
- coordinates scoped to a **defined but unselected** alias are ignored;
- naming an **undefined** alias is a load-time error, so a typo fails loudly;
- they still apply when the keychain is reached **through a cached wrapper alias**, which is
  what makes a Bitwarden-first route possible without losing them.

## Derived secrets

`TF_VAR_forgejo_api_token` holds the same value as `FORGEJO_API_TOKEN`, so it is derived rather
than stored twice:

```toml
TF_VAR_forgejo_api_token = { description = "...", composed = "${FORGEJO_API_TOKEN}" }
```

One value, two names: rotation is a single `sspec set FORGEJO_API_TOKEN`. The derived name is
read-only — `sspec set TF_VAR_forgejo_api_token` is refused, which is the point.

**`TF_VAR_git_token` is deliberately *not* derived from it**, despite looking like it should
be. It authenticates against a second, separate Forgejo deployment — codey's
(`msl.app.codey.ch`), used by mediaport's kubernetes stack for the `forgejo` provider and
Flux's git HTTP auth. Two instances, two tokens.

That one needs care:

- **It cannot be regenerated here.** Codey's Forgejo is administered by someone else.
- **It has exactly one copy**, at `secretspec/shared/default/TF_VAR_git_token` in this Mac's
  login keychain. No adopted entry, and it was deliberately excluded from the BWS import. Losing
  that keychain item means asking whoever runs that instance for a new token.

Back it up to the MSL project as soon as that alias is wired up.

## Bitwarden Secrets Manager

The intended source of truth. Producer systems write tokens straight into BWS, so a rotation
propagates to both Macs on its own instead of being re-entered per machine. The keychain then
holds a 1-hour cache, so a prompt or a terraform run never waits on the network.

Three projects, not interchangeable:

| Project | Alias | Role |
| --- | --- | --- |
| `homelab` | `bws_homelab` | personal infrastructure; the only project written to from here |
| `MSL` | `bws_msl` | work-*related* secrets — the entries whose keychain items are named `msl-*` |
| `homelab-k8s` | *(none)* | cluster-generated, migrating to OpenBao, read-only |

All three are projects in a **personal** Bitwarden account. Bitwarden is not used at work, so
`MSL` is simply where work-related secrets are kept for personal use — not an employer-managed
vault, and not reachable from the work laptop.

`homelab-k8s` is deliberately given **no alias**. SecretSpec has no read-only flag for a
provider and `secretspec set` writes to the first provider in a chain, so the only reliable way
to honour "never update by hand" is to leave it unaddressable. Those secrets are consumed by
cluster workloads, not a shell, so nothing is lost.

### Why the aliases live outside this repo

**Defined in `~/.config/secretspec/config.toml`, which is per-machine and uncommitted.** Two
reasons:

1. This repo is **public**, and an alias URI carries its project UUID. A UUID is an identifier
   rather than a credential — useless without a machine-account token — but it is still an
   exact handle on infrastructure, and the project names alone say more than a public repo
   needs to.
2. BWS is set up on the **personal laptop only**; Bitwarden is not used at work at all, so the
   work laptop resolves everything from its own keychain. Both machines share this manifest, so
   **no Bitwarden alias may be named in the committed manifest** — `providers =
   ["bws_homelab"]` there would fail on the work laptop. The `# project:` comments beside each
   secret record *ownership*, not routing.

### Setting it up

1. Install the `bws` CLI — **not in Homebrew**:
   <https://bitwarden.com/help/secrets-manager-cli/>
2. In the web vault → Secrets Manager → **Machine accounts**, create one, open its **Access
   tokens** tab → **Create access token**. It is shown **once** and cannot be retrieved later.
3. On that machine account's **Projects** tab, grant it access to the project. Without this,
   authentication succeeds and zero secrets resolve — which looks like a config bug. Read is
   enough if producers are the only writers; read/write if `sspec set` should write to BWS.
4. Store the token:
   ```sh
   sspec config provider login bws_homelab_remote
   ```
   It is the **leaf** alias that owns the credential, not the cached wrapper. The token goes
   into the keychain as `bws-homelab-access-token` and is passed only to secretspec's own `bws`
   subprocess — never into a process environment.
5. Verify. The error you get is the progress indicator: *bws CLI is not installed* → *credential
   not found* → secrets listed as missing → secrets resolving.
   ```sh
   sspec check --no-prompt --provider bws_homelab
   ```

A token belongs to a **machine account, not a project**. Since all three projects live in the
same personal account, one machine account granted both `homelab` and `MSL` needs only one
token — point both aliases' `credentials` at `bws-homelab-access-token` and run `login` once.
Each alias pins its credential to its own keychain item by default so that separate machine
accounts remain possible, which is the stricter option if you would rather the MSL token not
also unlock homelab. Never add a token to the keychain by hand: `login` writes it to the exact
location resolution reads back from.

### Copying existing values into BWS

`import` writes to the destination in the manifest's default chain, so pushing to BWS needs a
throwaway manifest whose `[defaults]` points at `bws_homelab` — do not edit the committed one.
Source coordinates stay keyed to `keyring`, so reads come from the adopted entries while the
destination uses flat BWS key names.

```sh
secretspec --file /path/to/throwaway.toml import keyring
```

It prints names and status, never values, and skips anything already in the destination, so it
is safe to re-run. Scope the throwaway manifest to one project's secrets: a blanket import
would push MSL-owned secrets into the personal `homelab` project. Keep out of it:
`SOPS_AGE_KEY_FILE` (a machine-specific path), MSL-owned secrets (`FORGEJO_API_TOKEN`,
`TAILSCALE_API_KEY`, `TF_VAR_git_token` — they belong in the MSL project), and any composed
secret (`import` skips derived values anyway).

### Status

`homelab` holds `DIGITALOCEAN_TOKEN`, `AGE_PUBLIC_KEY` and
`TF_VAR_homelab_project_id`. The manifest still defaults to `keyring`, so those three currently
exist in both places with nothing declaring which wins. Making BWS authoritative is the
indirection step below.

### Routing a machine through BWS

The manifest names a neutral alias; each machine binds it:

```toml
# committed manifest
[defaults]
providers = ["shell_store"]
```

```toml
# personal ~/.config/secretspec/config.toml — BWS first, keychain as fallback and cache
shell_store = { fallback = ["bws_homelab_remote", "keyring"], cache = { provider = "keyring_cache", max_age = "1h" } }

# work laptop — keychain only
shell_store = { fallback = ["keyring"], cache = { provider = "keyring_cache", max_age = "1h" } }
```

The cost is that `~/.config/secretspec/config.toml` becomes **mandatory on both machines**: one
that has not defined the alias fails on every secret naming it.

## Two machines

Secrets do not sync through this repo, by design: the manifest travels, the values stay in each
machine's own keychain (or come from BWS). After pulling on the other machine, `sspec check`
lists what still needs a `sspec set`.

`~/.config/secretspec/config.toml` is the per-machine seam — it is what lets this Mac resolve
through Bitwarden while the work laptop uses its keychain, without either machine editing a
shared file.

## Things that will bite you

- **Agents must say why.** `require_reason = "agents"` means a session SecretSpec detects as an
  AI coding agent must pass `--reason "..."` (`-r` on `with-secrets` / `secrets-env`) to touch a
  secret. Interactive use is unaffected. Access is logged, values never, to
  `~/.local/state/secretspec/audit.log`.
- **Keychain prompts.** macOS ties a keychain item to whatever created it. The first read of an
  adopted entry, and the first read after `brew upgrade secretspec` re-signs the binary, pops a
  dialog. Choose **Always Allow** — plain *Allow* grants one read and it returns every run.
- **`--provider` overrides everything**, including `refs` and a secret's own `providers`. Under
  `--provider bws_homelab`, a secret that lives only in the keychain reports missing. That is
  the flag, not a misconfiguration.
- **The BWS access token is not a declared secret.** It is a *provider credential*, stored by
  `sspec config provider login bws_homelab_remote` and handed only to secretspec's own `bws`
  subprocess. Declaring it would put the key to every other secret back into any shell that
  loads the profile. The old `BWS_ACCESS_TOKEN` declaration and its `bws` scope are gone;
  `secretspec/shared/default/BWS_ACCESS_TOKEN` is an orphaned leftover, safe to delete once
  `sspec check --provider bws_homelab` works.
- **Revoking a BWS token** takes up to an hour to stop an already-authenticated session.
- **`add_secret` / `get_secret` / `rm_secret`** remain thin `security(1)` wrappers for keychain
  items that are not SecretSpec's — the Nix Store volume password, for instance.

## History and leftovers

Secrets used to be plaintext files in `~/.local/secrets`, sourced into every shell by
`load-secrets`. `migrate-secrets` imports them into the keychain in a subshell, printing names
and status but never values, and skips anything already stored:

```sh
migrate-secrets
sspec check
rm -P ~/.local/secrets/*   # -P overwrites before unlinking
```

`load-secrets` nags on every shell start until those files are gone.

The migration created convention-named copies of the five secrets that already existed under
kebab-case names. Those `secretspec/shared/default/*` copies are now inert — nothing reads
them — but they are still present and should be deleted once you have confirmed each pair
matches. `secretspec/shared/default/TF_VAR_forgejo_api_token` is likewise orphaned by the
composed declaration.
