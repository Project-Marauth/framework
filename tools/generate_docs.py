#!/usr/bin/env python3
"""
Generate MkDocs documentation for Marauth from GLuaLS-style Lua doc comments.

Ported from the Parallax docs pipeline, adapted to Marauth conventions:
- GLuaLS ``---@`` annotation dialect (``---@param name type desc``, ``---@return type [name] desc``,
  ``---@realm``, ``---@class`` + ``---@field``) instead of ldoc tags.
- ``marauth.*`` namespace grouping for library pages.
- Marauth metatable set (player, entity, character, inventory, item, tool, recipe).
- SCHEMA hook definitions as a first-class hook category.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import datetime
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple


DEFAULT_SOURCE_DIRS = ("gamemode/src", "gamemode/addons")
DEFAULT_EXCLUDE_DIRS = ("gamemode/src/external",)
DEFAULT_DOCS_DIR = "docs"
DEFAULT_API_SUBDIR = "api"
DEFAULT_LIBRARIES_SUBDIR = "libraries"
DEFAULT_META_SUBDIR = "meta"
DEFAULT_HOOKS_SUBDIR = "hooks"
DEFAULT_MANUALS_SOURCE_DIR = "manuals"
DEFAULT_MANUALS_SUBDIR = "manuals"
DEFAULT_HOME_SOURCE = "home.md"
DEFAULT_MKDOCS_FILE = "mkdocs.yml"
DEFAULT_SITE_NAME = "Project: Marauth | Documentation"
DEFAULT_SITE_DESCRIPTION = "Marauth manuals and generated API reference."
DEFAULT_INDEX_CONTENT = """# Marauth Documentation

Welcome to the Marauth framework documentation site.

- New to the framework? Start with the [Manuals](manuals/README.md): guides from installation through schemas, addons, networking, and persistence.
- Looking up a function? Browse the generated [API Reference](libraries/index.md), [Metatables](meta/index.md), and [Hooks](hooks/index.md).
- Use search (`/`) to quickly jump to any symbol or guide.
"""
DEFAULT_EXTRA_CSS_CONTENT = """:root {
  --md-primary-fg-color: #ff862c;
  --md-primary-fg-color--light: #ffa257;
  --md-primary-fg-color--dark: #c65f10;
  --md-accent-fg-color: #e06464;
}
"""

EM_DASH = "—"

SOURCE_GROUP_LABELS = {
    "src": "Framework",
    "addons": "Addons",
}

FUNCTION_DEF_RE = re.compile(
    r"^\s*(local\s+)?function\s+([A-Za-z_][\w\.:]*)\s*\(([^)]*)\)"
)
ASSIGN_FUNCTION_DEF_RE = re.compile(
    r"^\s*([A-Za-z_][\w\.:]*)\s*=\s*function\s*\(([^)]*)\)"
)
HEADER_RE = re.compile(r"^\s*#\s+(.+)\s*$")

# Doc comments link to sibling sources relative to the Lua tree, which does not survive the move into docs/, so those links are canonicalised to a sentinel at parse time and resolved against the generated pages at write time.
SOURCE_LINK_PREFIX = "marauth-src:"
SOURCE_LUA_LINK_RE = re.compile(r"\[([^\]\n]+)\]\((?!https?://)([^)\s#]+\.lua)\)")
SOURCE_SENTINEL_LINK_RE = re.compile(
    r"\[([^\]\n]+)\]\(" + re.escape(SOURCE_LINK_PREFIX) + r"([^)\s]+)\)"
)

# Filled in by register_source_pages() before any page is written.
SOURCE_PAGE_INDEX: Dict[str, Path] = {}
DOCS_ROOT: Optional[Path] = None

PARAM_TAG_RE = re.compile(r"^@param\s+(\.\.\.|[A-Za-z_]\w*\??)\s+(.*)$")
RETURN_TAG_RE = re.compile(r"^@return\s+(.*)$")
REALM_TAG_RE = re.compile(r"^@realm\s+(server|client|shared)\b")
CLASS_TAG_RE = re.compile(r"^@class\s+([\w\.]+)(?:\s*:\s*([\w\.]+))?\s*$")
FIELD_TAG_RE = re.compile(r"^@field\s+([A-Za-z_]\w*\??)\s+(.*)$")
TYPE_TAG_RE = re.compile(r"^@type\b")
USAGE_TAG_RE = re.compile(r"^@usage\s*(.*)$")

RETURN_NAME_RE = re.compile(r"^[a-z_][A-Za-z0-9_]*$")

GM_HOOK_DEF_RE = re.compile(r"^\s*(?:local\s+)?function\s+GM:([A-Za-z_][\w]*)\s*\(")
MODULE_HOOK_DEF_RE = re.compile(r"^\s*(?:local\s+)?function\s+MODULE:([A-Za-z_][\w]*)\s*\(")
SCHEMA_HOOK_DEF_RE = re.compile(r"^\s*(?:local\s+)?function\s+SCHEMA:([A-Za-z_][\w]*)\s*\(")
HOOK_RUN_RE = re.compile(r'\bhook\.Run\s*\(\s*["\']([^"\']+)["\']')
HOOK_ADD_RE = re.compile(r'\bhook\.Add\s*\(\s*["\']([^"\']+)["\']')

META_TYPES = ("player", "entity", "character", "inventory", "item", "tool", "recipe")
META_TYPE_TITLES = {
    "player": "Player Meta",
    "entity": "Entity Meta",
    "character": "Character Meta",
    "inventory": "Inventory Meta",
    "item": "Item Meta",
    "tool": "Tool Meta",
    "recipe": "Recipe Meta",
}
META_ALIAS_RE = re.compile(
    r"^\s*(?:local\s+)?([A-Za-z_]\w*)\s*=\s*marauth\.(?:(player|character|inventory|item|tool)\.meta|crafting\.meta_recipe)\b"
)
META_FIND_RE = re.compile(
    r"^\s*(?:local\s+)?([A-Za-z_]\w*)\s*=.*FindMetaTable\s*\(\s*[\"'](Player|Entity)[\"']\s*\)"
)
META_REVERSE_ASSIGN_RE = re.compile(
    r"^\s*marauth\.(?:(player|character|inventory|item|tool)\.meta|crafting\.meta_recipe)\s*=\s*([A-Za-z_]\w*)\s*$"
)
DIRECT_META_FUNCTION_RE = re.compile(
    r"^marauth\.(player|character|inventory|item|tool)\.meta[:.]"
)
DIRECT_RECIPE_FUNCTION_RE = re.compile(r"^marauth\.crafting\.meta_recipe[:.]")

PANEL_LOCAL_RE = re.compile(r"^\s*local\s+PANEL\b")

HOOK_KIND_ORDER = ("gm", "module", "schema", "run", "add")
HOOK_KIND_TITLE = {
    "gm": "GM Hook Definitions",
    "module": "MODULE Hook Definitions",
    "schema": "SCHEMA Hook Definitions",
    "run": "hook.Run Calls",
    "add": "hook.Add Registrations",
}
HOOK_DEFINITION_KINDS = ("gm", "module", "schema")
HOOK_DEFINITION_PAGE_TITLES = {
    "gm": "GM Definitions",
    "module": "MODULE Definitions",
    "schema": "SCHEMA Definitions",
}


@dataclass
class ParamDoc:
    name: str
    type_name: str
    description: str


@dataclass
class ReturnDoc:
    type_name: str
    name: str
    description: str


@dataclass
class FieldDoc:
    name: str
    type_name: str
    description: str


@dataclass
class ClassDoc:
    name: str
    parent: Optional[str]
    summary: str
    fields: List[FieldDoc]
    source_path: Path
    line: int


@dataclass
class ParsedComment:
    description: str = ""
    realm: Optional[str] = None
    params: List[ParamDoc] = field(default_factory=list)
    returns: List[ReturnDoc] = field(default_factory=list)
    usage: List[str] = field(default_factory=list)

    @property
    def has_content(self) -> bool:
        return bool(
            self.description
            or self.realm
            or self.params
            or self.returns
            or self.usage
        )


@dataclass
class FunctionDoc:
    name: str
    signature: str
    line: int
    description: str
    realm: Optional[str]
    params: List[ParamDoc]
    returns: List[ReturnDoc]
    usage: List[str]
    meta_type: Optional[str] = None


@dataclass
class FileDoc:
    source_path: Path
    source_group: str
    relative_path: Path
    output_relative: Path
    display_name: Optional[str]
    summary: Optional[str]
    functions: List[FunctionDoc]
    classes: List[ClassDoc] = field(default_factory=list)


@dataclass
class HookOccurrence:
    kind: str
    hook_name: str
    source_path: Path
    line: int


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Generate MkDocs docs for Marauth.")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[1],
        help="Marauth project root.",
    )
    parser.add_argument(
        "--source",
        action="append",
        default=None,
        help=(
            "Source directory to scan (relative to --root unless absolute). "
            "Repeat for multiple paths."
        ),
    )
    parser.add_argument(
        "--exclude",
        action="append",
        default=None,
        help=(
            "Directory to exclude from scanning (relative to --root unless absolute). "
            "Repeat for multiple paths. Defaults to gamemode/src/external."
        ),
    )
    parser.add_argument(
        "--docs-dir",
        default=DEFAULT_DOCS_DIR,
        help="MkDocs docs_dir path (relative to --root unless absolute).",
    )
    parser.add_argument(
        "--api-subdir",
        default=DEFAULT_API_SUBDIR,
        help="API output subdirectory under docs_dir.",
    )
    parser.add_argument(
        "--libraries-subdir",
        default=DEFAULT_LIBRARIES_SUBDIR,
        help="Libraries output subdirectory under docs_dir.",
    )
    parser.add_argument(
        "--meta-subdir",
        default=DEFAULT_META_SUBDIR,
        help="Metatable output subdirectory under docs_dir.",
    )
    parser.add_argument(
        "--hooks-subdir",
        default=DEFAULT_HOOKS_SUBDIR,
        help="Hooks output subdirectory under docs_dir.",
    )
    parser.add_argument(
        "--manuals-source",
        default=DEFAULT_MANUALS_SOURCE_DIR,
        help="Manuals source directory (relative to --root unless absolute).",
    )
    parser.add_argument(
        "--manuals-subdir",
        default=DEFAULT_MANUALS_SUBDIR,
        help="Manuals output subdirectory under docs_dir.",
    )
    parser.add_argument(
        "--home-source",
        default=DEFAULT_HOME_SOURCE,
        help=(
            "Markdown file synced to the docs home page (relative to --root unless absolute). "
            "Falls back to a generated placeholder when missing."
        ),
    )
    parser.add_argument(
        "--mkdocs-file",
        default=DEFAULT_MKDOCS_FILE,
        help="mkdocs config file path (relative to --root unless absolute).",
    )
    parser.add_argument(
        "--site-name",
        default=DEFAULT_SITE_NAME,
        help="site_name value written to mkdocs.yml.",
    )
    parser.add_argument(
        "--site-description",
        default=DEFAULT_SITE_DESCRIPTION,
        help="site_description value written to mkdocs.yml.",
    )
    parser.add_argument(
        "--clean",
        action="store_true",
        help="Remove the generated API directory before writing.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show what would be written without changing files.",
    )
    return parser.parse_args()


def normalize_path(root: Path, path_str: str) -> Path:
    path = Path(path_str)
    if path.is_absolute():
        return path.resolve()
    return (root / path).resolve()


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8-sig")
    except UnicodeDecodeError:
        return path.read_text(encoding="latin-1", errors="replace")


def iter_lua_files(source_dir: Path, exclude_dirs: Sequence[Path]) -> List[Path]:
    results: List[Path] = []
    for lua_file in sorted(source_dir.rglob("*.lua")):
        resolved = lua_file.resolve()
        if any(is_path_under(resolved, excluded) for excluded in exclude_dirs):
            continue
        results.append(lua_file)
    return results


def is_path_under(path: Path, ancestor: Path) -> bool:
    try:
        path.relative_to(ancestor)
        return True
    except ValueError:
        return False


def find_function_definition(line: str) -> Optional[Tuple[str, str]]:
    match = FUNCTION_DEF_RE.match(line)
    if match:
        if match.group(1):  # local function -- skip
            return None
        return match.group(2), match.group(3)

    match = ASSIGN_FUNCTION_DEF_RE.match(line)
    if match:
        return match.group(1), match.group(2)

    return None


def infer_realm_from_filename(file_path: Path) -> Optional[str]:
    lower = file_path.stem.lower()
    if lower.startswith("cl_"):
        return "client"
    if lower.startswith("sv_"):
        return "server"
    if lower.startswith("sh_"):
        return "shared"
    return None


def collect_meta_aliases(lines: Sequence[str]) -> Dict[str, str]:
    """File-scoped alias map: aliases apply to the whole file regardless of declaration order, so trailing assignments like `marauth.crafting.meta_recipe = RECIPE` still tag earlier methods."""
    aliases: Dict[str, str] = {}
    for line in lines:
        alias_match = META_ALIAS_RE.match(line)
        if alias_match:
            aliases[alias_match.group(1)] = alias_match.group(2) or "recipe"
            continue

        find_match = META_FIND_RE.match(line)
        if find_match:
            aliases[find_match.group(1)] = find_match.group(2).lower()
            continue

        reverse_match = META_REVERSE_ASSIGN_RE.match(line)
        if reverse_match:
            aliases[reverse_match.group(2)] = reverse_match.group(1) or "recipe"
    return aliases


def infer_meta_type(function_name: str, aliases: Dict[str, str]) -> Optional[str]:
    direct_match = DIRECT_META_FUNCTION_RE.match(function_name)
    if direct_match:
        return direct_match.group(1)

    if DIRECT_RECIPE_FUNCTION_RE.match(function_name):
        return "recipe"

    if ":" in function_name:
        prefix = function_name.split(":", 1)[0]
    elif "." in function_name:
        prefix = function_name.split(".", 1)[0]
    else:
        return None

    return aliases.get(prefix)


def split_type_and_rest(text: str) -> Tuple[str, str]:
    """Split one GLuaLS type token from the remaining text, tolerating whitespace inside angle brackets, parentheses, and after `:`/`,`/`|` (e.g. `table<string, number>` or `fun(a: number): boolean`)."""
    text = text.strip()
    depth = 0
    index = 0
    length = len(text)
    while index < length:
        char = text[index]
        if char in "<(":
            depth += 1
        elif char in ">)":
            depth = max(depth - 1, 0)
        elif char.isspace() and depth == 0:
            if text[:index].rstrip().endswith((":", ",", "|")):
                index += 1
                continue
            return text[:index], text[index:].strip()
        index += 1
    return text, ""


def normalize_prose(text: str) -> str:
    """Replace em-dashes coming from source comments; generated output must not contain them."""
    return text.replace(EM_DASH, "-")


def collect_doc_lines_above(lines: Sequence[str], index: int) -> List[str]:
    cursor = index - 1

    while cursor >= 0 and lines[cursor].strip() == "":
        cursor -= 1

    if cursor < 0:
        return []

    block: List[str] = []
    while cursor >= 0:
        stripped = lines[cursor].lstrip()
        if stripped.startswith("--") or stripped == "":
            block.append(lines[cursor])
            cursor -= 1
            continue
        break

    block.reverse()
    cleaned: List[str] = []
    has_doc_signal = False
    for raw_line in block:
        stripped = raw_line.lstrip()
        if stripped.startswith("--[[") or stripped.startswith("]]"):
            continue
        if stripped.startswith("---"):
            text = stripped[3:]
            if text.startswith(" "):
                text = text[1:]
            cleaned.append(text.rstrip())
            has_doc_signal = True
            continue
        if stripped.startswith("--"):
            text = stripped[2:]
            if text.startswith(" "):
                text = text[1:]
            cleaned.append(text.rstrip())
            if text.lstrip().startswith("@"):
                has_doc_signal = True
            continue
        cleaned.append("")

    if not has_doc_signal:
        return []

    return [normalize_prose(entry) for entry in cleaned]


def parse_return_tag(rest: str) -> ReturnDoc:
    type_name, remainder = split_type_and_rest(rest)
    type_name = type_name.rstrip(":")

    if remainder.startswith("#"):
        return ReturnDoc(type_name=type_name, name="", description=remainder[1:].strip())

    if remainder:
        first_token, _, tail = remainder.partition(" ")
        if RETURN_NAME_RE.match(first_token):
            return ReturnDoc(type_name=type_name, name=first_token, description=tail.strip())

    return ReturnDoc(type_name=type_name, name="", description=remainder)


def parse_comment_lines(comment_lines: Sequence[str]) -> ParsedComment:
    parsed = ParsedComment()
    description_lines: List[str] = []
    context: Optional[str] = None

    for text in comment_lines:
        raw_line = text.rstrip()
        line = raw_line.strip()

        if not line:
            if context == "usage" and parsed.usage:
                parsed.usage[-1] += "\n"
            elif context == "description":
                description_lines.append("")
            continue

        if line.startswith("@"):
            context = None

            realm_match = REALM_TAG_RE.match(line)
            if realm_match:
                parsed.realm = realm_match.group(1)
                continue

            usage_match = USAGE_TAG_RE.match(line)
            if usage_match:
                parsed.usage.append(usage_match.group(1).rstrip())
                context = "usage"
                continue

            param_match = PARAM_TAG_RE.match(line)
            if param_match:
                name = param_match.group(1).strip()
                type_name, description = split_type_and_rest(param_match.group(2))
                parsed.params.append(
                    ParamDoc(
                        name=name,
                        type_name=type_name.rstrip(":"),
                        description=description.lstrip("-: ").strip(),
                    )
                )
                context = "param"
                continue

            return_match = RETURN_TAG_RE.match(line)
            if return_match:
                parsed.returns.append(parse_return_tag(return_match.group(1)))
                context = "return"
                continue

            # @class / @field / @type blocks are handled by the class pass; other tags are skipped.
            continue

        if context == "usage" and parsed.usage:
            parsed.usage[-1] += ("\n" + raw_line)
            continue

        if context == "param" and parsed.params:
            if parsed.params[-1].description:
                parsed.params[-1].description += " " + line
            else:
                parsed.params[-1].description = line
            continue

        if context == "return" and parsed.returns:
            if parsed.returns[-1].description:
                parsed.returns[-1].description += " " + line
            else:
                parsed.returns[-1].description = line
            continue

        if description_lines and description_lines[-1] != "":
            prev_content = next((l for l in reversed(description_lines) if l != ""), None)
            in_list = _is_list_block_line(line) and prev_content is not None and _is_list_block_line(prev_content)
            if not in_list:
                description_lines.append("")
        description_lines.append(line)
        context = "description"

    parsed.description = "\n".join(description_lines).strip()
    parsed.usage = [entry.strip("\r\n") for entry in parsed.usage if entry.strip()]
    return parsed


def comment_text(line: str) -> Optional[str]:
    """Return the comment payload of a `---` or `--` line, or None for a non-comment line."""
    stripped = line.lstrip()
    if stripped.startswith("---"):
        text = stripped[3:]
    elif stripped.startswith("--"):
        text = stripped[2:]
    else:
        return None
    if text.startswith(" "):
        text = text[1:]
    return normalize_prose(text.rstrip())


def collect_class_docs(lines: Sequence[str], file_path: Path) -> List[ClassDoc]:
    """Collect ---@class marauth.* blocks with their prose summary and ---@field lines."""
    classes: List[ClassDoc] = []

    for index, line in enumerate(lines):
        text = comment_text(line)
        if text is None:
            continue

        class_match = CLASS_TAG_RE.match(text.strip())
        if not class_match:
            continue

        class_name = class_match.group(1)
        if not class_name.startswith("marauth."):
            continue

        parent = class_match.group(2)
        summary_parts: List[str] = []
        fields: List[FieldDoc] = []

        cursor = index + 1
        while cursor < len(lines):
            block_text = comment_text(lines[cursor])
            if block_text is None:
                break

            stripped = block_text.strip()
            field_match = FIELD_TAG_RE.match(stripped)
            if field_match:
                type_name, description = split_type_and_rest(field_match.group(2))
                fields.append(
                    FieldDoc(
                        name=field_match.group(1),
                        type_name=type_name.rstrip(":"),
                        description=description.lstrip("-: ").strip(),
                    )
                )
            elif stripped.startswith("@"):
                pass  # other tags inside a class block are ignored
            elif stripped:
                summary_parts.append(stripped)
            cursor += 1

        # Skip VGUI panel annotations: class blocks that document a local PANEL table.
        code_cursor = cursor
        while code_cursor < len(lines) and lines[code_cursor].strip() == "":
            code_cursor += 1
        if code_cursor < len(lines) and PANEL_LOCAL_RE.match(lines[code_cursor]):
            continue

        classes.append(
            ClassDoc(
                name=class_name,
                parent=parent,
                summary=" ".join(summary_parts).strip(),
                fields=fields,
                source_path=file_path,
                line=index + 1,
            )
        )

    return classes


def parse_file_summary(lines: Sequence[str], first_function_index: int) -> Optional[str]:
    prelude = lines[:first_function_index] if first_function_index > 0 else lines

    for line in prelude:
        stripped = line.lstrip()
        if stripped.startswith("---"):
            text = stripped[3:].strip()
            if text and not text.startswith("@"):
                return normalize_prose(text)

    return None


def sanitize_signature_args(args: str) -> str:
    parts = [part.strip() for part in args.split(",")]
    parts = [part for part in parts if part]
    return ", ".join(parts)


_LIST_LINE_RE = re.compile(r"^\s*[-*+]\s|^\s*\d+[.)]\s")


def _is_list_block_line(line: str) -> bool:
    """True for list markers and indented continuations/sub-items."""
    return bool(_LIST_LINE_RE.match(line)) or (bool(line) and line[0] == " ")


def slugify(value: str) -> str:
    slug = re.sub(r"[^a-zA-Z0-9]+", "-", value).strip("-").lower()
    return slug or "section"


def nav_sort_key(value: str) -> str:
    return value.casefold()


def normalize_nav_path(path: str) -> str:
    return path.replace("\\", "/")


def pretty_nav_label(name: str) -> str:
    text = name.replace("_", " ").replace("-", " ").strip()
    return text.title() if text else name


def source_group_label(group_name: str) -> str:
    return SOURCE_GROUP_LABELS.get(group_name, pretty_nav_label(group_name))


def make_nav_node() -> Dict[str, object]:
    return {"dirs": {}, "pages": []}


def build_api_nav_tree(file_docs: Sequence[FileDoc], api_subdir: str) -> Dict[str, object]:
    root = make_nav_node()
    for file_doc in sorted(file_docs, key=lambda item: nav_sort_key(item.output_relative.as_posix())):
        rel = file_doc.output_relative.relative_to(api_subdir)
        node = root
        for part in rel.parts[:-1]:
            dirs = node["dirs"]
            if part not in dirs:
                dirs[part] = make_nav_node()
            node = dirs[part]

        page_label = rel.stem
        pages = node["pages"]
        pages.append((page_label, normalize_nav_path(file_doc.output_relative.as_posix())))

    return root


def render_api_nav_lines(node: Dict[str, object], indent: int) -> List[str]:
    lines: List[str] = []
    dirs: Dict[str, Dict[str, object]] = node["dirs"]
    pages: List[Tuple[str, str]] = node["pages"]

    for dir_name in sorted(dirs.keys(), key=nav_sort_key):
        lines.append(f'{" " * indent}- {yaml_quote(pretty_nav_label(dir_name))}:')
        lines.extend(render_api_nav_lines(dirs[dir_name], indent + 4))

    for page_label, page_path in sorted(pages, key=lambda item: nav_sort_key(item[0])):
        lines.append(f'{" " * indent}- {yaml_quote(page_label)}: {page_path}')

    return lines


def relative_doc_link(from_doc: Path, to_doc: Path) -> str:
    relative = Path(os.path.relpath(str(to_doc), str(from_doc.parent)))
    return normalize_nav_path(relative.as_posix())


def canonicalize_source_links(content: str, source_path: Path, root: Path) -> str:
    """Rewrite markdown links that point at a .lua file into a root-relative sentinel, resolved once the target page is known."""

    def replace(match: "re.Match[str]") -> str:
        label, target = match.group(1), match.group(2)
        try:
            relative = (source_path.parent / target).resolve().relative_to(root.resolve())
        except ValueError:
            return match.group(0)
        return f"[{label}]({SOURCE_LINK_PREFIX}{relative.as_posix()})"

    return SOURCE_LUA_LINK_RE.sub(replace, content)


def register_source_pages(docs_dir: Path, root: Path, file_docs: Sequence[FileDoc]) -> None:
    """Record which generated page documents each Lua source so write_if_changed can resolve source-link sentinels."""
    global DOCS_ROOT

    DOCS_ROOT = docs_dir
    SOURCE_PAGE_INDEX.clear()
    for file_doc in file_docs:
        try:
            key = file_doc.source_path.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            continue
        SOURCE_PAGE_INDEX[key] = file_doc.output_relative


def resolve_source_links(content: str, output_path: Path) -> str:
    """Turn source-link sentinels into links to the matching generated page, degrading to plain text when that source has no page."""
    if DOCS_ROOT is None:
        return content

    try:
        output_relative = output_path.relative_to(DOCS_ROOT)
    except ValueError:
        return content

    def replace(match: "re.Match[str]") -> str:
        label, source_relative = match.group(1), match.group(2)
        target = SOURCE_PAGE_INDEX.get(source_relative)
        if target is None:
            return label
        return f"[{label}]({relative_doc_link(output_relative, target)})"

    return SOURCE_SENTINEL_LINK_RE.sub(replace, content)


def anchor_for_function(function_doc: FunctionDoc) -> str:
    return slugify(f"{function_doc.name}-{function_doc.line}")


def _library_summary(entries: Sequence[Tuple[FileDoc, FunctionDoc]]) -> Optional[str]:
    for file_doc, _ in entries:
        if file_doc.summary:
            return file_doc.summary
    return None


def _library_realms(entries: Sequence[Tuple[FileDoc, FunctionDoc]]) -> List[str]:
    seen: set[str] = set()
    for _, func_doc in entries:
        if func_doc.realm:
            seen.add(func_doc.realm)
    return sorted(seen)


def _uncovered_file_docs(
    file_docs: Sequence[FileDoc],
    library_index: Dict[str, List[Tuple[FileDoc, FunctionDoc]]],
) -> List[FileDoc]:
    """Return FileDoc objects whose functions don't appear in any marauth.* library or meta page."""
    covered: set[str] = {
        str(fd.source_path.resolve())
        for entries in library_index.values()
        for fd, _ in entries
    }
    seen: set[str] = set()
    result = []
    for fd in file_docs:
        key = str(fd.source_path.resolve())
        if all(fn.meta_type for fn in fd.functions):
            continue

        if key not in covered and key not in seen:
            seen.add(key)
            result.append(fd)
    return result


def extract_marauth_library_name(
    function_name: str,
    known_namespaces: set,
) -> Optional[str]:
    if not function_name.startswith("marauth."):
        return None

    if ":" in function_name:
        return function_name.split(":", 1)[0]

    parts = function_name.split(".")
    if len(parts) < 2:
        return None

    # Dot-only assignment form: prefer the longest known dotted namespace prefix.
    for end in range(len(parts) - 1, 1, -1):
        candidate = ".".join(parts[:end])
        if candidate in known_namespaces:
            return candidate

    return ".".join(parts[:2])


def build_marauth_library_index(
    file_docs: Sequence[FileDoc],
    class_index: Dict[str, ClassDoc],
) -> Dict[str, List[Tuple[FileDoc, FunctionDoc]]]:
    known_namespaces: set = set(class_index.keys())
    for file_doc in file_docs:
        for function_doc in file_doc.functions:
            if function_doc.meta_type:
                continue
            if function_doc.name.startswith("marauth.") and ":" in function_doc.name:
                known_namespaces.add(function_doc.name.split(":", 1)[0])

    index: Dict[str, List[Tuple[FileDoc, FunctionDoc]]] = defaultdict(list)
    for file_doc in file_docs:
        for function_doc in file_doc.functions:
            if function_doc.meta_type:
                continue

            library_name = extract_marauth_library_name(function_doc.name, known_namespaces)
            if library_name:
                index[library_name].append((file_doc, function_doc))

    for library_name, entries in index.items():
        entries.sort(
            key=lambda item: (
                nav_sort_key(item[0].output_relative.as_posix()),
                nav_sort_key(item[1].name),
                item[1].line,
            )
        )

    return dict(sorted(index.items(), key=lambda item: nav_sort_key(item[0])))


def build_class_index(file_docs: Sequence[FileDoc]) -> Dict[str, ClassDoc]:
    """Merge per-file class docs: first non-empty summary wins, fields unioned first-definition-wins."""
    index: Dict[str, ClassDoc] = {}
    for file_doc in file_docs:
        for class_doc in file_doc.classes:
            existing = index.get(class_doc.name)
            if existing is None:
                index[class_doc.name] = ClassDoc(
                    name=class_doc.name,
                    parent=class_doc.parent,
                    summary=class_doc.summary,
                    fields=list(class_doc.fields),
                    source_path=class_doc.source_path,
                    line=class_doc.line,
                )
                continue

            if not existing.summary and class_doc.summary:
                existing.summary = class_doc.summary
            if not existing.parent and class_doc.parent:
                existing.parent = class_doc.parent

            seen_fields = {field_doc.name for field_doc in existing.fields}
            for field_doc in class_doc.fields:
                if field_doc.name not in seen_fields:
                    existing.fields.append(field_doc)
                    seen_fields.add(field_doc.name)

    return index


def build_meta_index(file_docs: Sequence[FileDoc]) -> Dict[str, List[Tuple[FileDoc, FunctionDoc]]]:
    index: Dict[str, List[Tuple[FileDoc, FunctionDoc]]] = defaultdict(list)
    for file_doc in file_docs:
        for function_doc in file_doc.functions:
            if function_doc.meta_type:
                index[function_doc.meta_type].append((file_doc, function_doc))

    for entries in index.values():
        entries.sort(
            key=lambda item: (
                nav_sort_key(item[1].name),
                nav_sort_key(item[0].source_path.as_posix()),
                item[1].line,
            )
        )

    return {meta_type: index[meta_type] for meta_type in META_TYPES if meta_type in index}


def render_return_lines(returns: Sequence[ReturnDoc]) -> List[str]:
    lines: List[str] = []
    for return_doc in returns:
        label = f"`{return_doc.type_name}`"
        if return_doc.name:
            label += f" {return_doc.name}"
        if return_doc.description:
            lines.append(f"- {label}: {return_doc.description}")
        else:
            lines.append(f"- {label}")
    return lines


def render_function_detail(
    function_doc: FunctionDoc,
    source_rel: Optional[str] = None,
) -> List[str]:
    lines: List[str] = []
    lines.append(f'<a id="{anchor_for_function(function_doc)}"></a>')
    lines.append(f"### `{function_doc.signature}`")
    lines.append("")

    if function_doc.description:
        lines.append(function_doc.description)
        lines.append("")

    if function_doc.realm:
        lines.append(f"Realm: `{function_doc.realm}`")
        lines.append("")

    if function_doc.params:
        lines.append("**Parameters**")
        lines.append("")
        lines.append("| Name | Type | Description |")
        lines.append("| --- | --- | --- |")
        for param in function_doc.params:
            lines.append(
                "| `{}` | `{}` | {} |".format(
                    escape_table_cell(param.name),
                    escape_table_cell(param.type_name),
                    escape_table_cell(param.description or "-"),
                )
            )
        lines.append("")

    if function_doc.returns:
        lines.append("**Returns**")
        lines.append("")
        lines.extend(render_return_lines(function_doc.returns))
        lines.append("")

    if function_doc.usage:
        lines.append("**Usage**")
        lines.append("")
        for snippet in function_doc.usage:
            lines.append("```lua")
            lines.append(snippet.rstrip())
            lines.append("```")
            lines.append("")

    if source_rel:
        lines.append(f"Source: `{source_rel}:{function_doc.line}`")
        lines.append("")

    lines.append("---")
    lines.append("")
    return lines


def render_meta_index(
    meta_index: Dict[str, List[Tuple[FileDoc, FunctionDoc]]],
    meta_pages: Dict[str, Path],
    meta_subdir: str,
) -> str:
    index_doc = Path(meta_subdir) / "index.md"
    total_functions = sum(len(entries) for entries in meta_index.values())

    lines: List[str] = []
    lines.append("# Metatables")
    lines.append("")
    lines.append(
        "Aggregated reference pages for documented Marauth metatable extensions. "
        "Methods are grouped by target metatable so extensions defined across multiple source files appear together."
    )
    lines.append("")
    lines.append(f"Metatables: **{len(meta_index)}** &nbsp;&middot;&nbsp; Documented methods: **{total_functions}**")
    lines.append("")
    lines.append("| Metatable | Methods | Realm(s) |")
    lines.append("| --- | --- | --- |")

    for meta_type, entries in meta_index.items():
        page_path = meta_pages[meta_type]
        link = relative_doc_link(index_doc, page_path)
        realms = sorted({fn.realm for _, fn in entries if fn.realm})
        realm_str = ", ".join(f"`{r}`" for r in realms) if realms else ""
        title = META_TYPE_TITLES.get(meta_type, pretty_nav_label(meta_type))
        lines.append(f"| [{title}]({link}) | {len(entries)} | {realm_str} |")

    lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def render_meta_page(
    root: Path,
    meta_type: str,
    entries: Sequence[Tuple[FileDoc, FunctionDoc]],
) -> str:
    title = META_TYPE_TITLES.get(meta_type, pretty_nav_label(meta_type))
    realms = sorted({fn.realm for _, fn in entries if fn.realm})
    realm_str = ", ".join(f"`{r}`" for r in realms)

    lines: List[str] = []
    lines.append(f"# {title}")
    lines.append("")
    lines.append(
        f"All documented `{meta_type}` metatable methods discovered across framework and addon source files."
    )
    lines.append("")
    stats = f"Documented methods: **{len(entries)}**"
    if realm_str:
        stats += f" &nbsp;&middot;&nbsp; Realm: {realm_str}"
    lines.append(stats)
    lines.append("")
    lines.append("## Methods")
    lines.append("")
    for _, function_doc in entries:
        lines.append(f"- [`{function_doc.signature}`](#{anchor_for_function(function_doc)})")
    lines.append("")
    lines.append("---")
    lines.append("")

    for file_doc, function_doc in entries:
        source_rel = file_doc.source_path.relative_to(root).as_posix()
        lines.extend(render_function_detail(function_doc, source_rel))

    return "\n".join(lines).rstrip() + "\n"


def render_libraries_index(
    library_index: Dict[str, List[Tuple[FileDoc, FunctionDoc]]],
    library_pages: Dict[str, Path],
    libraries_subdir: str,
    class_index: Dict[str, ClassDoc],
    uncovered_file_docs: Sequence[FileDoc] = (),
) -> str:
    index_doc = Path(libraries_subdir) / "index.md"
    total_lib_funcs = sum(len(entries) for entries in library_index.values())
    total_other_funcs = sum(len(fd.functions) for fd in uncovered_file_docs)

    lines: List[str] = []
    lines.append("# API Reference")
    lines.append("")
    lines.append(
        "Complete API reference for the Marauth framework. "
        "Each page contains full inline documentation: descriptions, parameters, return values, realm, and usage examples."
    )
    lines.append("")
    lines.append(
        f"Libraries: **{len(library_index)}** &nbsp;&middot;&nbsp; "
        f"Other files: **{len(uncovered_file_docs)}** &nbsp;&middot;&nbsp; "
        f"Documented functions: **{total_lib_funcs + total_other_funcs}**"
    )
    lines.append("")

    lines.append("## Libraries")
    lines.append("")
    lines.append("| Library | Description | Functions | Realm(s) |")
    lines.append("| --- | --- | --- | --- |")

    for library_name, entries in sorted(library_index.items(), key=lambda item: nav_sort_key(item[0])):
        page_path = library_pages[library_name]
        link = relative_doc_link(index_doc, page_path)
        class_doc = class_index.get(library_name)
        summary = (class_doc.summary if class_doc else "") or _library_summary(entries) or ""
        realms = _library_realms(entries)
        realm_str = ", ".join(f"`{r}`" for r in realms) if realms else ""
        lines.append(f"| [`{library_name}`]({link}) | {escape_table_cell(summary)} | {len(entries)} | {realm_str} |")

    lines.append("")

    if uncovered_file_docs:
        grouped: Dict[str, List[FileDoc]] = defaultdict(list)
        for fd in uncovered_file_docs:
            grouped[fd.source_group].append(fd)

        lines.append("## Other Files")
        lines.append("")
        lines.append("| File | Description | Functions | Realm(s) |")
        lines.append("| --- | --- | --- | --- |")

        for group_name in sorted(grouped):
            for fd in sorted(grouped[group_name], key=lambda item: nav_sort_key(item.display_name or item.relative_path.with_suffix("").as_posix())):
                link = relative_doc_link(index_doc, fd.output_relative)
                label = fd.display_name or fd.relative_path.with_suffix("").as_posix()
                summary = fd.summary or ""
                realms = sorted({fn.realm for fn in fd.functions if fn.realm})
                realm_str = ", ".join(f"`{r}`" for r in realms) if realms else ""
                lines.append(f"| [`{label}`]({link}) | {escape_table_cell(summary)} | {len(fd.functions)} | {realm_str} |")

        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def render_library_page(
    root: Path,
    library_name: str,
    entries: Sequence[Tuple[FileDoc, FunctionDoc]],
    class_index: Dict[str, ClassDoc],
) -> str:
    lines: List[str] = []
    lines.append(f"# {library_name}")
    lines.append("")

    class_doc = class_index.get(library_name)
    summary = (class_doc.summary if class_doc else "") or _library_summary(entries)
    if summary:
        lines.append(summary)
        lines.append("")

    if class_doc and class_doc.parent:
        lines.append(f"Extends: `{class_doc.parent}`")
        lines.append("")

    realms = _library_realms(entries)
    realm_str = ", ".join(f"`{r}`" for r in realms)
    stats = f"Documented functions: **{len(entries)}**"
    if realm_str:
        stats += f" &nbsp;&middot;&nbsp; Realm: {realm_str}"
    lines.append(stats)
    lines.append("")

    if class_doc and class_doc.fields:
        lines.append("## Fields")
        lines.append("")
        lines.append("| Field | Type | Description |")
        lines.append("| --- | --- | --- |")
        for field_doc in class_doc.fields:
            lines.append(
                "| `{}` | `{}` | {} |".format(
                    escape_table_cell(field_doc.name),
                    escape_table_cell(field_doc.type_name),
                    escape_table_cell(field_doc.description or "-"),
                )
            )
        lines.append("")

    lines.append("## Functions")
    lines.append("")
    for _, function_doc in entries:
        anchor = anchor_for_function(function_doc)
        lines.append(f"- [`{function_doc.signature}`](#{anchor})")
    lines.append("")

    lines.append("---")
    lines.append("")

    for file_doc, function_doc in entries:
        source_rel = file_doc.source_path.relative_to(root).as_posix()
        lines.extend(render_function_detail(function_doc, source_rel))

    return "\n".join(lines).rstrip() + "\n"


def build_libraries_nav_tree(library_pages: Dict[str, Path]) -> Dict[str, object]:
    root = make_nav_node()
    for library_name, page_path in sorted(library_pages.items(), key=lambda item: nav_sort_key(item[0])):
        parts = library_name.split(".")
        node = root
        for part in parts[:-1]:
            dirs = node["dirs"]
            if part not in dirs:
                dirs[part] = make_nav_node()
            node = dirs[part]

        node["pages"].append((parts[-1], normalize_nav_path(page_path.as_posix())))

    return root


def render_namespace_nav_lines(node: Dict[str, object], indent: int) -> List[str]:
    lines: List[str] = []
    dirs: Dict[str, Dict[str, object]] = node["dirs"]
    pages: List[Tuple[str, str]] = node["pages"]

    for dir_name in sorted(dirs.keys(), key=nav_sort_key):
        lines.append(f'{" " * indent}- {yaml_quote(dir_name)}:')
        lines.extend(render_namespace_nav_lines(dirs[dir_name], indent + 4))

    for page_label, page_path in sorted(pages, key=lambda item: nav_sort_key(item[0])):
        lines.append(f'{" " * indent}- {yaml_quote(page_label)}: {page_path}')

    return lines


def build_libraries_nav_lines(
    library_pages: Dict[str, Path],
    libraries_subdir: str,
    uncovered_file_docs: Sequence[FileDoc] = (),
    api_subdir: str = DEFAULT_API_SUBDIR,
    indent: int = 6,
) -> List[str]:
    if not library_pages and not uncovered_file_docs:
        return []

    lines = [f'{" " * indent}- "Overview": {normalize_nav_path(f"{libraries_subdir}/index.md")}']
    lines.extend(render_namespace_nav_lines(build_libraries_nav_tree(library_pages), indent))

    if uncovered_file_docs:
        api_tree = build_api_nav_tree(uncovered_file_docs, api_subdir)
        lines.extend(render_api_nav_lines(api_tree, indent))

    return lines


def build_meta_nav_lines(meta_pages: Dict[str, Path], meta_subdir: str, indent: int = 6) -> List[str]:
    if not meta_pages:
        return []

    lines = [f'{" " * indent}- "Overview": {normalize_nav_path(f"{meta_subdir}/index.md")}']
    for meta_type in META_TYPES:
        page_path = meta_pages.get(meta_type)
        if not page_path:
            continue

        title = META_TYPE_TITLES.get(meta_type, pretty_nav_label(meta_type))
        lines.append(f'{" " * indent}- {yaml_quote(title)}: {normalize_nav_path(page_path.as_posix())}')

    return lines


def api_entries_without_meta(file_docs: Sequence[FileDoc]) -> List[FileDoc]:
    result: List[FileDoc] = []
    for file_doc in file_docs:
        functions = [function for function in file_doc.functions if not function.meta_type]
        if not functions:
            continue

        result.append(
            FileDoc(
                source_path=file_doc.source_path,
                source_group=file_doc.source_group,
                relative_path=file_doc.relative_path,
                output_relative=file_doc.output_relative,
                display_name=file_doc.display_name,
                summary=file_doc.summary,
                functions=functions,
                classes=file_doc.classes,
            )
        )

    return result


def collect_hook_occurrences(
    source_dirs: Sequence[Path],
    exclude_dirs: Sequence[Path],
) -> List[HookOccurrence]:
    occurrences: List[HookOccurrence] = []
    definition_patterns = (
        ("gm", GM_HOOK_DEF_RE),
        ("module", MODULE_HOOK_DEF_RE),
        ("schema", SCHEMA_HOOK_DEF_RE),
    )
    for source_dir in source_dirs:
        if not source_dir.exists():
            continue

        for lua_file in iter_lua_files(source_dir, exclude_dirs):
            lines = read_text(lua_file).splitlines()
            for line_number, line in enumerate(lines, start=1):
                for kind, pattern in definition_patterns:
                    match = pattern.match(line)
                    if match:
                        occurrences.append(
                            HookOccurrence(
                                kind=kind,
                                hook_name=match.group(1),
                                source_path=lua_file,
                                line=line_number,
                            )
                        )

                for match in HOOK_RUN_RE.finditer(line):
                    occurrences.append(
                        HookOccurrence(
                            kind="run",
                            hook_name=match.group(1),
                            source_path=lua_file,
                            line=line_number,
                        )
                    )

                for match in HOOK_ADD_RE.finditer(line):
                    occurrences.append(
                        HookOccurrence(
                            kind="add",
                            hook_name=match.group(1),
                            source_path=lua_file,
                            line=line_number,
                        )
                    )

    return occurrences


def group_hook_occurrences(
    occurrences: Sequence[HookOccurrence],
) -> Dict[str, Dict[str, List[HookOccurrence]]]:
    grouped: Dict[str, Dict[str, List[HookOccurrence]]] = {
        kind: defaultdict(list) for kind in HOOK_KIND_ORDER
    }
    for occurrence in occurrences:
        grouped[occurrence.kind][occurrence.hook_name].append(occurrence)

    normalized: Dict[str, Dict[str, List[HookOccurrence]]] = {}
    for kind in HOOK_KIND_ORDER:
        by_name = grouped[kind]
        sorted_by_name: Dict[str, List[HookOccurrence]] = {}
        for hook_name in sorted(by_name.keys(), key=nav_sort_key):
            sorted_by_name[hook_name] = sorted(
                by_name[hook_name],
                key=lambda entry: (
                    nav_sort_key(entry.source_path.as_posix()),
                    entry.line,
                ),
            )
        normalized[kind] = sorted_by_name
    return normalized


HOOK_KIND_NOTES = {
    "gm": "Each section includes `hook.Run` callers and `hook.Add` listeners where available.",
    "module": "Each section includes `hook.Run` callers and `hook.Add` listeners where available.",
    "schema": "Each section includes `hook.Run` callers and `hook.Add` listeners where available.",
    "run": "Hooks with a GM, MODULE, or SCHEMA definition are cross-linked to their definition page.",
    "add": "Hooks with a GM, MODULE, or SCHEMA definition are cross-linked to their definition page.",
}


def render_hooks_overview(
    grouped_hooks: Dict[str, Dict[str, List[HookOccurrence]]],
    hooks_subdir: str,
) -> str:
    overview_doc = Path(hooks_subdir) / "index.md"
    lines: List[str] = []
    lines.append("# Hooks")
    lines.append("")
    lines.append(
        "Auto-generated hook tracker from framework and addon Lua files. "
        "The GM, MODULE, and SCHEMA definition pages show each hook's full lifecycle: "
        "where it is defined, where it is fired (`hook.Run`), and where listeners are registered (`hook.Add`)."
    )
    lines.append("")

    total_unique: set[str] = set()
    for kind in HOOK_KIND_ORDER:
        total_unique.update(grouped_hooks[kind].keys())

    total_occurrences = sum(len(items) for kind in HOOK_KIND_ORDER for items in grouped_hooks[kind].values())
    lines.append(f"Unique hook names: **{len(total_unique)}** &nbsp;&middot;&nbsp; Tracked occurrences: **{total_occurrences}**")
    lines.append("")
    lines.append("| Category | Hooks | Occurrences | Notes |")
    lines.append("| --- | --- | --- | --- |")

    for kind in HOOK_KIND_ORDER:
        hook_count = len(grouped_hooks[kind])
        occurrence_count = sum(len(items) for items in grouped_hooks[kind].values())
        target = Path(hooks_subdir) / f"{kind}.md"
        link = relative_doc_link(overview_doc, target)
        note = HOOK_KIND_NOTES[kind]
        lines.append(f"| [{HOOK_KIND_TITLE[kind]}]({link}) | {hook_count} | {occurrence_count} | {note} |")

    lines.append("")
    return "\n".join(lines).rstrip() + "\n"


def render_hook_kind_page(
    root: Path,
    kind: str,
    grouped_by_name: Dict[str, List[HookOccurrence]],
    source_to_api_page: Dict[str, Path],
    hooks_subdir: str,
    all_grouped_hooks: Optional[Dict[str, Dict[str, List[HookOccurrence]]]] = None,
) -> str:
    current_doc = Path(hooks_subdir) / f"{kind}.md"
    lines: List[str] = []
    lines.append(f"# {HOOK_KIND_TITLE[kind]}")
    lines.append("")
    lines.append(f"Unique hook names: **{len(grouped_by_name)}**")
    lines.append(f"Occurrences: **{sum(len(items) for items in grouped_by_name.values())}**")
    lines.append("")

    if not grouped_by_name:
        lines.append("No hooks detected in this category.")
        lines.append("")
        return "\n".join(lines).rstrip() + "\n"

    lines.append("## Hook List")
    lines.append("")
    for hook_name in grouped_by_name:
        lines.append(f"- [`{hook_name}`](#{slugify(hook_name)})")
    lines.append("")
    lines.append("---")
    lines.append("")

    def render_occurrences(items: List[HookOccurrence]) -> List[str]:
        result: List[str] = []
        for item in items:
            source_rel = item.source_path.relative_to(root).as_posix()
            source_key = str(item.source_path.resolve())
            api_target = source_to_api_page.get(source_key)
            if api_target:
                link = relative_doc_link(current_doc, api_target)
                result.append(f"- [`{source_rel}`]({link}) (line {item.line})")
            else:
                result.append(f"- `{source_rel}:{item.line}`")
        return result

    for hook_name, items in grouped_by_name.items():
        lines.append(f'<a id="{slugify(hook_name)}"></a>')
        lines.append(f"## {hook_name}")
        lines.append("")

        if kind in HOOK_DEFINITION_KINDS:
            lines.append("#### Defined at")
            lines.append("")
            lines.extend(render_occurrences(items))
            lines.append("")

            if all_grouped_hooks is not None:
                run_items = all_grouped_hooks["run"].get(hook_name, [])
                if run_items:
                    lines.append("#### Fired by (hook.Run)")
                    lines.append("")
                    lines.extend(render_occurrences(run_items))
                    lines.append("")

                add_items = all_grouped_hooks["add"].get(hook_name, [])
                if add_items:
                    lines.append("#### Listeners (hook.Add)")
                    lines.append("")
                    lines.extend(render_occurrences(add_items))
                    lines.append("")
        else:
            if all_grouped_hooks is not None:
                for def_kind in HOOK_DEFINITION_KINDS:
                    if hook_name in all_grouped_hooks.get(def_kind, {}):
                        anchor = slugify(hook_name)
                        title = HOOK_DEFINITION_PAGE_TITLES[def_kind]
                        lines.append(f"Defined in: [{title}]({def_kind}.md#{anchor})")
                        lines.append("")
                        break

            lines.extend(render_occurrences(items))
            lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def build_hooks_nav_lines(hooks_subdir: str, indent: int = 6) -> List[str]:
    lines = [f'{" " * indent}- "Overview": {normalize_nav_path(f"{hooks_subdir}/index.md")}']
    for kind in HOOK_KIND_ORDER:
        title = HOOK_DEFINITION_PAGE_TITLES.get(kind, HOOK_KIND_TITLE[kind])
        lines.append(f'{" " * indent}- {yaml_quote(title)}: {normalize_nav_path(f"{hooks_subdir}/{kind}.md")}')
    return lines


def remove_stale_generated_markdown(
    section_dir: Path,
    expected_files: set,
    dry_run: bool,
) -> None:
    if not section_dir.exists():
        return

    stale_files = sorted(
        (
            path
            for path in section_dir.rglob("*.md")
            if str(path.resolve()) not in expected_files
        ),
        key=lambda path: path.as_posix().casefold(),
    )

    for stale_file in stale_files:
        if dry_run:
            print(f"[dry-run] Would remove stale generated file: {stale_file}")
            continue

        stale_file.unlink()
        print(f"Removed stale generated file: {stale_file}")

    if not dry_run and section_dir.exists():
        for directory in sorted(
            (path for path in section_dir.rglob("*") if path.is_dir()),
            key=lambda path: len(path.parts),
            reverse=True,
        ):
            try:
                directory.rmdir()
            except OSError:
                pass


def escape_table_cell(value: str) -> str:
    escaped = value.replace("|", "\\|")
    return escaped.replace("\n", "<br>")


def build_file_doc(
    root: Path,
    source_dir: Path,
    api_subdir: str,
    file_path: Path,
) -> Optional[FileDoc]:
    content = canonicalize_source_links(read_text(file_path), file_path, root)
    lines = content.splitlines()

    classes = collect_class_docs(lines, file_path)

    functions: List[FunctionDoc] = []
    first_function_index = len(lines)
    meta_aliases = collect_meta_aliases(lines)

    for index, line in enumerate(lines):
        parsed_def = find_function_definition(line)
        if not parsed_def:
            continue

        if index < first_function_index:
            first_function_index = index

        function_name, raw_args = parsed_def
        doc_lines = collect_doc_lines_above(lines, index)
        if not doc_lines:
            continue

        parsed_comment = parse_comment_lines(doc_lines)
        if not parsed_comment.has_content:
            continue

        args = sanitize_signature_args(raw_args)
        signature = f"{function_name}({args})"
        realm = parsed_comment.realm or infer_realm_from_filename(file_path)
        meta_type = infer_meta_type(function_name, meta_aliases)
        functions.append(
            FunctionDoc(
                name=function_name,
                signature=signature,
                line=index + 1,
                description=parsed_comment.description,
                realm=realm,
                params=parsed_comment.params,
                returns=parsed_comment.returns,
                usage=parsed_comment.usage,
                meta_type=meta_type,
            )
        )

    if not functions and not classes:
        return None

    summary = parse_file_summary(lines, first_function_index)
    display_name = classes[0].name if classes else None
    source_group = source_dir.name
    relative_path = file_path.relative_to(source_dir)
    output_relative = Path(api_subdir) / source_group / relative_path.with_suffix(".md")

    return FileDoc(
        source_path=file_path,
        source_group=source_group,
        relative_path=relative_path,
        output_relative=output_relative,
        display_name=display_name,
        summary=summary,
        functions=functions,
        classes=classes,
    )


def render_file_markdown(file_doc: FileDoc, root: Path) -> str:
    display_name = file_doc.display_name or file_doc.relative_path.with_suffix("").as_posix()
    source_rel = file_doc.source_path.relative_to(root).as_posix()
    functions = sorted(file_doc.functions, key=lambda item: (nav_sort_key(item.name), item.line))

    lines: List[str] = []
    lines.append(f"# {display_name}")
    lines.append("")
    lines.append(f"Source: `{source_rel}`")
    if file_doc.summary:
        lines.append("")
        lines.append(file_doc.summary)

    lines.append("")
    lines.append(f"Documented functions: **{len(functions)}**")
    lines.append("")
    lines.append("## Functions")
    lines.append("")

    for function in functions:
        anchor = anchor_for_function(function)
        lines.append(f"- [`{function.signature}`](#{anchor})")

    lines.append("")
    lines.append("---")
    lines.append("")

    for function in functions:
        lines.extend(render_function_detail(function))

    return "\n".join(lines).rstrip() + "\n"


def render_api_index(
    file_docs: Sequence[FileDoc],
    api_subdir: str,
    libraries_subdir: str,
    meta_subdir: str,
    hooks_subdir: str,
) -> str:
    grouped: Dict[str, List[FileDoc]] = defaultdict(list)
    for file_doc in file_docs:
        grouped[file_doc.source_group].append(file_doc)

    lines: List[str] = []
    lines.append("# Source Reference")
    lines.append("")
    lines.append("File-organized view of all documented Lua source, generated from GLuaLS annotations.")
    lines.append("")
    lines.append("For concept-first browsing, use [Libraries](../{}/index.md).".format(libraries_subdir))
    lines.append("For metatable extensions, use [Metatables](../{}/index.md).".format(meta_subdir))
    lines.append("For hook discovery, use [Hooks](../{}/index.md).".format(hooks_subdir))
    lines.append("")
    lines.append(f"Total documented functions: **{sum(len(file_doc.functions) for file_doc in file_docs)}**")
    lines.append(f"Pages: **{len(file_docs)}**")
    lines.append("")

    for group_name in sorted(grouped):
        lines.append(f"## {source_group_label(group_name)}")
        lines.append("")

        entries = sorted(
            grouped[group_name],
            key=lambda item: nav_sort_key(item.display_name or item.relative_path.with_suffix("").as_posix()),
        )
        for entry in entries:
            link = entry.output_relative.relative_to(api_subdir).as_posix()
            label = entry.display_name or entry.relative_path.with_suffix("").as_posix()
            count = len(entry.functions)
            suffix = "function" if count == 1 else "functions"
            lines.append(f"- [`{label}`]({link}) ({count} documented {suffix})")
        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def extract_markdown_title(path: Path) -> str:
    content = read_text(path)
    for line in content.splitlines():
        match = HEADER_RE.match(line)
        if match:
            return match.group(1).strip()
    return path.stem.replace("_", " ").replace("-", " ").strip().title()


def yaml_quote(value: str) -> str:
    return '"' + value.replace('"', '\\"') + '"'


def build_mkdocs_yaml(
    docs_dir_relative: str,
    site_name: str,
    site_description: str,
    root_pages: Sequence[Tuple[str, str]],
    manuals_nav_lines: Sequence[str],
    libraries_nav_lines: Sequence[str],
    meta_nav_lines: Sequence[str],
    hooks_nav_lines: Sequence[str],
    logo_path: Optional[str] = None,
    favicon_path: Optional[str] = None,
    extra_css_path: Optional[str] = None,
) -> str:
    lines: List[str] = []
    lines.append(f"site_name: {yaml_quote(site_name)}")
    lines.append(f"site_description: {yaml_quote(site_description)}")
    lines.append("site_author: Riggs")
    lines.append("site_url: https://wiki.project-marauth.com/")
    lines.append("repo_url: https://github.com/Project-Marauth/framework")
    lines.append("repo_name: Project-Marauth/framework")
    lines.append(f"copyright: \"&copy; {datetime.now().year}, Riggs\"")
    lines.append(f"docs_dir: {normalize_nav_path(docs_dir_relative)}")
    lines.append("use_directory_urls: true")
    lines.append("theme:")
    lines.append("  name: material")
    lines.append("  language: en")
    if logo_path:
        lines.append(f"  logo: {normalize_nav_path(logo_path)}")
    if favicon_path:
        lines.append(f"  favicon: {normalize_nav_path(favicon_path)}")
    lines.append("  font: false")
    lines.append("  features:")
    lines.append("    - navigation.footer")
    lines.append("    - navigation.instant")
    lines.append("    - navigation.instant.progress")
    lines.append("    - navigation.tracking")
    lines.append("    - navigation.sections")
    lines.append("    - navigation.tabs")
    lines.append("    - navigation.tabs.sticky")
    lines.append("    - navigation.indexes")
    lines.append("    - navigation.top")
    lines.append("    - search.suggest")
    lines.append("    - search.highlight")
    lines.append("    - content.code.copy")
    lines.append("  palette:")
    lines.append("    - scheme: slate")
    lines.append("      primary: deep orange")
    lines.append("      accent: orange")
    lines.append("plugins:")
    lines.append("  - search")
    if extra_css_path:
        lines.append("extra_css:")
        lines.append(f"  - {normalize_nav_path(extra_css_path)}")
    lines.append("markdown_extensions:")
    lines.append("  - admonition")
    lines.append("  - attr_list")
    lines.append("  - def_list")
    lines.append("  - footnotes")
    lines.append("  - tables")
    lines.append("  - fenced_code")
    lines.append("  - pymdownx.details")
    lines.append("  - pymdownx.superfences")
    lines.append("  - pymdownx.inlinehilite")
    lines.append("  - pymdownx.snippets")
    lines.append("  - pymdownx.highlight:")
    lines.append("      anchor_linenums: true")
    lines.append("  - pymdownx.tabbed:")
    lines.append("      alternate_style: true")
    lines.append("  - toc:")
    lines.append("      permalink: true")
    lines.append("nav:")

    for title, page in root_pages:
        lines.append(f"  - {yaml_quote(title)}: {normalize_nav_path(page)}")

    if manuals_nav_lines:
        lines.append("  - Manuals:")
        lines.extend(manuals_nav_lines)

    if libraries_nav_lines:
        lines.append("  - API:")
        lines.extend(libraries_nav_lines)

    if meta_nav_lines:
        lines.append("  - Metatables:")
        lines.extend(meta_nav_lines)

    if hooks_nav_lines:
        lines.append("  - Hooks:")
        lines.extend(hooks_nav_lines)

    return "\n".join(lines).rstrip() + "\n"


def write_if_changed(path: Path, content: str, dry_run: bool, warn_em_dash: bool = True) -> bool:
    content = resolve_source_links(content, path)
    if warn_em_dash and EM_DASH in content:
        print(f"Warning: generated content contains an em-dash: {path}")

    existing = None
    if path.exists():
        existing = read_text(path)
    if existing == content:
        return False
    if dry_run:
        return True
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return True


def ensure_docs_scaffold(docs_dir: Path, dry_run: bool) -> None:
    if not docs_dir.exists():
        if dry_run:
            print(f"[dry-run] Would create directory: {docs_dir}")
        else:
            docs_dir.mkdir(parents=True, exist_ok=True)
            print(f"Created docs directory: {docs_dir}")

    asset_sources = [(Path(__file__).parent / "wiki" / "assets", docs_dir / "assets")]
    for source, destination in asset_sources:
        if dry_run:
            print(f"[dry-run] Would sync wiki assets: {source}")
        else:
            shutil.copytree(source, destination, dirs_exist_ok=True)

    defaults: List[Tuple[Path, str]] = [
        (docs_dir / "index.md", DEFAULT_INDEX_CONTENT),
        (docs_dir / "assets" / "stylesheets" / "extra.css", DEFAULT_EXTRA_CSS_CONTENT),
    ]

    for path, content in defaults:
        if path.exists():
            continue

        if dry_run:
            print(f"[dry-run] Would create file: {path}")
            continue

        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
        print(f"Created file: {path}")


def sync_home_page(home_source: Path, docs_dir: Path, dry_run: bool) -> None:
    """Copy the tracked home-page source over docs/index.md so a clean checkout does not fall back to the placeholder."""
    if not home_source.exists():
        print(f"Skipping home page sync, missing source path: {home_source}")
        return

    output_path = docs_dir / "index.md"
    if write_if_changed(output_path, read_text(home_source), dry_run, warn_em_dash=False):
        status = "[dry-run] Would sync home page" if dry_run else "Synced home page"
        print(f"{status}: {output_path}")


def sync_manuals_to_docs(manuals_source_dir: Path, manuals_docs_dir: Path, dry_run: bool) -> None:
    if not manuals_source_dir.exists():
        print(f"Skipping manuals sync, missing source path: {manuals_source_dir}")
        return

    source_files = sorted(
        manuals_source_dir.rglob("*.md"),
        key=lambda path: path.relative_to(manuals_source_dir).as_posix().casefold(),
    )

    expected_outputs: set = set()
    for source_file in source_files:
        relative = source_file.relative_to(manuals_source_dir)
        output_file = manuals_docs_dir / relative
        expected_outputs.add(str(output_file.resolve()))

        content = read_text(source_file)
        if write_if_changed(output_file, content, dry_run, warn_em_dash=False):
            status = "[dry-run] Would sync manual" if dry_run else "Synced manual"
            print(f"{status}: {output_file}")

    if manuals_docs_dir.exists():
        stale_files = sorted(
            (
                path
                for path in manuals_docs_dir.rglob("*.md")
                if str(path.resolve()) not in expected_outputs
            ),
            key=lambda path: path.as_posix().casefold(),
        )

        for stale_file in stale_files:
            if dry_run:
                print(f"[dry-run] Would remove stale manual: {stale_file}")
                continue

            stale_file.unlink()
            print(f"Removed stale manual: {stale_file}")

    if not dry_run and manuals_docs_dir.exists():
        for directory in sorted(
            (path for path in manuals_docs_dir.rglob("*") if path.is_dir()),
            key=lambda path: len(path.parts),
            reverse=True,
        ):
            try:
                directory.rmdir()
            except OSError:
                pass


def build_manuals_nav_lines(manuals_docs_dir: Path, manuals_subdir: str, indent: int = 6) -> List[str]:
    if not manuals_docs_dir.exists():
        return []

    def file_sort_key(path: Path) -> Tuple[int, str]:
        name = path.name.casefold()
        return (0 if name == "readme.md" else 1, name)

    def render_dir(directory: Path, level_indent: int) -> List[str]:
        lines: List[str] = []

        markdown_files = sorted(
            (path for path in directory.glob("*.md") if path.is_file()),
            key=file_sort_key,
        )
        for markdown_file in markdown_files:
            relative = markdown_file.relative_to(manuals_docs_dir).as_posix()
            nav_path = normalize_nav_path(f"{manuals_subdir}/{relative}")
            title = "Overview" if markdown_file.name.casefold() == "readme.md" else extract_markdown_title(markdown_file)
            lines.append(f'{" " * level_indent}- {yaml_quote(title)}: {nav_path}')

        subdirectories = sorted(
            (path for path in directory.iterdir() if path.is_dir()),
            key=lambda path: path.name.casefold(),
        )
        for subdirectory in subdirectories:
            nested_lines = render_dir(subdirectory, level_indent + 4)
            if not nested_lines:
                continue

            lines.append(f'{" " * level_indent}- {yaml_quote(pretty_nav_label(subdirectory.name))}:')
            lines.extend(nested_lines)

        return lines

    return render_dir(manuals_docs_dir, indent)


def collect_root_pages(docs_dir: Path) -> List[Tuple[str, str]]:
    pages: List[Tuple[str, str]] = []

    index_page = docs_dir / "index.md"
    readme = docs_dir / "README.md"

    if index_page.exists():
        pages.append(("Home", "index.md"))
    elif readme.exists():
        pages.append(("Home", "README.md"))

    root_pages = [
        path
        for path in docs_dir.glob("*.md")
        if path.name not in {"README.md", "index.md"} and path.name.lower() != "index.md"
    ]
    titled_pages = [(extract_markdown_title(path), path.name) for path in root_pages]
    for title, page in sorted(titled_pages, key=lambda item: nav_sort_key(item[0])):
        pages.append((title, page))

    return pages


def main() -> None:
    args = parse_args()

    root = args.root.resolve()
    source_inputs = args.source or list(DEFAULT_SOURCE_DIRS)
    source_dirs = [normalize_path(root, source) for source in source_inputs]
    exclude_inputs = args.exclude or list(DEFAULT_EXCLUDE_DIRS)
    exclude_dirs = [normalize_path(root, exclude) for exclude in exclude_inputs]
    manuals_source_dir = normalize_path(root, args.manuals_source)

    docs_dir = normalize_path(root, args.docs_dir)
    api_dir = docs_dir / args.api_subdir
    libraries_docs_dir = docs_dir / args.libraries_subdir
    meta_docs_dir = docs_dir / args.meta_subdir
    hooks_docs_dir = docs_dir / args.hooks_subdir
    manuals_docs_dir = docs_dir / args.manuals_subdir
    mkdocs_path = normalize_path(root, args.mkdocs_file)

    ensure_docs_scaffold(docs_dir, args.dry_run)
    sync_home_page(normalize_path(root, args.home_source), docs_dir, args.dry_run)
    sync_manuals_to_docs(manuals_source_dir, manuals_docs_dir, args.dry_run)

    for section_dir in (api_dir, libraries_docs_dir, meta_docs_dir, hooks_docs_dir):
        if args.clean and section_dir.exists():
            if args.dry_run:
                print(f"[dry-run] Would remove: {section_dir}")
            else:
                shutil.rmtree(section_dir)
                print(f"Removed: {section_dir}")

    file_docs: List[FileDoc] = []
    scanned_files = 0

    for source_dir in source_dirs:
        if not source_dir.exists():
            print(f"Skipping missing source path: {source_dir}")
            continue

        lua_files = iter_lua_files(source_dir, exclude_dirs)
        scanned_files += len(lua_files)
        for lua_file in lua_files:
            file_doc = build_file_doc(
                root=root,
                source_dir=source_dir,
                api_subdir=args.api_subdir,
                file_path=lua_file,
            )
            if file_doc:
                file_docs.append(file_doc)

    file_docs.sort(key=lambda item: item.output_relative.as_posix())

    class_index = build_class_index(file_docs)
    api_file_docs = api_entries_without_meta(file_docs)

    register_source_pages(docs_dir, root, api_file_docs)

    changed_api_files = 0
    for file_doc in api_file_docs:
        output_path = docs_dir / file_doc.output_relative
        markdown = render_file_markdown(file_doc, root)
        if write_if_changed(output_path, markdown, args.dry_run):
            changed_api_files += 1
            status = "[dry-run] Would write" if args.dry_run else "Wrote"
            print(f"{status}: {output_path.relative_to(root)}")

    source_to_api_page = {
        str(file_doc.source_path.resolve()): file_doc.output_relative for file_doc in api_file_docs
    }

    library_index = build_marauth_library_index(api_file_docs, class_index)
    library_pages: Dict[str, Path] = {}
    changed_library_files = 0
    expected_library_files: set = set()
    for library_name, entries in library_index.items():
        output_relative = Path(args.libraries_subdir).joinpath(*library_name.split(".")).with_suffix(".md")
        library_pages[library_name] = output_relative
        output_path = docs_dir / output_relative
        expected_library_files.add(str(output_path.resolve()))
        content = render_library_page(root, library_name, entries, class_index)
        if write_if_changed(output_path, content, args.dry_run):
            changed_library_files += 1
            status = "[dry-run] Would write" if args.dry_run else "Wrote"
            print(f"{status}: {output_path.relative_to(root)}")

    libraries_index_relative = Path(args.libraries_subdir) / "index.md"
    libraries_index_path = docs_dir / libraries_index_relative
    expected_library_files.add(str(libraries_index_path.resolve()))
    uncovered = _uncovered_file_docs(api_file_docs, library_index)
    libraries_index_content = render_libraries_index(
        library_index, library_pages, args.libraries_subdir, class_index, uncovered
    )
    if write_if_changed(libraries_index_path, libraries_index_content, args.dry_run):
        changed_library_files += 1
        status = "[dry-run] Would write" if args.dry_run else "Wrote"
        print(f"{status}: {libraries_index_path.relative_to(root)}")

    remove_stale_generated_markdown(libraries_docs_dir, expected_library_files, args.dry_run)

    meta_index = build_meta_index(file_docs)
    meta_pages: Dict[str, Path] = {}
    changed_meta_files = 0
    expected_meta_files: set = set()
    for meta_type, entries in meta_index.items():
        output_relative = Path(args.meta_subdir) / f"{meta_type}.md"
        meta_pages[meta_type] = output_relative
        output_path = docs_dir / output_relative
        expected_meta_files.add(str(output_path.resolve()))
        content = render_meta_page(root, meta_type, entries)
        if write_if_changed(output_path, content, args.dry_run):
            changed_meta_files += 1
            status = "[dry-run] Would write" if args.dry_run else "Wrote"
            print(f"{status}: {output_path.relative_to(root)}")

    meta_index_relative = Path(args.meta_subdir) / "index.md"
    meta_index_path = docs_dir / meta_index_relative
    expected_meta_files.add(str(meta_index_path.resolve()))
    meta_index_content = render_meta_index(meta_index, meta_pages, args.meta_subdir)
    if write_if_changed(meta_index_path, meta_index_content, args.dry_run):
        changed_meta_files += 1
        status = "[dry-run] Would write" if args.dry_run else "Wrote"
        print(f"{status}: {meta_index_path.relative_to(root)}")

    remove_stale_generated_markdown(meta_docs_dir, expected_meta_files, args.dry_run)

    hook_occurrences = collect_hook_occurrences(source_dirs, exclude_dirs)
    grouped_hooks = group_hook_occurrences(hook_occurrences)
    changed_hook_files = 0
    expected_hook_files: set = set()

    hooks_index_relative = Path(args.hooks_subdir) / "index.md"
    hooks_index_path = docs_dir / hooks_index_relative
    expected_hook_files.add(str(hooks_index_path.resolve()))
    hooks_index_content = render_hooks_overview(grouped_hooks, args.hooks_subdir)
    if write_if_changed(hooks_index_path, hooks_index_content, args.dry_run):
        changed_hook_files += 1
        status = "[dry-run] Would write" if args.dry_run else "Wrote"
        print(f"{status}: {hooks_index_path.relative_to(root)}")

    for kind in HOOK_KIND_ORDER:
        output_relative = Path(args.hooks_subdir) / f"{kind}.md"
        output_path = docs_dir / output_relative
        expected_hook_files.add(str(output_path.resolve()))
        content = render_hook_kind_page(
            root=root,
            kind=kind,
            grouped_by_name=grouped_hooks[kind],
            source_to_api_page=source_to_api_page,
            hooks_subdir=args.hooks_subdir,
            all_grouped_hooks=grouped_hooks,
        )
        if write_if_changed(output_path, content, args.dry_run):
            changed_hook_files += 1
            status = "[dry-run] Would write" if args.dry_run else "Wrote"
            print(f"{status}: {output_path.relative_to(root)}")

    remove_stale_generated_markdown(hooks_docs_dir, expected_hook_files, args.dry_run)

    api_index_path = api_dir / "index.md"
    api_index_content = render_api_index(
        file_docs=api_file_docs,
        api_subdir=args.api_subdir,
        libraries_subdir=args.libraries_subdir,
        meta_subdir=args.meta_subdir,
        hooks_subdir=args.hooks_subdir,
    )
    if write_if_changed(api_index_path, api_index_content, args.dry_run):
        status = "[dry-run] Would write" if args.dry_run else "Wrote"
        print(f"{status}: {api_index_path.relative_to(root)}")

    root_pages = collect_root_pages(docs_dir)
    manuals_nav_lines = build_manuals_nav_lines(manuals_docs_dir, args.manuals_subdir)
    libraries_nav_lines = build_libraries_nav_lines(library_pages, args.libraries_subdir, uncovered, args.api_subdir)
    meta_nav_lines = build_meta_nav_lines(meta_pages, args.meta_subdir)
    hooks_nav_lines = build_hooks_nav_lines(args.hooks_subdir)
    logo_relative = "assets/images/marauth-logo.png"
    favicon_relative = "assets/images/favicon.png"
    extra_css_relative = "assets/stylesheets/extra.css"

    logo_path = logo_relative if (docs_dir / logo_relative).exists() else None
    favicon_path = favicon_relative if (docs_dir / favicon_relative).exists() else None
    extra_css_path = extra_css_relative if (docs_dir / extra_css_relative).exists() else None

    mkdocs_content = build_mkdocs_yaml(
        docs_dir_relative=args.docs_dir,
        site_name=args.site_name,
        site_description=args.site_description,
        root_pages=root_pages,
        manuals_nav_lines=manuals_nav_lines,
        libraries_nav_lines=libraries_nav_lines,
        meta_nav_lines=meta_nav_lines,
        hooks_nav_lines=hooks_nav_lines,
        logo_path=logo_path,
        favicon_path=favicon_path,
        extra_css_path=extra_css_path,
    )
    if write_if_changed(mkdocs_path, mkdocs_content, args.dry_run):
        status = "[dry-run] Would write" if args.dry_run else "Wrote"
        print(f"{status}: {mkdocs_path.relative_to(root)}")

    print(
        "Done. Scanned {} Lua files, documented {} files, changed {} API pages, {} library pages, {} meta pages, {} hook pages{}.".format(
            scanned_files,
            len(file_docs),
            changed_api_files,
            changed_library_files,
            changed_meta_files,
            changed_hook_files,
            " (dry-run)" if args.dry_run else "",
        )
    )


if __name__ == "__main__":
    main()
