# Orbital Bot Foundry

Build combat bots on a space platform, drop them onto the planet below and command them from orbit. Then watch the sky: rogue bots of the same kinds land near you, hunt you down and warn you before every volley.

Requires **Space Age**.

## Your bots

| Bot | What it is |
| --- | --- |
| Skimmer | Light flying drone, dropped as a wing of 3. Rapid-fire gun with endless bullets. Fragile. |
| Salvo | Heavy flying drone with 4 rocket launchers that fire in turn. Shrugs off bullets. When destroyed it falls and explodes on whatever is below. |
| Warden | Slow four-legged walker with a heavy armoured shell and a rapid-fire gun. |

All three are remote-controlled only: use the spidertron remote, from the ground or from your platform's remote view of the planet. Idle bots patrol where they landed or were last sent. Remote-click a friendly bot to have Skimmers escort it.

## From orbit

- **Bot foundry** (platform only) assembles bots and resupply crates.
- **Drop bay** (platform only) holds them for a drop.
- **Command uplink** (platform only): each powered uplink allows 3 Skimmers, 1 Salvo and 1 Warden in play.
- **Drop designator** (shortcut bar): with the platform parked over a planet, open its remote view, pick what to drop in the panel, and drag over a charted spot. A cargo pod lands it there about 18 seconds later.
- **Drop rules:** flyers need enough air for their weight, so Salvos can't drop on Aquilo. The Warden walks and needs only gravity.

## Salvage and resupply

- A destroyed bot drops a salvage part: a rotor, a guidance core or a leg servo. Send it up by rocket, and the rebuild recipe uses it in place of processing units.
- A **resupply crate** dropped next to a Salvo or Warden refills its guns. Whatever they can't take lands beside them.

## Rogue bots

Rogue Skimmers, Salvos and Wardens, in red, land near players on planets:

- You get a chat message with the landing spot 10 seconds ahead, and a map alert when they land.
- Arrivals grow with enemy evolution: a Skimmer wing, then a Salvo from 0.3, then a Warden from 0.6.
- They patrol where they land and hunt any player character that comes close. When you get away, they search where they last saw you.
- Before every volley they draw a red aim line to their target and play a warning sound. Then they fire for a few seconds and pause.
- A rogue Salvo attacks in waves: one or two rockets from afar, then a push with four more as it flies at you. Hit it and it backs off, then comes back.
- They attack turrets and your bots too, and drop salvage when destroyed.

**Map settings:**

- Rogue arrivals on or off.
- First arrival: 120 minutes of game time.
- Average time between arrivals near each player: 30 minutes.
- Most rogue bots per planet: 12.
- Whether rogues and biters fight: off by default, so they leave each other alone.

## Unlocks

| Technology | Unlocks |
| --- | --- |
| Orbital bot foundry | The three buildings, the drop designator and the Skimmer wing |
| Missile drones | The Salvo and the resupply crate |
| Heavy walkers | The Warden (needs metallurgic science) |

## Known limits

- All buildings and bots have their own art. The buildings are sunk into the platform floor.
- Not tested in multiplayer.
- Debug commands for admins: `/arc-spawn`, `/arc-rogue`, `/arc-rogue-arrival`, `/arc-orbit-test` and `/arc-status`.
