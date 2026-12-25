---
title: Documentation
hide:
  - toc
---

<div class="wiki-hero">
<p class="wiki-eyebrow">Project: Marauth / Developer documentation</p>
<h1>Build on<br><span>Marauth.</span></h1>
<p>The framework behind Project: Resilience. Everything you need to build a schema, extend a system, and find your way through the code.</p>
<a class="wiki-button" href="manuals/01-getting-started/">Get started</a>
<a class="wiki-button wiki-button-secondary" href="libraries/">Explore the API</a>
</div>

<div class="wiki-sections">
<a href="manuals/"><span>01 / Learn</span><strong>Manuals</strong><p>From first boot to your own schema. Follow the guides in order.</p></a>
<a href="libraries/"><span>02 / Build</span><strong>API reference</strong><p>Libraries, signatures, and source documentation for the framework.</p></a>
<a href="meta/"><span>03 / Extend</span><strong>Metatables</strong><p>Player, character, inventory, item, and entity extensions.</p></a>
<a href="hooks/"><span>04 / Connect</span><strong>Hooks</strong><p>Find where events are defined, fired, and listened to.</p></a>
</div>

## The framework

**Marauth** is a roleplay framework for Garry's Mod 13, built in-house by Riggs and bloodycop. It follows the same practices as Parallax, our earlier framework, and includes some code from Parallax and other credited open-source projects. It is the foundation of **Project: Resilience**, our Half-Life 2 roleplay server. Marauth is the framework layer only: it provides the systems a roleplay server needs, and leaves the setting, content and rules to the schema built on it.

## What it provides

The framework is a base gamemode your game (a **schema**) derives from. Out of the box it ships:

- **Characters**: multi-character support per player, with creation UI, persistence, and per-character data.
- **Grid inventory**: spatial inventories with stacking, equipment and apparel slots, item definitions, and a normalized give/take API with typed failure codes.
- **Schema separation**: your setting lives in its own gamemode that derives from `marauth`; one database prefix isolates its characters, inventories, and items completely.
- **Addons**: gameplay features packaged as self-contained addon folders with automatic hook attachment, entity registration, and dependency bail-out.
- **Networking**: the engine's own `net` library with one named string per message, a flood guard with per-player limits, and entity sync vars.
- **Persistence**: SQLite by default, MySQL by config, all async, plus JSON helpers for map and config data and a player options system.
- **Roleplay services**: factions, classes, chat, commands, storage, crafting, currency, progression, voice, quizzes, and more, across 50 framework services.
- **A UI toolkit**: shared fonts, palette, and panel primitives, plus a Steam Workshop content gate for schemas that ship custom content.

## Getting started

New to the framework? [Getting Started](manuals/01-getting-started.md) takes you from installation to first boot, and [Creating a Schema](manuals/02-creating-a-schema.md) builds your own game from the blank skeleton schema. This documentation is regenerated from the source with `python tools/generate_docs.py`, so it always matches the code.
