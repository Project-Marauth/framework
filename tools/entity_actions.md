# Entity actions and recognition

Press use while aiming at a supported entity within 128 units to open the action list. Players who set a hold time in the settings tab hold use instead, behind the shared interaction dial, and the menu opens only if they keep holding use on the same target. Supported targets reserve ordinary use for the menu; dropped items expose **Pick up** through the existing atomic inventory path. Other entities retain normal use.

## Presentation and camera

The menu is a plain list of buttons: DIN Pro at 24 pixels, 22-pixel option icons, 48-pixel rows with 16 pixels between them, grey inactive captions, white selection, and a clipped spherical selection glow. The icon and glow are bundled under `content/materials/marauth/entity_menu/` and drawn through RNDX. The list follows the target's head or entity center and stays within the viewport. There is no identity block, header, card, or leader. One measured flow handles actions, group selection, credit entry, confirmations, and results; long captions wrap and long pages scroll. Submitting an action hides the list immediately and restores the camera; returned results appear as notifications tied to the originating character rather than a waiting page.

By default, player interactions smoothly center the face and reduce FOV by 20% while open. Hold the right mouse button and drag to adjust framing within 12 degrees horizontally and 8 degrees vertically. Releasing the button restores cursor selection; closing the menu eases back to the ordinary view and hands aim back at once. These adjustments do not move the camera origin or change gameplay aim. Item interactions center the item and use an 8% zoom. There is no automatic sideways framing offset.

## Player preferences

Every value above is a default. `gamemode/src/services/entity_menu/sh_options.lua` registers the menu's preferences under the **Interaction Menu** category of the settings tab, as `entityMenu.<key>` options. The menu snapshots them into `panel.preferences` when it opens, so a change applies to the next menu. The exception is the scale, which rebuilds the `marauth.entity_menu.command` face straight away. The `marauth.entity_menu.action` face keeps its fixed size because other screens draw with it.

| Key | Setting | Default |
| --- | --- | --- |
| `holdTime` | Seconds to hold use before the menu opens. Networked, so the server reads it through `marauth.entityMenu:GetHoldTime(client)` | 0 |
| `closeWithUse` | A second use press closes the menu | off |
| `cameraFocus` | Turn the view toward the target. Free look needs it | on |
| `focusPoint` | Face, chest or whole body on people | face |
| `cameraSpeed` | Multiplier on the camera ease, the focus fade and the cursor snap window | 1 |
| `zoomPeople` / `zoomObjects` | Zoom as a percentage of FOV; zero disables it | 20 / 8 |
| `freeLook` | Right-drag look-around on people | on |
| `freeLookSensitivity` | Multiplier on the drag rate | 1 |
| `freeLookRange` | Yaw limit in degrees; pitch reaches two thirds of it | 12 |
| `freeLookInverted` | Flip the vertical drag | off |
| `freeLookRecenter` | Ease back onto the target after releasing the drag | off |
| `position` | Follow the target, below the crosshair, or right of the crosshair | follow |
| `scale` | Rows, icon, glow and text size | 1 |
| `opacity` | Action list opacity | 1 |
| `dim` | World dim behind the menu, in percent | 11 |
| `animations` | Row reveal, slide-in, fades and the hover ease | on |
| `descriptions` | Action description tooltips | on |
| `sounds` | Hover tick and choose click | off |
| `cursorSnap` | Hold the cursor on the first action while the camera settles, until the mouse moves | off |

`marauth_entity_menu_preview player` opens a local action list against a reachable player with representative actions that cannot send gameplay requests. Omit `player` to preview the entity under the crosshair. The old fan, dock, and design-switching commands have been removed.

## Registering an action

Register through `marauth.entityMenu:RegisterAction(id, definition)` from a realm-prefixed addon file. Use a stable namespaced id. Registration replaces the same id during reload.

| Field | Contract |
| --- | --- |
| `Label` | String or server function `(client, target)` returning the label |
| `description` | Optional short explanatory text |
| `order` | Number, default 50; ties sort by id |
| `Supports(client, target)` | Server predicate declaring which entities opt into the menu, independent of permission |
| `CanRun(client, target, input)` | Server authorization predicate; called without input while listing and with input before execution |
| `GetData(client, target)` | Optional server function returning the minimum client input choices |
| `BuildInput(panel, choice)` | Optional client function; collect input and call `panel:Submit(choice.id, input)` |
| `OnRun(client, target, input, context)` | Server execution callback; `context.token` identifies this one-use session |

Two input pages are ready for `BuildInput`. `panel:ShowChoices(choice, body)` lists `choice.data` entries (`{ id, label }`) and submits the picked id. `panel:ShowAmount(choice, options)` asks for a whole number and confirms it before submitting; without `options` it is worded for handing over credits, and `options` rewords and bounds it for anything else: `body`, `placeholder`, `default`, `minimum`, `maximum`, `confirm(amount)` and `confirmLabel`. Market listings use it for **Change price**.

The server checks life, consciousness, range, line of sight, both original characters, expiration, and permission again before execution. An action must validate its own input and ownership. After asynchronous work, recheck captured identities and relevant permissions before publishing effects. Use `marauth.entityMenu:Result(client, title, text, context.token)` so an old completion cannot overwrite a newer menu.

## Character recognition

Nearby player instructor hints use the viewer's perceived world name and follow
the player's physical center. Their caption names the first two currently
authorized actions in menu order, such as introducing yourself, inviting to a
group, transferring credits or inspecting condition. Recognition, concealment and
permission changes refresh the hint while the player remains in reach. Hints do
not grant recognition or bypass the action's execution checks.

The recognition addon supplies `marauth.recognition:Knows(viewer, target)` and `:IsConcealed(target, viewer)`. Introductions teach only the recipient and persist character ids in the recipient's character data. Existing characters start with no acquaintances. Public character projections exclude recognition; owner-only snapshots restore it on load and reload.

Character-facing interfaces use `Player:GetDisplayName(viewer)`. Administrative tools may continue to resolve true identity explicitly. Apparent faction/class identities remain in force. Schemas can implement `IsPlayerIdentityConcealed(target, viewer)` or publish the boolean `identityConcealed` SyncVar. Concealment does not erase recognition, but prevents ordinary introductions and displaying remembered names.

## Credits and condition

`marauth.currency:Transfer(senderCharacter, recipientCharacter, amount, callback)` atomically saves both default-currency balances before publishing them. It accepts positive whole amounts up to 2,147,483,647, rejects overflow, and locks competing currency changes while persistence is pending. Character saves wait for that transaction; deletion is denied until it finishes. The callback receives `(success, playerFacingMessage)`.

Condition inspection discloses only item durability or qualitative player health. Player bands are healthy at 90%+, lightly injured at 60–89%, injured at 30–59%, and badly injured below 30%. Mixed dropped stacks retain individual conditions, including legacy fallback data.

## HL2RP identification

The schema's identification addon issues five-digit numbers from `00001` through `99999` to characters carrying an item marked `isCID`. The prefixed `citizen_ids` table enforces unique numbers and unique character ownership. Table readiness and inventory hydration govern existing-character backfill; reservations coalesce concurrent issuance. Numbers persist across reconnects and are not recycled when a character is deleted.

Presenting identification privately shows the carried card's owner's character name and issued number to the selected Civil Protection officer. It does not grant recognition and remains available while masked. The response is bound to the officer's current character. `citizenID` is excluded from public character snapshots.

Deploy the framework and schema changes together. A fresh session must load the new addons on both realms; client rendering alone does not prove server registration or persistence. Local validation scripts remain outside tracked source.
