# Security Policy

## Do not report security problems in public

Issues in this repository are public. Do not open a public issue, pull request or comment for an exploit or a vulnerability. Report it privately instead.

## How to report

Open a private ticket on the community platform at https://project-marauth.com/tickets/new. Tickets are seen only by you and staff.

Only report problems that you have confirmed on a test server. Do not test on servers you do not own or run for the community.

## What to include

- The framework version (shown in the console on boot), and the schema and addons you ran.
- The realm and file involved, such as `server/` code or a net message name.
- Steps to reproduce, with the smallest example you can make.
- What an attacker can do with it, and what it would take to exploit.
- A suggested fix, if you have one.

## In-scope examples

Problems of these kinds in the framework are in scope:

- Net message abuse, such as a client triggering actions it should not, or flooding the server.
- Server-side validation gaps, where the server trusts data sent by a client.
- SQL injection through mysqloo or any other database path.
- Privilege escalation, such as a player gaining staff, admin or superadmin powers.
- Lua execution, where a client or player-controlled input runs code on the server or another client.
- Data leaks to clients, such as private character, inventory or server data that is sent to players who should not see it.

## Out of scope

- Problems that need full control of the server host or its files already.
- Issues in third-party addons or schemas that do not come from this repository.
- Denial of service through normal gameplay that does not involve a framework bug.

## Bounty

No bounty is offered.
