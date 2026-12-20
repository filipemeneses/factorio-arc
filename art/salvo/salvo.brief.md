---
# Read by tools/kit.py: `intake check BRIEF.md` checks the pictures, `blueprint make BRIEF.md`
# measures them. Paths are relative to this file. The model (Rocketeer.blend) and refs/ stay local.
name: salvo
kind: vehicle
game_size: 3.0    # body length (depth) in game units: about 5 characters wide and 4 deep, as asked (a character draws 0.7-0.95 tiles wide)
size: {width: 3.600 m, depth: 2.635 m, height: 2.204 m}
W: 3.600 m
W_is: the whole drone's width, thruster pod to thruster pod (the file's units were arbitrary; 3.6 m chosen)
views:
  front: {image: refs/front.png, px_per_m: 383.14}
  side: {image: refs/side.png, px_per_m: 523.52, from: right}
  top: {image: refs/top.png, px_per_m: 383.14, front_edge: bottom}
extras:
  - {image: refs/game.png, view: game}      # rendered from behind (game=back): kit vehicles face north
  - {image: refs/material.png, view: material}
targets:
  height: 0.61
  depth: 0.73
  body_width: 0.94
  body_bottom: 0.19
  body_top: 0.39
  thruster_across: 0.25
  thruster_bottom: 0.39
  pod_width: 0.31
  pod_bottom: 0.00
  dome_across: 0.25
palette:
  body: {hex: "#5A5A59", metallic: 0.5, roughness: 0.5}
  recess: {hex: "#242323", metallic: 0.5, roughness: 0.5}
  dome: {hex: "#C5C5C4", metallic: 0.5, roughness: 0.5}
mask: ["the pale cowl and its dome: the model's white part (the user's call, 2026-12-19)"]
lights: [{where: "lantern at the front of the body", colour: "white headlight, as on the car"}]
checks:
  - total height about 0.61 W, depth about 0.73 W
  - four thruster pods at the corners, tops level with the top of the build
  - the body is a flat chevron; the model's two forward prongs are left out (the user, 2026-12-19)
  - the rocket pod hangs below the middle on a short mast, clear of the body
  - the lantern is the only lamp
  - the cowl and dome take the player colour; the rest is dark bronze gunmetal, as on the Warden's legs
---

# Brief: Salvo

## What you are making

A remote-controlled combat robot that flies on four jet thrusters and fires missiles. Nobody
rides it: it patrols on its own and attacks enemies it meets. It is about 3.6 m across and 2.2 m tall;
in game about five characters wide and four deep, bigger than a car. At a
glance you see a flat, dark, arrow-shaped body with two prongs pointing forward, a pale dome on
its back, four round jet pods held out on arms at the corners, a lantern at the front and the
rocket launchers hanging underneath on a mast. It should feel light, agile and armed: a hunter,
not a truck.

## Reference pictures

All five are rendered from the model: the front, side and top are straight-on and scaled, so
take shapes and proportions from them. The game-angle picture is taken from behind, as the kit
shows a vehicle facing north.

| Picture | What it shows | Use it for |
|---|---|---|
| `refs/front.png` | Straight-on front | Proportions, silhouette, the front's layout |
| `refs/side.png` | Straight-on side, the front on the left | Length, the profile |
| `refs/top.png` | Straight down, the front at the bottom | The plan: what the game camera sees most |
| `refs/game.png` | From above at 45°, from behind | How it reads at game size |
| `refs/material.png` | A three-quarter view from the front right | Surfaces and colours |

## Proportions

W is the whole drone's width, thruster pod to thruster pod, 3.6 m.

| Measure | Value | How it was measured |
|---|---|---|
| Total height, ground to top | 0.61 W | the model's box |
| Total width | 1.00 W | the model's box |
| Total depth, front to back | 0.73 W | the model's box |
| Body (wing chevron) | 0.94 W wide, 0.69 W deep, 0.19–0.39 W up | blueprint mass-7 |
| Thruster pods | 0.22–0.28 W across, 0.39–0.61 W up | blueprint masses 8–11 |
| Jet centres | ±0.35–0.38 W across, front pair 0.25 W ahead of the centre, rear pair 0.23 W behind | blueprint masses 8–11 |
| Rocket pod | 0.31 W wide, 0.25 W deep, 0–0.08 W up, centre 0.15 W behind the centre | blueprint mass-1 |
| Mast | 0.12–0.17 W wide, 0.08–0.17 W up | blueprint masses 2–3 |
| Dome | about 0.25 W across, its centre 0.1 W behind the centre | top view |
| Prongs | each about 0.12 W wide, 0.08 W apart, from the wing to the front edge | top view |

## Main shapes

- **Seen from above:** a chevron (an arrowhead pointing backwards) with two straight prongs
  running forward from its front edge, the dome in the middle towards the back, and a round
  thruster pod at each corner, the rear pair larger in outline because their arms are longer.
- **Seen from the front:** a wide, flat V. The body is a thin plate with a low ridge in the
  middle; the thruster pods sit above the body's tips on arms angled up and out; the mast and pod
  hang below the middle.
- **Seen from the side:** the body is a long wedge, thin at the front prongs and thicker at the
  back; the pod hangs below the back half; the pods stand above both ends.

The masses, biggest first:
- **Body:** the flat chevron plate with faceted upper panels, 0.94 x 0.69 W, 0.19–0.39 W up.
- **Thruster pods (4):** short barrels, fat at the back and tapering to a ringed intake at the
  front, 0.25 W across, each on a thick arm from the body's corner.
- **Dome:** a low off-white dome with a round hatch ring on top, 0.25 W across.
- **Rocket pod:** a dark box on a short round mast under the body, with a 2 x 2 block of rocket
  tubes on each side.

## Front

Top to bottom: a small raised ridge where the prongs meet the body; the lantern, a small square
lamp, 0.04 W, centred just under the ridge, lighting the way like a car's headlight; the mast; the rocket pod with its
two tube blocks facing forward, one each side.

## Sides, back and top

The top is faceted dark panels with thin seams, the pale dome in the middle and two small
vertical blocks (sensors or vents) beside the rear thruster arms. The back is plainer: the rear
edge of the chevron and the backs of the rear pods.

## Underside and ground contact

Nothing touches the ground: it hovers. The lowest point is the rocket pod; in game it floats
with daylight under the pod.

## Moving parts

The four jets tilt when it steers. The game draws a vehicle from its heading only, with no
steering frames, so the build shows them level; the fans inside may spin. The rocket launchers
are fixed to the body: they aim where it faces.

## Materials

| Surface | Look | Colour | Metallic | Roughness |
|---|---|---|---|---|
| Body, arms and pods | dark gunmetal panels, faint worn edges, thin panel seams | #5A5A59 | 0.5 | 0.5 |
| Recesses, intakes, mast and pod | near black: takes the player colour | #242323 | 0.5 | 0.5 |
| Dome | off-white, slightly scuffed | #C5C5C4 | 0.5 | 0.5 |

Wear: light: lighter worn edges along the panel bevels, no rust.

**The rebuild's finish (the user, 2026-12-19):** the model reads too clean and cartoony in game.
The dark parts follow the Warden's legs (factorio-arc `art/warden/leg_models.py`): bronze-gunmetal
steel `#48433b` for the panels, near-black steel `#23201d` for recesses and pivots, bare steel on
pins and bolts, streaked and dusty wear, sharp chamfers, hinge drums and hydraulic rods.

## Player colour and lights

- **Player colour:** the pale cowl and its dome, the model's white part (the user's call; the model
  itself has no tint).
- **Lights:** the lantern, a white headlight with a cone ahead of it, as on the car.

## Don'ts

- No wheels, legs or skids: it hovers.
- At most a faint glow from the jets, underneath: the model has none.
- Don't make the body thick: it is a thin plate under faceted panels.
- Don't enlarge the dome or the lantern.

## Checks

What a straight-on front render and a game-angle render must show:

- Total height about 0.61 W, depth about 0.73 W.
- Four thruster pods at the corners, their tops the top of the build.
- A flat chevron body; the model's two forward prongs are left out.
- The rocket pod hanging below the middle on a short mast, clear of the body.
- The lantern the only lamp.
- The cowl and dome take the player colour; the rest is dark bronze gunmetal.
