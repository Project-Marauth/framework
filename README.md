# Marauth

A roleplay framework for Garry's Mod and the foundation of Project: Resilience. Marauth is its own framework, built in-house. It follows the same practices as Parallax, our earlier framework, and includes some code from Parallax and other credited open-source projects.

## Getting started

[Getting Started](manuals/01-getting-started.md) takes you from installation to first boot, and
[Creating a Schema](manuals/02-creating-a-schema.md) builds your own game on top. The
[skeleton schema](https://github.com/Project-Marauth/skeleton) is a blank one to start from.

Marauth has not reached version 1.0. Its APIs can change between versions, and it comes without
a support guarantee or warranty.

## Contributing

To report a problem or send a change, read [CONTRIBUTING.md](CONTRIBUTING.md), the
[Code of Conduct](CODE_OF_CONDUCT.md) and the [security policy](SECURITY.md).

## Licence

Copyright (c) 2026 Riggs, bloodycop and the Marauth contributors.

Marauth is released under the [MIT License](LICENSE). You may use, change, share and sell it, also
as part of closed-source work, as long as you keep the copyright and licence notice. It comes
without any warranty.

Some bundled material belongs to others and keeps its own terms instead:

- Code from Helix, NutScript, the Parallax Framework and Mantle is listed with its licences in the
  [third-party notices](THIRD_PARTY_NOTICES.md).
- The third-party libraries in `gamemode/src/external` belong to their authors, as credited in the
  files. `cl_outline.lua` (WardenPotato and ShadowBonnieRUS) and `cl_scrcache.lua` (Srlion and
  Winkarst) were published without a licence.
- The `base_*`, `edit_*` and `gmod_*` entities in `entities/entities`, and the tools, weapons and
  menu code in `gamemode/addons/spawnmenu` that are ported from Sandbox, come from Garry's Mod and
  belong to Facepunch Studios.
- `gamemode/addons/spawnmenu/shared/rubat_extended_spawnmenu.lua` is the Extended Spawnmenu addon by
  Robotboy655.
- The instructor lessons, textures and map definitions are Valve's; see the
  [attribution](gamemode/addons/tutorials/INSTRUCTOR.md#attribution).
- The [nameplate](content/materials/marauth/icons/nameplates/LICENSE.txt) and
  [requirement](content/materials/marauth/icons/requirements/LICENSE.txt) icons list their sources
  and licences beside the files.
- The fonts in `content/resource/fonts` and `tools/wiki/assets/fonts` belong to their publishers.
- `tools/shaders/bin/ShaderCompile.exe` is a third-party tool by SCell555; see the
  [shader notes](tools/shaders/README.md).

## Documentation wiki

The framework's manuals and generated API reference are published to
**<https://wiki.project-marauth.com>**.

### Pipeline

1. `tools/generate_docs.py` scans `gamemode/src` and `gamemode/addons` for GLuaLS `---@`
   doc comments and writes Markdown into `docs/` (gitignored), plus a regenerated `mkdocs.yml`.
   `manuals/` and `home.md` are copied in as the hand-written guides.
2. `mkdocs build` renders `docs/` into `site/` (gitignored).
3. `site/` is served by the `project-marauth-wiki` Cloudflare Worker (see `wrangler.jsonc`),
   which owns the `wiki.project-marauth.com` custom domain.

`.github/workflows/build-wiki.yml` runs all three on every push to `master` that touches
`gamemode/**`, `manuals/**`, `home.md`, or the doc tooling, and on manual dispatch.

### Building locally

```sh
pip install -r tools/requirements.txt
python tools/generate_docs.py
python -m mkdocs serve          # live preview on http://127.0.0.1:8000
python -m mkdocs build --strict # or render into ./site (CI uses --strict)
```

A markdown link in a doc comment that points at a `.lua` file is rewritten to the generated
page for that source, computed relative to each page it appears on. If the target has no
generated page, the link degrades to plain text rather than shipping a dead link. CI builds
with `--strict`, so a genuinely broken link fails the deploy instead of silently publishing.

### Deploy secrets

The workflow needs two repository secrets on `Project-Marauth/framework`:

- `CLOUDFLARE_API_TOKEN` — token with **Workers Scripts: Edit** and **Zone: DNS: Edit**
  (the DNS scope lets the first deploy create the `wiki` record for the custom domain).
- `CLOUDFLARE_ACCOUNT_ID` — the account ID from the Cloudflare dashboard URL.
