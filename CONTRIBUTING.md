# Contributing to Marauth

Thank you for helping improve the framework. This guide explains how to send a change.

## Workflow

1. Fork the repository.
2. Branch from `master` in your fork. Do not work directly on `master`.
3. Make one change per branch and open one pull request for it. Keep pull requests small and focused, so they are quick to review.
4. Open the pull request against `master` in `Project-Marauth/framework`. Fill in the pull request template completely.

## Code style

Follow [Code Style and Logging](manuals/07-code-style-and-logging.md). The rules you will hit most often are:

- Indent with 4 spaces. Never use tabs.
- Keep spaces inside conditions, and none inside calls: `if ( cond ) then` and `print(value)`.
- Use `!` and `!=`, not `not` and `~=`.
- Prefix booleans with `b`, such as `bNoNetworking`.
- Put GLuaLS `---@` doc comments above public functions only. Do not put comments inside function bodies.
- Log through the `marauth.util` printers, never through bare `print`, `MsgC` or `ErrorNoHalt`.

The manual has the full list, with examples.

## Commit messages

Commit subjects are the changelog. Release notes are built from them, so write each subject as a plain-English sentence about what changes for players, staff or developers.

- Good: `Fix doors staying locked after a server restart`
- Not good: `feat: door persistence` or `fix(doors): call SaveDoorState in sv_door.lua`

Do not use `feat:` or similar prefixes, and do not put code identifiers in the subject. See [Versioning and Releases](manuals/09-versioning-and-releases.md) for how the version is worked out from commits.

## Rules you must not break

- Never edit the version file, `gamemode/src/boot/sh_version.lua`. The release workflow owns it.
- Validate every client network payload on the server before acting on it.
- Do not add files or code that copy, embed or reproduce third-party assets or code.

## Testing

Test on a local listen server or a dedicated server before you open a pull request. Say in the pull request what you tested and how, including the schema and addons you used. A change that was not run is not ready for review.

## Review

The repository owner reviews every pull request. They may request changes, and they may squash or merge a pull request at their discretion. Keep your branch up to date with `master` if asked.

Contributions are reviewed and, if merged, become part of the framework under its licence, the [MIT License](LICENSE). Only submit work you have the right to license that way.

## Questions

Open an issue with the **Question** template. For bugs and feature requests, use the matching template. Do not open a public issue for a security problem. See [SECURITY.md](SECURITY.md).
