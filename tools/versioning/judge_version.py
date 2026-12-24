"""Collect the commits since the last release and turn them into one new ``A.B.cc`` version with a changelog.

Run by the Version workflow (``.github/workflows/version.yml``) when a programmer runs ``/changelog`` in Discord.
A push releases nothing on its own: every commit since the newest ``v*`` tag waits for the next run, which
judges them together through GitHub Copilot (the Copilot CLI in prompt mode with every tool switched off).
Copilot gives each commit one verdict and writes the player-facing changelog of the release:

* ``major`` (A): a breaking change. Below ``1.0.00`` it is held to a minor bump, because the first
  production release is promoted by hand from the workflow's manual run.
* ``minor`` (B): a backward-compatible feature or addition. Resets the patch to ``00``.
* ``patch`` (cc): a backward-compatible fix, counted ``00`` to ``99``. Past ``99`` it rolls into the
  next minor.
* ``none``: nothing a player or server can notice, such as CI, agent tooling or ``[skip]`` commits.

A release moves the version once, by the largest verdict among its commits, so each batch of work is one
version step instead of one per commit. A run whose commits are all ``none`` releases nothing.

When Copilot cannot be reached, a commit falls back to a guess from its subject and the subject becomes its
changelog line, so a release is never blocked. With no ``v*`` tag in the repository yet, the run seeds the
history instead: it tags HEAD with the version the version file already holds and judges nothing.

The script only rewrites the version file and writes the release notes, the step summary and a small
``KEY=value`` result file. Committing, tagging, pushing and publishing the release is the workflow's job.
The notes open with the changelog as ``## Additions``, ``## Changes`` and ``## Bug fixes`` lists, ahead of
a ``<details>`` block of commits. The Project: Resilience platform reads those lists from the published
release and posts them to Discord, so keep that shape when changing the notes.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shlex
import subprocess
import sys
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path

BOT_EMAIL = "41898282+github-actions[bot]@users.noreply.github.com"
TAG_MATCH = "v[0-9]*.[0-9]*.[0-9]*"
VERSION_LITERAL = re.compile(r'"(\d+)\.(\d+)\.(\d+)"')
TAG_LITERAL = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
CONVENTIONAL_PREFIX = re.compile(r"^(\w+)(?:\([^)]*\))?!?:\s*")
BUMPS = ("none", "patch", "minor", "major")
NON_GAME_PREFIXES = (".github/", ".claude/", ".Codex/", ".agents/", "tools/versioning/", "manuals/", "docs/")
NON_GAME_FILES = ("AGENTS.md", "CLAUDE.md", "README.md", "home.md", "mkdocs.yml", ".gitignore", ".gitattributes")
COPILOT_COMMAND = shlex.split(os.environ.get("COPILOT_COMMAND", "copilot"))
DEFAULT_MODEL = "auto"
PROMPT_BYTE_BUDGET = 90000
COMMIT_BODY_LIMIT = 2000
COMMIT_DIFF_LIMIT = 6000
COMMIT_STAT_LIMIT = 1500
ENTRY_LIMIT = 240

SECTIONS = (
    ("additions", "Additions"),
    ("changes", "Changes"),
    ("fixes", "Bug fixes"),
)
SECTION_IDS = tuple(section for section, _ in SECTIONS)
SECTION_ALIASES = {
    "addition": "additions", "added": "additions", "new": "additions",
    "change": "changes", "changed": "changes",
    "fix": "fixes", "fixed": "fixes", "bug fixes": "fixes", "bugfixes": "fixes",
}

FALLBACK_VERBS = frozenset((
    "add", "allow", "block", "change", "count", "fix", "gate", "improve", "increase", "limit", "lock", "lower",
    "move", "prevent", "raise", "reduce", "refuse", "remove", "rename", "replace", "require", "restore", "rework",
    "share", "unlock", "update",
))
IRREGULAR_PAST = {
    "build": "built", "give": "gave", "hide": "hid", "keep": "kept", "let": "let", "make": "made",
    "rebuild": "rebuilt", "show": "showed", "simplify": "simplified", "speed": "sped", "stop": "stopped",
}

PROJECT_SUMMARIES = {
    "framework": "the marauth framework, the Garry's Mod roleplay gamemode that the HL2RP server and other schemas run on",
    "schema": "the HL2RP schema, the Half-Life 2 roleplay game a Garry's Mod server runs on top of the marauth framework",
}

PROJECT_RUBRICS = {
    "framework": (
        "The repository is the marauth framework, a Garry's Mod roleplay gamemode that schemas such as "
        "HL2RP derive from. Its public surface is the marauth.* Lua API, gamemode and framework hooks, "
        "the networked message formats, the database tables and the config keys schemas override.\n"
        "- major: breaks schemas or saved data. A public marauth.* function, hook or config key is "
        "removed, renamed or changes its arguments or return value; a database table or saved format "
        "changes so old data no longer loads or needs a wipe; a net message format changes so server and "
        "client must be redeployed together; a schema must change its own code to keep working.\n"
        "- minor: adds something without breaking anything. A new module, service, UI, menu tab, item "
        "base, entity, command, hook, config option or public API; a new gameplay system or a clearly "
        "new behaviour players will notice.\n"
        "- patch: fixes or polishes existing behaviour. Bug fixes, crash fixes, balance and tuning, "
        "performance, wording, visual polish of an existing screen, internal refactors that change "
        "nothing outside.\n"
        "- none: nothing a player, server owner or schema can notice: CI workflows, agent notes, "
        "documentation-only edits, local tooling."
    ),
    "schema": (
        "The repository is the HL2RP schema, a Half-Life 2 roleplay schema built on the marauth "
        "framework for Garry's Mod. Its surface is the factions, classes, items, entities, addons, "
        "config and saved player data that a live server and its players rely on.\n"
        "- major: forces a coordinated redeploy or breaks saved data. Characters, inventories or saved "
        "world state no longer load or need a wipe; item, faction or class ids are removed or renamed so "
        "saved records break; the schema now needs a framework change that is not yet released.\n"
        "- minor: adds something without breaking anything. A new faction, class, item, weapon, entity, "
        "addon, command, menu, map config or gameplay system; a clearly new behaviour players will "
        "notice.\n"
        "- patch: fixes or polishes existing behaviour. Bug fixes, balance and tuning, performance, "
        "wording, sounds or visuals of an existing feature, internal refactors that change nothing "
        "outside.\n"
        "- none: nothing a player or server owner can notice: CI workflows, agent notes, "
        "documentation-only edits, local tooling."
    ),
}

CHANGELOG_RULES = (
    "- Each entry is one plain-English sentence ending with a full stop, under 200 characters. Start additions "
    'with "Added" and fixes with "Fixed". Write changes as what is true now, in the form "Lockers now ..." or '
    '"Players can no longer ...".\n'
    "- Say what a player or staff member notices in game, never how the code does it: no file, function, hook, "
    "variable or table names, no commit hashes, no developer jargon and no em dashes.\n"
    "- Check every entry against the diff so it says what the change really does. A fix names what was wrong "
    'before it, such as "Fixed doors staying locked after a restart."\n'
)

ANSWER_RULES = "Answer with one JSON object and nothing else, no prose and no code fence, in this form: "


@dataclass(frozen=True)
class Version:
    """A version in ``A.B.cc`` form."""

    major: int
    minor: int
    patch: int

    def __str__(self) -> str:
        return f"{self.major}.{self.minor}.{self.patch:02d}"

    @property
    def tag(self) -> str:
        """The git tag and release name for this version, prefixed with ``v``."""
        return f"v{self}"

    def bump(self, kind: str, forced: bool = False) -> "Version":
        """Return the version one ``kind`` step later, holding pre-production majors to a minor unless forced."""
        if kind == "major" and (self.major > 0 or forced):
            return Version(self.major + 1, 0, 0)

        if kind in ("major", "minor"):
            return Version(self.major, self.minor + 1, 0)

        if kind == "patch":
            if self.patch >= 99:
                return Version(self.major, self.minor + 1, 0)

            return Version(self.major, self.minor, self.patch + 1)

        return self


@dataclass
class Commit:
    """A commit waiting for a verdict, with what the judge is shown about it."""

    sha: str
    subject: str
    body: str
    author_email: str
    files: list[str]
    stat: str = ""
    diff: str = ""
    bump: str = "none"
    reason: str = ""
    source: str = ""

    @property
    def short(self) -> str:
        """The seven-character abbreviation used in notes and the step summary."""
        return self.sha[:7]


@dataclass
class Entry:
    """One line of the player changelog, with the commits it describes and the prompt that wrote it."""

    section: str
    text: str
    commits: list[str] = field(default_factory=list)
    origin: str = ""


def git(*args: str, check: bool = True) -> str:
    """Run git with ``args`` and return its stripped stdout."""
    result = subprocess.run(["git", *args], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if check and result.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {result.stderr.strip()}")

    return result.stdout.strip()


def read_file_version(path: Path) -> Version:
    """Read the first ``"X.Y.Z"`` string literal in the version file."""
    match = VERSION_LITERAL.search(path.read_text(encoding="utf-8"))
    if match is None:
        raise RuntimeError(f"No version literal found in {path}")

    return Version(int(match[1]), int(match[2]), int(match[3]))


def write_file_version(path: Path, version: Version) -> None:
    """Replace the first ``"X.Y.Z"`` string literal in the version file, keeping its line endings."""
    raw = path.read_bytes().decode("utf-8")
    updated = VERSION_LITERAL.sub(f'"{version}"', raw, count=1)
    path.write_bytes(updated.encode("utf-8"))


def latest_tag() -> str | None:
    """Return the newest release tag reachable from HEAD, or None before the first release."""
    tag = git("describe", "--tags", "--abbrev=0", "--match", TAG_MATCH, "HEAD", check=False)
    return tag if TAG_LITERAL.match(tag) else None


def parse_tag(tag: str) -> Version:
    """Turn a ``vA.B.cc`` tag back into a version."""
    match = TAG_LITERAL.match(tag)
    if match is None:
        raise RuntimeError(f"{tag} is not a vA.B.cc release tag")

    return Version(int(match[1]), int(match[2]), int(match[3]))


def collect_commits(tag: str) -> list[Commit]:
    """List every commit after ``tag``, on both sides of any merge, oldest first, without merges or release commits."""
    shas = git("rev-list", "--reverse", "--date-order", "--no-merges", f"{tag}..HEAD").split()
    commits = []
    for sha in shas:
        header = git("show", "-s", "--format=%s%x1f%b%x1f%ae", sha).split("\x1f")
        author_email = header[2].strip() if len(header) > 2 else ""
        if author_email == BOT_EMAIL:
            continue

        files = [line for line in git("show", "--format=", "--name-only", sha).splitlines() if line]
        commit = Commit(
            sha=sha,
            subject=header[0].strip(),
            body=header[1].strip() if len(header) > 1 else "",
            author_email=author_email,
            files=files,
        )
        commit.stat = git("show", "--format=", "--stat=120", sha)[:COMMIT_STAT_LIMIT]
        commit.diff = git("show", "--format=", "--no-color", "--no-ext-diff", "-U2", sha)[:COMMIT_DIFF_LIMIT]
        commits.append(commit)

    return commits


def is_non_game_file(path: str) -> bool:
    """True for files that never reach a game server: CI, agent tooling, documentation and repository plumbing."""
    return path.startswith(NON_GAME_PREFIXES) or path.split("/")[-1] in NON_GAME_FILES


def judge_locally(commit: Commit) -> bool:
    """Settle the commits that need no Copilot call, returning True when a verdict was set."""
    if commit.subject.lower().startswith("[skip]"):
        commit.bump, commit.reason, commit.source = "none", "Marked [skip]: agent or tooling change.", "rule"
        return True

    if commit.files and all(is_non_game_file(path) for path in commit.files):
        commit.bump, commit.reason, commit.source = "none", "Touches only CI, tooling or documentation files.", "rule"
        return True

    return False


def judge_by_heuristic(commit: Commit, why: str) -> None:
    """Guess a verdict from the subject's leading verb when Copilot is unavailable."""
    subject = CONVENTIONAL_PREFIX.sub("", commit.subject)
    is_addition = re.match(r"^(add|introduce|create|support|let|allow)\b", subject, re.IGNORECASE)
    commit.bump = "minor" if is_addition or commit.subject.lower().startswith("feat") else "patch"
    commit.reason = f"Guessed from the subject because Copilot was unavailable ({why})."
    commit.source = "heuristic"


def describe_commit(commit: Commit) -> str:
    """Render one commit for the judge prompt."""
    body = commit.body[:COMMIT_BODY_LIMIT] or "(no body)"
    return (
        f"### Commit {commit.sha}\n"
        f"Subject: {commit.subject}\n"
        f"Body:\n{body}\n\n"
        f"Files changed:\n{commit.stat}\n\n"
        f"Diff (may be truncated):\n{commit.diff}\n"
    )


def build_batches(commits: list[Commit], budget: int) -> list[list[Commit]]:
    """Pack commits into prompts that stay well under the per-argument limit of a Linux command line."""
    batches, current, size = [], [], 0
    for commit in commits:
        cost = len(describe_commit(commit).encode("utf-8"))
        if current and size + cost > budget:
            batches.append(current)
            current, size = [], 0

        current.append(commit)
        size += cost

    if current:
        batches.append(current)

    return batches


def build_prompt(kind: str, batch: list[Commit]) -> str:
    """Build the prompt that asks Copilot for one verdict per commit in ``batch`` and the changelog lines they earn."""
    instructions = (
        f"You are the release manager for {PROJECT_SUMMARIES[kind]}. Versions use the A.B.cc form "
        "(MAJOR.MINOR.PATCH, patch always two digits). The commits below were pushed since the last release "
        "and ship together as one release. Do two jobs. Do not use any tools: everything you need is in this "
        "prompt.\n\n"
        "Job 1, verdicts. Judge each commit on its own and pick exactly one bump: major, minor, patch or none. "
        "Pick the smallest bump that is honest about the change. Commit subjects are written in plain English "
        "for players; read the diff to confirm them.\n"
        f"{PROJECT_RUBRICS[kind]}\n\n"
        "Job 2, changelog. Write the entries players will read in this release's changelog post on Discord.\n"
        "- Put each entry in one section: additions for something new players can use or see; changes for "
        "things that now look, sound, cost or behave differently, including balance changes and removals; "
        "fixes for bugs and broken behaviour that now work.\n"
        f"{CHANGELOG_RULES}"
        "- Merge commits that make or finish the same change into one entry. Leave out every commit judged "
        "none and anything nobody playing would notice, such as internal refactors, logging, tooling and code "
        "that only other code uses.\n"
        "- Within each section, put what players will care about most first. Never invent details the commits "
        "do not support.\n\n"
        f"{ANSWER_RULES}"
        '{"judgments": [{"sha": "<full sha>", "bump": "major|minor|patch|none", "reason": "<one short '
        'plain-English sentence>"}], "changelog": [{"section": "additions|changes|fixes", "text": "<entry>", '
        '"commits": ["<full sha>"]}]}. Give one judgment per commit, in the order given. The changelog may be '
        "an empty list.\n\n"
    )
    return instructions + "\n".join(describe_commit(commit) for commit in batch)


def build_edit_prompt(kind: str, entries: list[Entry]) -> str:
    """Build the prompt that merges a changelog drafted over several prompts into one."""
    draft = []
    for section, _ in SECTIONS:
        lines = [f"- {entry.text}" for entry in entries if entry.section == section]
        if lines:
            draft += [f"{section}:", *lines]

    return (
        f"You are editing the changelog of one release of {PROJECT_SUMMARIES[kind]}. It was drafted in parts, "
        "so it may repeat itself. Turn the draft below into the final changelog players will read on Discord. "
        "Do not use any tools.\n"
        "- Merge entries that describe the same change into one, and drop repeats.\n"
        "- Keep every distinct change and never add one: everything you write must come from the draft.\n"
        "- Keep three sections: additions, changes and fixes. Move an entry only when it is clearly in the "
        "wrong one.\n"
        "- Within each section, put what players will care about most first.\n"
        f"{CHANGELOG_RULES}\n"
        f"{ANSWER_RULES}"
        '{"changelog": [{"section": "additions|changes|fixes", "text": "<entry>"}]}\n\n'
        "Draft:\n" + "\n".join(draft) + "\n"
    )


def extract_answer(output: str) -> dict:
    """Pull the JSON object out of Copilot's answer, tolerating a code fence or stray prose around it."""
    first, last = output.find("{"), output.rfind("}")
    if first < 0 or last <= first:
        raise RuntimeError(f"Copilot answered without JSON: {output.strip()[:200]}")

    parsed = json.loads(output[first:last + 1])
    if not isinstance(parsed, dict):
        raise RuntimeError("Copilot's answer was not a JSON object")

    return parsed


def ask_copilot(model: str, prompt: str, workdir: Path, key: str) -> dict:
    """Ask the Copilot CLI one question with every tool switched off, retrying once, for an answer holding a ``key`` list."""
    command = [
        *COPILOT_COMMAND, "-p", prompt, "-s", "--no-ask-user", "--available-tools=",
        "--disable-builtin-mcps", "--no-custom-instructions",
    ]
    if model:
        command += ["--model", model]

    error = "no attempt made"
    for attempt in range(2):
        if attempt > 0:
            time.sleep(15)

        result = subprocess.run(
            command, cwd=workdir, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600,
        )
        if result.returncode != 0:
            error = f"copilot exited {result.returncode}: {(result.stderr or result.stdout).strip()[:300]}"
            continue

        try:
            answer = extract_answer(result.stdout)
        except (RuntimeError, ValueError) as parse_error:
            error = str(parse_error)
            continue

        if isinstance(answer.get(key), list):
            return answer

        error = f"Copilot's answer had no {key} list"

    raise RuntimeError(error)


def apply_judgments(batch: list[Commit], judgments: list) -> None:
    """Match Copilot's judgments back to their commits by sha prefix, then by position."""
    by_sha = {}
    for entry in judgments:
        if isinstance(entry, dict) and isinstance(entry.get("sha"), str):
            by_sha[entry["sha"].strip().lower()[:7]] = entry

    for index, commit in enumerate(batch):
        entry = by_sha.get(commit.short)
        if entry is None and index < len(judgments) and isinstance(judgments[index], dict):
            entry = judgments[index]

        bump = str((entry or {}).get("bump", "")).strip().lower()
        if bump not in BUMPS:
            judge_by_heuristic(commit, "no usable verdict for this commit")
            continue

        commit.bump = bump
        commit.reason = str(entry.get("reason", "")).strip()
        commit.source = "copilot"


def clean_entry(text: object) -> str:
    """Tidy one changelog line into a single capitalised sentence without list markers or em dashes."""
    line = re.sub(r"\s+", " ", str(text or "")).strip()
    line = re.sub(r"^(?:[-*+\u2022]\s+|#+\s*)", "", line)
    line = re.sub(r"\s*\u2014\s*", ", ", line)
    if len(line) > ENTRY_LIMIT:
        line = line[:ENTRY_LIMIT].rsplit(" ", 1)[0].rstrip(",;:") + "..."

    if not line:
        return ""

    if line[-1] not in ".!?":
        line += "."

    return line[0].upper() + line[1:]


def section_id(value: object) -> str:
    """Normalise a section name from Copilot to one of the changelog's sections, or an empty string."""
    name = str(value or "").strip().lower()
    return name if name in SECTION_IDS else SECTION_ALIASES.get(name, "")


def parse_entries(raw: object, batch: list[Commit], origin: str) -> list[Entry]:
    """Keep the well-formed changelog entries from Copilot's answer, matching their commits back by sha prefix."""
    if not isinstance(raw, list):
        return []

    known = {commit.short: commit.sha for commit in batch}
    entries = []
    for item in raw:
        if not isinstance(item, dict):
            continue

        section, text = section_id(item.get("section")), clean_entry(item.get("text"))
        if not section or not text:
            continue

        shas = item.get("commits") if isinstance(item.get("commits"), list) else []
        prefixes = [str(sha).strip().lower()[:7] for sha in shas]
        entries.append(Entry(section, text, [known[prefix] for prefix in prefixes if prefix in known], origin))

    return entries


def past_tense(subject: str) -> str:
    """Put the leading verb of an imperative commit subject into the past tense, leaving unknown openings alone."""
    first, _, rest = subject.strip().partition(" ")
    verb = first.lower()
    if verb in IRREGULAR_PAST:
        past = IRREGULAR_PAST[verb]
    elif verb in FALLBACK_VERBS:
        past = verb + "d" if verb.endswith("e") else verb + "ed"
    else:
        return subject.strip()

    return " ".join(part for part in (past.capitalize(), rest) if part)


def fallback_entry(commit: Commit) -> Entry:
    """Turn a commit Copilot could not judge into a changelog line built from its subject."""
    prefix = CONVENTIONAL_PREFIX.match(commit.subject)
    kind = prefix[1].lower() if prefix else ""
    subject = commit.subject[prefix.end():] if prefix else commit.subject
    verb = subject.strip().partition(" ")[0].lower()
    if verb == "fix" or kind == "fix":
        section = "fixes"
    elif commit.bump in ("major", "minor"):
        section = "additions"
    else:
        section = "changes"

    return Entry(section, clean_entry(past_tense(subject)), [commit.sha], "fallback")


def judge_commits(kind: str, model: str, commits: list[Commit], cache: dict, workdir: Path, budget: int) -> list[Entry]:
    """Give every commit a verdict and draft the changelog: from the cache, by rule, by Copilot, or from subjects."""
    verdicts = cache.get("verdicts", {})
    entries = [Entry(**item) for item in cache.get("entries", []) if isinstance(item, dict)]
    pending = []
    for commit in commits:
        cached = verdicts.get(commit.sha)
        if cached:
            commit.bump, commit.reason, commit.source = cached["bump"], cached["reason"], cached["source"]
        elif not judge_locally(commit):
            pending.append(commit)

    for batch in build_batches(pending, budget):
        try:
            answer = ask_copilot(model, build_prompt(kind, batch), workdir, "judgments")
        except (RuntimeError, OSError, ValueError, subprocess.SubprocessError) as error:
            print(f"Copilot could not judge, falling back to the subject heuristic: {error}", file=sys.stderr)
            for commit in batch:
                judge_by_heuristic(commit, str(error)[:120])

            continue

        apply_judgments(batch, answer["judgments"])
        entries += parse_entries(answer.get("changelog"), batch, batch[0].sha)

    described = {sha for entry in entries for sha in entry.commits}
    for commit in commits:
        if commit.source == "heuristic" and commit.bump != "none" and commit.sha not in described:
            entries.append(fallback_entry(commit))

    return entries


def finish_changelog(kind: str, model: str, entries: list[Entry], workdir: Path) -> list[Entry]:
    """Merge a changelog drafted over several prompts into one, keeping the draft when the edit fails or loses too much."""
    if len({entry.origin for entry in entries}) < 2:
        return entries

    try:
        answer = ask_copilot(model, build_edit_prompt(kind, entries), workdir, "changelog")
    except (RuntimeError, OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Copilot could not merge the changelog, keeping the draft: {error}", file=sys.stderr)
        return entries

    edited = parse_entries(answer["changelog"], [], "edit")
    if len(edited) * 3 < len(entries):
        print("Copilot's merged changelog dropped too much, keeping the draft.", file=sys.stderr)
        return entries

    return edited


def load_cache(path: Path | None) -> dict:
    """Load verdicts and drafted entries from an earlier attempt of the same run, so a push retry asks Copilot nothing twice."""
    if path is None or not path.exists():
        return {}

    try:
        cache = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}

    return cache if isinstance(cache, dict) else {}


def save_cache(path: Path | None, commits: list[Commit], entries: list[Entry], cache: dict) -> None:
    """Store every verdict reached by Copilot or a rule, keyed by full sha, and the entries Copilot drafted."""
    if path is None:
        return

    verdicts = cache.setdefault("verdicts", {})
    for commit in commits:
        if commit.source in ("copilot", "rule"):
            verdicts[commit.sha] = {"bump": commit.bump, "reason": commit.reason, "source": commit.source}

    cache["entries"] = [asdict(entry) for entry in entries if entry.origin != "fallback"]
    path.write_text(json.dumps(cache, indent=2), encoding="utf-8")


def release_bump(commits: list[Commit]) -> str:
    """The largest verdict among the commits, which is the one step the release takes."""
    return max((commit.bump for commit in commits), key=BUMPS.index, default="none")


def compare_url(previous: str, current: str) -> str:
    """Link to the diff between two tags on GitHub, or an empty string outside Actions."""
    server = os.environ.get("GITHUB_SERVER_URL", "https://github.com")
    repository = os.environ.get("GITHUB_REPOSITORY")
    if not repository:
        return ""

    return f"{server}/{repository}/compare/{previous}...{current}"


def build_notes(entries: list[Entry], commits: list[Commit], previous: str, version: Version, forced_bump: str) -> str:
    """Write the release notes: the player changelog by section, then the commits for developers and a compare link."""
    lines = []
    if forced_bump != "auto":
        lines += [f"This release was promoted by hand as a {forced_bump} release.", ""]

    for section, title in SECTIONS:
        texts = [entry.text for entry in entries if entry.section == section]
        if texts:
            lines += [f"## {title}", *[f"- {text}" for text in texts], ""]

    if not entries:
        lines += ["Nothing in this release changes what players see; it holds behind-the-scenes work only.", ""]

    if commits:
        count = f"{len(commits)} commit" if len(commits) == 1 else f"{len(commits)} commits"
        lines += ["<details>", f"<summary>{count} in this release</summary>", ""]
        lines += [f"- {commit.short} {commit.subject}" for commit in commits]
        lines += ["", "</details>", ""]

    compare = compare_url(previous, version.tag)
    if compare:
        lines.append(f"Full list of changes: {compare}")

    return "\n".join(lines).strip() + "\n"


def build_summary(commits: list[Commit], previous: str, version: Version | None, bump: str, model: str, notes: str) -> str:
    """Write the step summary: every verdict and why it was reached, then the release notes it produced."""
    target = f"{version.tag} ({bump})" if version else "no release"
    lines = [
        f"### Version judge: {previous} to {target}",
        "",
        f"Model: `{model}`",
        "",
        "| Commit | Bump | Judged by | Reason |",
        "| --- | --- | --- | --- |",
    ]
    for commit in commits:
        reason = commit.reason.replace("|", "/")
        subject = commit.subject.replace("|", "/")
        lines.append(f"| `{commit.short}` {subject} | {commit.bump} | {commit.source} | {reason} |")

    if notes:
        lines += ["", "#### Release notes", "", notes]

    return "\n".join(lines) + "\n"


def write_result(path: Path, values: dict) -> None:
    """Write the ``KEY=value`` file the workflow sources after the script returns."""
    path.write_text("".join(f"{key}={value}\n" for key, value in values.items()), encoding="utf-8")


def append_summary(text: str) -> None:
    """Append to the Actions step summary when running in a workflow, else print it."""
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as handle:
            handle.write(text)
    else:
        print(text)


def parse_arguments() -> argparse.Namespace:
    """Read the command line."""
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--kind", choices=sorted(PROJECT_RUBRICS), required=True, help="Which rubric the judge uses.")
    parser.add_argument("--version-file", type=Path, required=True, help="Lua file whose first \"X.Y.Z\" literal is the version.")
    parser.add_argument("--notes", type=Path, required=True, help="Where to write the release notes.")
    parser.add_argument("--result", type=Path, required=True, help="Where to write the KEY=value result.")
    parser.add_argument("--cache", type=Path, help="Verdict cache shared between push attempts of one run.")
    parser.add_argument("--model", default=DEFAULT_MODEL, help="Copilot model for the judge, or auto to let Copilot pick.")
    parser.add_argument("--forced-bump", choices=("auto", "patch", "minor", "major"), default="auto", help="Replace the per-commit verdicts with one bump.")
    parser.add_argument("--workdir", type=Path, default=Path.cwd(), help="Empty directory Copilot runs in, so it loads no repository instructions.")
    parser.add_argument("--since", help="Judge the commits after this vA.B.cc tag instead of the newest one; for previews.")
    parser.add_argument("--prompt-budget", type=int, default=PROMPT_BYTE_BUDGET, help="Most bytes of commits sent in one Copilot prompt.")
    parser.add_argument("--dry-run", action="store_true", help="Judge and write the notes, but leave the version file alone and release nothing.")
    return parser.parse_args()


def main() -> int:
    """Seed the first release, or judge the commits since the last one and work out the next version and its notes."""
    args = parse_arguments()
    model = "" if (args.model or DEFAULT_MODEL) == "auto" else args.model
    previous = args.since or latest_tag()

    if previous is None:
        version = read_file_version(args.version_file)
        args.notes.write_text(f"First tracked release, at version {version}.\n", encoding="utf-8")
        is_seed = "false" if args.dry_run else "true"
        write_result(args.result, {"RELEASE": is_seed, "SEED": is_seed, "VERSION": str(version), "TAG": version.tag})
        append_summary(f"### Version judge\n\nNo release tag yet, so HEAD is tagged {version.tag} as the starting point.\n")
        return 0

    base = parse_tag(previous)
    commits = collect_commits(previous)
    cache = load_cache(args.cache)
    draft = judge_commits(args.kind, model, commits, cache, args.workdir, args.prompt_budget)
    save_cache(args.cache, commits, draft, cache)

    is_forced = args.forced_bump != "auto"
    bump = args.forced_bump if is_forced else release_bump(commits)
    version = base.bump(bump, forced=is_forced)
    is_release = version != base

    notes = ""
    if is_release:
        entries = finish_changelog(args.kind, model, draft, args.workdir)
        notes = build_notes(entries, commits, previous, version, args.forced_bump)

    append_summary(build_summary(commits, previous, version if is_release else None, bump, model or "auto", notes))

    if not is_release:
        write_result(args.result, {"RELEASE": "false", "SEED": "false", "VERSION": str(base), "TAG": previous})
        return 0

    if not args.dry_run:
        write_file_version(args.version_file, version)

    args.notes.write_text(notes, encoding="utf-8")
    write_result(args.result, {
        "RELEASE": "false" if args.dry_run else "true", "SEED": "false", "VERSION": str(version), "TAG": version.tag,
    })
    return 0


if __name__ == "__main__":
    sys.exit(main())
