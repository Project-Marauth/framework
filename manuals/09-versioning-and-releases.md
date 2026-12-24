# Versioning and Releases

The framework numbers its releases `A.B.cc`, and nobody bumps them by hand. Every push to `master` runs the **Version** workflow (`.github/workflows/version.yml`). It asks GitHub Copilot how big each new commit is, moves the version to match and publishes a GitHub release. The HL2RP schema runs the same workflow for its own version.

## Reading a version

`A.B.cc` is `MAJOR.MINOR.PATCH`, and the patch always has two digits. Tags carry a `v`, such as `v0.4.07`.

- **A, major** moves when a change breaks schemas or saved data: a public `marauth.*` function, hook or config key is removed, renamed or changes its arguments.
- **B, minor** moves when something new arrives without breaking anything: an addon, service, menu, command, hook or config option.
- **cc, patch** moves when existing behaviour is fixed or polished. It counts from `00` to `99`.

Commits nobody playing or running a server can notice, such as CI, docs and agent notes, move nothing. Below `1.0.00` a breaking change is held to a minor bump.

## Where the version lives

The framework keeps it in `gamemode/src/boot/sh_version.lua` (`GM.Version`). HL2RP keeps it in `gamemode/src/sh_version.lua` (`SCHEMA.version`). Do not edit these files. The next release overwrites them, and the tag history is what the workflow trusts.

## What a push does

1. The workflow finds the newest `vA.B.cc` tag on `master` and judges every commit after it.
2. Commits marked `[skip]`, or touching only CI, agent or docs files, count as no change.
3. Copilot judges the rest and answers major, minor, patch or none for each one. The verdicts apply in order, so three fixes and a feature on `0.2.04` end at `0.3.00`.
4. The workflow commits the new version file as **Release version A.B.cc**, tags it, pushes and publishes a release.

Release notes are the commit subjects, so write each one as a plain sentence about what changed for players or staff, with no code names.

If Copilot cannot be reached, the release still goes out. Those commits are judged from their subject instead and marked `heuristic` in the run summary.

## Copilot token

The workflow needs a secret called `COPILOT_GITHUB_TOKEN`:

1. Create a fine-grained token on your own account, not an organisation's, with the account permission **Copilot Requests**. Classic tokens (`ghp_`) do not work.
2. Store it as a repository secret: `gh secret set COPILOT_GITHUB_TOKEN --repo Project-Marauth/framework`.

Usage is billed to the token owner's Copilot plan. Note the expiry date, because releases quietly fall back to subject guessing once the token expires.

## Promoting a release by hand

Start **Version** from the Actions tab with **Run workflow**. The **bump** choice is `auto`, which behaves like a push, or `patch`, `minor` or `major`, which applies one bump to everything since the last release. Going from `0.x` to `1.0.00` is a `major` run, done when the framework is ready for production.

## Versioning your own schema

1. Copy `.github/workflows/version.yml` and `tools/versioning/judge_version.py` from the framework into your repository.
2. In the workflow, change `--kind framework` to `--kind schema`, and point `VERSION_FILE` at your own file, such as `gamemode/src/sh_version.lua` holding `SCHEMA.version = "0.1.00"`.
3. Remove `SCHEMA.version` from your `boot.lua`, since that file now sets it.
4. Add the `COPILOT_GITHUB_TOKEN` secret.
