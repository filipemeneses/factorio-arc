![Orbital Bot Foundry](https://raw.githubusercontent.com/filipemeneses/factorio-arc/main/art/logo/logo.png)

# Orbital Bot Foundry

**Build combat bots in orbit. Drop them on the planet below. Command them from your ship.**

Your space platform gets a new job: a factory for three combat bots, and the drop bay that sends them down. But you are not the only one with a foundry. Rogue bots of the same kinds land near you, hunt you down and warn you before every volley.

Requires **Space Age**.

## Your bots

| Bot | What it does |
| --- | --- |
| **Skimmer** | Light flying drone, dropped as a wing of 3. Rapid-fire gun with endless bullets. Fragile. |
| **Salvo** | Heavy flying drone with 4 rocket launchers that fire in turn. Shrugs off bullets. When destroyed it falls and explodes on whatever is below. |
| **Warden** | Slow four-legged walker under a heavy armoured shell. Holds ground with a rapid-fire gun. |

They fire on their own, and you move them with the spidertron remote, from the ground or from your platform's remote view of the planet. Idle bots patrol where they landed or were last sent. Remote-click a friendly bot to have Skimmers escort it.

## Your first drop

1. Research **Orbital bot foundry**, then place a **bot assembler**, a **drop bay** and a powered **command uplink** on a space platform.
2. Build a Skimmer wing in the assembler and put it in the drop bay.
3. Park the platform over a planet and open the planet's remote view.
4. Take the **drop designator** from the shortcut bar, pick what to drop in the panel, and drag over a charted spot. A cargo pod lands there about 18 seconds later.

## Platform buildings

They are set into the ship's floor: look down past the edge of the shaft to see the robots at work.

| Building | What it does |
| --- | --- |
| **Bot assembler** (3x3) | Builds Skimmer wings and resupply crates. |
| **Bot foundry** (4x4) | Builds every bot, and is the only one that builds the Salvo and the Warden. |
| **Drop bay** (3x3) | Holds bots and crates for a drop. |
| **Command uplink** (2x2) | While powered, each one allows 3 Skimmers, 1 Salvo and 1 Warden in play. |

Flyers need enough air for their weight, so Salvos can't drop on Aquilo. The Warden walks and needs only gravity.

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

| Technology | Unlocks | Needs, besides the earlier science |
| --- | --- | --- |
| Orbital bot foundry | Bot assembler, drop bay, command uplink, Skimmer wing | Space science |
| Missile drones | Bot foundry, Salvo, resupply crate | Utility science |
| Heavy walkers | Warden | Metallurgic science |

## Known limits

- Not tested in multiplayer.
- Debug commands for admins: `/arc-spawn`, `/arc-rogue`, `/arc-rogue-arrival` and `/arc-orbit-test`. `/arc-status` lists your bots and works for everyone.
