# External hands carrying

The `marauth_hands` weapon exposes `hands:TryPickupEntity(entity)` on the server.
Use it from entity actions or other gameplay code instead of `Player:PickupObject`
when the custom hands should own carrying, dropping and throwing. The player must
already have these hands active. The method returns true only after a validated
physics grip or attachment carry has been created successfully.

```lua
local hands = client:GetActiveWeapon()

if ( IsValid(hands) and hands:GetClass() == "marauth_hands" ) then
    hands:TryPickupEntity(target)
end
```

Requests check life, active character, inventory interaction eligibility, active
weapon ownership, server-traced visibility, reach, movable physics, the held flag,
the normal mass cap, players standing on the object, `CanPickup`, and
`PlayerCanPickup`. No new client message accepts an arbitrary pickup entity.
Frozen objects, NPCs and players remain excluded. Existing direct mouse-button
grabs share the same reach and physics checks.

## Carry profiles

An entity can define `GetHandsCarryProfile(hands, owner)`. An addon can instead
return a profile from `GetHandsCarryProfile(hands, entity, owner)` through the hook
system. A non-nil hook result takes precedence; false opts out of an entity's
profile. Profiles change the rig, never its pickup permissions or mass limit.

```lua
function ENT:GetHandsCarryProfile(hands, owner)
    return {
        localGrip = Vector(0, 0, 32),
        angleOffset = Angle(0, 0, 0),
        bUpright = true,
        distance = 72,
        heightOffset = -12,
        lerpSpeed = 6,
        constraint = "weld",
    }
end
```

| Field | Meaning |
| --- | --- |
| `localGrip` | Entity-local grip position; omitted means the trace hit point |
| `angleOffset` | Desired rigid-grip rotation relative to the carrier's angles |
| `bUpright` | Ignore carrier pitch/roll when constructing the target angle |
| `distance` | Grip distance along aim, clamped to 24–96 units; default is ordinary carry distance |
| `heightOffset` | World vertical offset from the aim point, clamped to -48–48 units |
| `lerpSpeed` | Position/angle easing speed, clamped to 1–20; defaults to existing ragdoll/prop behavior |
| `constraint` | `weld` or `ballsocket`; omitted retains the size-based choice |
| `attachment` | Owner model attachment name; selects a suspended, parented carry instead of a constraint |

An attachment profile uses the existing physical entity, with motion, gravity
and collision suspended while it follows the named hand attachment. It creates
no carry anchor or weld. Ragdolls, already parented entities and entities with
external constraints cannot use this mode. Normal pickup permissions and the
mass limit still apply. Character/model changes and disconnects release it.

Release detaches and positions the original physics object while frozen, clears
stored linear/angular velocity, then restores its collision, gravity and drag
settings before resuming motion. A bounded clearance check lifts shallow floor
penetration before collision resumes. The entity's model and mass stay intact.

Ragdolls always retain their bone-based ballsocket. Profile vectors/angles are
copied when the pickup starts. An upright/angle-offset grip starts from the
entity's current orientation and eases into the requested hold; it does not snap
the target upright at pickup. Collision and mass remain on the original VPhysics
object. Without a profile, ordinary props keep their existing carry rules and
`GetPreferredCarryAngles` support.

## Lifecycle

`GetHandsCarryTransform(hands, entity, owner)` may return a world position and
angle for the carry rig on each server update. Both values must be valid GLua
types, and the position must remain within 128 units of the owner's eyes.
This replaces aim-based easing for authored hand attachments while retaining
the original constrained VPhysics object, collision checks and break distance.
The transform locates the profile's `localGrip`, rather than the entity origin.
Use `attachment` for animation-driven carrying; it avoids forcing live constraints
to follow abrupt skeletal movement. Attached carries skip this transform hook.

Voluntary releases, including the look-up gesture, pass through
`PlayerCanDropEntity(owner, entity, bThrown)`. Returning false defers the drop;
the owning feature must later call `hands:Drop(false)` after revalidation.
Emergency `Reset` paths remain immediate.

`HandsCarryStarted(hands, owner, entity)` fires after the successful carry target
is published. `HandsCarryEnded(hands, owner, entity, bThrown)` fires after it is
cleared. The end event also covers holstering, owner death, broken constraints and
weapon refresh, not just voluntary dropping. Repeated resets do not emit duplicate
end events. Removed targets cannot receive an end event, so consumers should also
use entity removal cleanup and validate the weapon's `GetCarryTarget()`.

Existing `PlayerPickup` and voluntary `PlayerDropEntity` hooks remain available.
Use the hands lifecycle events for a feature which must stop while being carried.
