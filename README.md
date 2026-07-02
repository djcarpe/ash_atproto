# AshAtproto

An [Ash Framework](https://ash-hq.org) extension that implements the [AT Protocol](https://atproto.com) (the protocol behind Bluesky) — model your Ash resources once and get atproto record types, lexicon schemas, XRPC endpoints, and a good chunk of a working PDS for free.

## What this is

`AshAtproto` lets you declare an Ash resource as an atproto record collection, and it handles the atproto-specific plumbing:

- **`AshAtproto.Resource`** — a DSL extension for Ash resources. Declare an NSID, key type, and typed properties; the extension adds the `rkey`/`atproto_type`/`cid` attributes and the `create_record`/`get_record`/`list_records`/`put_record`/`delete_record` actions that map onto `com.atproto.repo.*`.
- **`AshAtproto.Domain`** — a DSL extension for Ash domains. Declares the service DID/handle for a domain and exposes its resources as an atproto service, including optional feed generator and labeler support.
- **`AshAtproto.Lexicon`** — generates atproto lexicon JSON schemas directly from a resource's DSL definition.
- **`AshAtproto.Plug`** — a Plug router that serves XRPC (`/xrpc/*`) and lexicon endpoints for a domain.

On top of the DSL, the library ships a fairly complete AT Protocol capability stack so you can run an actual PDS-like service:

| Area | Modules |
|---|---|
| Identity & crypto | `AshAtproto.CID`, `AshAtproto.Multibase`, `AshAtproto.Crypto`, `AshAtproto.JWT`, `AshAtproto.Identity` |
| Auth / sessions | `AshAtproto.PDS.SessionStore`, `AshAtproto.Auth.Plug` |
| Repo integrity | `AshAtproto.Repo.MST` (Merkle Search Tree), `AshAtproto.Repo.CAR` (CAR v1 files) |
| Firehose | `AshAtproto.Jetstream.Event`, `.Tap`, `.Client`, `.Supervisor` |
| Feed generators | `AshAtproto.Feed.Handler`, `AshAtproto.Feed.Cursor`, `AshAtproto.Domain.FeedGenerator` |
| Blob storage | `AshAtproto.Blob.Store`, `.MemoryStore`, `.Handler` |
| Labels | `AshAtproto.Label.Store` |
| Dev tooling | `mix ash_atproto.gen.resource` — scaffold a resource stub from an NSID |

See the moduledoc in `lib/ash_atproto.ex` for a runnable Quick Start example (defining a resource + domain and generating its lexicon).

## Requirements

- Elixir `~> 1.15` (developed against Elixir 1.19 / OTP 27)
- [Ash](https://hexdocs.pm/ash) `~> 3.0`

Optional, depending on which features you use:

- `plug` — required for `AshAtproto.Plug` / `AshAtproto.Auth.Plug`
- `websockex` — required for `AshAtproto.Jetstream.Client`
- `ash_sqlite` + `bandit` + `req` — used by the dev examples to run a real, storage-backed PDS

## Getting started

```bash
mix deps.get
```

Then either read through `lib/ash_atproto.ex`'s moduledoc for the DSL example, or jump straight to the runnable demos below.

## Running the tests

```bash
mix test
```

This runs with `--no-start` (see the `test` alias in `mix.exs`), since the library itself doesn't need an application supervision tree to run its test suite — 103 tests across:

- `test/ash_atproto/types_test.exs` — the atproto scalar types (`Nsid`, `Did`, `AtUri`, `Tid`, `Cid`, `BlobRef`)
- `test/ash_atproto/resource_test.exs` — the `AshAtproto.Resource` DSL, auto-added attributes/actions, NSID validation
- `test/ash_atproto/lexicon_test.exs` — lexicon schema generation from resource definitions
- `test/ash_atproto/plug_test.exs` — the XRPC/lexicon Plug router and JSON serializer

`test/support/example_resources.ex` holds the shared Ash resources/domains the tests exercise.

To run a single file or a specific test:

```bash
mix test test/ash_atproto/types_test.exs
mix test test/ash_atproto/plug_test.exs:21
```

### Proof scripts (end-to-end capability checks)

The test suite covers the DSL and lexicon generation, but the lower-level capability stack (CID, crypto, JWT, identity, MST, CAR, Jetstream, feed generators, blobs, labels) is exercised end-to-end by a standalone proof script rather than ExUnit:

```bash
mix run proof.exs
```

This walks through each phase (CID computation, base58btc/multibase, P-256 signing, JWT, DID resolution, Merkle Search Trees, CAR file build/parse, a live Jetstream connection, feed generator cursors, blob storage, and labels) and prints a ✓/✗ for each check. `proof.livemd` is the same walkthrough as a Livebook notebook.

### Demo / example servers

- `demo.exs` (`mix run demo.exs`) — defines a resource with `Ash.DataLayer.Simple` and walks through creating/reading/serializing a record and generating its lexicon, no database required.
- `examples/pds_server.exs` (`mix run examples/pds_server.exs`) — spins up a full PDS backed by SQLite (via `ash_sqlite`) on port 5000 and hits every XRPC endpoint end-to-end. Requires the `dev` deps (`ash_sqlite`, `bandit`, `req`).
- `examples/standalone_server.exs` — a minimal standalone server example.
- `xrpc_server.livemd` — Livebook walkthrough of standing up an XRPC server.

## Project layout

```
lib/ash_atproto/
  resource.ex, resource/          # AshAtproto.Resource DSL + transformers/verifiers
  domain.ex, domain/               # AshAtproto.Domain DSL + transformers/verifiers
  lexicon.ex                       # lexicon JSON generation
  plug.ex, plug/                   # XRPC router, handler, serializer
  types/                           # Nsid, Did, AtUri, Tid, Cid, BlobRef Ash types
  cid.ex, multibase.ex, crypto.ex, jwt.ex, identity.ex
  pds/, auth/                      # session store, JWT auth plug
  repo/                            # MST, CAR
  jetstream/                       # event, tap, client, supervisor
  feed/                            # feed generator handler + cursor
  blob/                            # blob store behaviour + memory store + handler
  label/                           # label store
lib/mix/tasks/                     # mix ash_atproto.gen.resource
test/                              # ExUnit suite (see above)
proof.exs / proof.livemd           # end-to-end capability proof, run via `mix run`
demo.exs / demo.livemd             # minimal in-memory demo
examples/                          # runnable example servers
```

## Status

This is a library under active development, not a released Hex package yet (`mix.exs` version `0.1.0`). The API surface — especially the capability-stack modules outside the core DSL — should be expected to change.
