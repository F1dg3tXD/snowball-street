# Snowball Street — How the Game Was Made

Snowball Street is a top-down 3D snowball survival game made in Godot 4.7.2
(moved to Godot 4.8 in round 13).
The whole game uses only five controls: D-pad, A, B, Start and Select.

This document tells the story of the project:

1. The first test: a one-file HTML game in Meta's Muse AI.
2. The prompt that turned the idea into a Godot 3D build task.
3. The setup: Godot, the project folder and the Godot MCP.
4. The first build: the game from the prompt.
5. The second round: aim camera, maps, menus, options and multiplayer.
6. The third round: opening scene and WebRTC multiplayer from the tutorial playlist.
7. The fourth round: hand throws, hearts, arena maps, game modes and mods.
8. The fifth round: sharing mods, 8 players, multiplayer aim and UI fit.
9. The sixth round: lobby return, mod maps in multiplayer, replays, controller and touch input.
10. The seventh round: "99% Slop" subtitle, opening logo, fixes and itch.io media.
11. The eighth round: no solo replays, mobile slide-to-A and the Tutorial.
12. The ninth round: editor-only debug shapes, ignored itch folder, macOS.
13. The tenth round: new subtitle "Malicious Compliance Covered in Snow".
14. The eleventh round: an indestructible training dummy in the Tutorial.
15. The twelfth round: a custom web loading shell.
16. The thirteenth round: the rigged kid, the animation blend tree and low-end rendering.
17. The fourteenth round: the kid model remake (fused sculpt meshes, new UVs, looping clips).
18. The fifteenth round: the kid rebuilt from clean quad parts with real materials, baked down.
19. The sixteenth round: ragdolls on death.
20. The seventeenth round: roguelike upgrades, co-op Santa Hunt, versus modifier cards, victory ceremony, death replay and modal menus.
21. The eighteenth round: D-pad + A/B input pass, Story Mode with Dialogue Manager, input icons and solo Santa Hunt.
22. The nineteenth round: gated roguelike neighborhood, Mall Cops, save houses, day/night sky and clamped map picker.
23. How the game works today.
24. How to run and test it.
25. Where the parts came from.

---

## 1. The first test: one HTML file in Meta's Muse AI

The first goal was small: find out if the core idea is fun before building a
full 3D game. I opened Meta's Muse AI and gave it one prompt:

```text
Ok, hear me out, make an html game that uses the controls from the NES. Dpad, A/B, Start/Select, it's a game where you have to survive snowball battles across winter battles that are top down, and you have to run down the street. Dpad is to move. A tap is to crouch behind cover, A double tap is to jump, A hold is to run. B tap is to throw a snowball, B double tap is to throw a fast or curved snowball, depending on dpad direction, and B hold is to aim a snowball with the dpad and then letting go throws it.
```

Muse built a single HTML file to test the main gameplay. You open it in a
browser and play at once. The prompt asked for top-down snowball battles down a
street with the NES control set: the D-pad to move, A to crouch / jump / run,
B to throw / double-tap special throw / hold to aim and release, and Start and
Select.

The test was fun to play. That was the answer I needed: the idea worked. The
HTML file was a throwaway test, so it is not part of this Godot project folder.

## 2. From the HTML test to a Godot build prompt

Next I wanted the real game in Godot in 3D. I went back to Muse with:

```text
Ok, about that snowball game, give me a prompt that will allow me to plug it into a claude style agent with a Godot MCP so that the agent can build the whole game from scratch in Godot in 3D.
```

Muse wrote a ready-to-paste build prompt for a Claude-style coding agent that
has Godot MCP tools. I saved it in the project folder as
`snowball-street-godot-prompt.md` and used it as the spec for the build.
The file is no longer in the folder, so the full prompt is kept here:

```text
# Snowball Street — Godot 3D build prompt

Copy everything in the block below into a Claude-style coding agent that has a Godot MCP connected.

Build a complete, playable 3D game in Godot called "Snowball Street" from scratch, using the Godot MCP tools available to you for creating/editing scenes, nodes, scripts, and resources, and for running/testing the project. Do not just describe the game — actually build it, run it, fix errors, and leave me with a working project.

== GAME CONCEPT ==
Top-down 3D snowball-fight survival game. The player is a kid who must run down a snowy suburban street, surviving escalating snowball battles ("winter battles") against other kids who pop out from behind houses, cars, trash bins, and snowbanks. The street scrolls/endlessly generates as the player advances down it. Waves get denser and enemies throw faster the farther the player gets. The player has 5 hearts; game over when they run out. Score = distance traveled + 100 per enemy knocked out.

== CONTROLS (NES controller scheme — implement EXACTLY this) ==
The whole game is controlled with only a D-pad, A, B, Start, and Select. No mouse aiming, no extra buttons.

- D-pad: move in 8 directions.
- A tap: crouch. Crouching next to cover (snowbank, car, bin) makes the player protected from snowballs — show an "IN COVER" indicator when protected. A tap again stands up. Crouching slows movement.
- A double-tap: jump. While airborne, snowballs pass under the player. Include a visible jump arc (character rises, shadow stays on the ground).
- A hold: run (faster movement while held, after a short hold threshold so it doesn't conflict with tap/double-tap).
- B tap: throw a snowball in the direction the player is facing.
- B double-tap: throw a FAST snowball — or a CURVED snowball if Left or Right on the D-pad is held at the moment of the second tap (curves in that direction, arcing around cover).
- B hold: enter aim mode. The player stops moving, a dotted trajectory/aim indicator appears, the D-pad steers the aim direction, and releasing B throws the snowball in the aimed direction.
- Start: start game / pause / resume / restart after game over.
- Select: mute/unmute sound (and/or toggle help overlay).

Input mapping: define InputMap actions for dpad_up/down/left/right, button_a, button_b, start, select. Bind keyboard (Arrows/WASD = D-pad, Z or J = B, X or K = A, Enter = Start, Shift = Select) AND a real gamepad's D-pad + face buttons + start/select, so it works with an actual NES-style controller.

Tap / double-tap / hold detection: implement a small input-state machine with timestamps. Tap = press and release within ~0.25s. Double-tap = second press within ~0.32s of the first tap. Hold = button held longer than ~0.28s. Make sure tap, double-tap, and hold on the same button don't trigger each other incorrectly (e.g. holding A to run must not crouch; the first B tap throws immediately, and a second tap quickly after throws the fast/curved one).

== 3D PRESENTATION ==
- Godot 4.x, 3D scene, camera looking down at the street at a steep angle (top-down with slight tilt so characters and cover read in 3D), following the player smoothly as they run down the street.
- Build everything from primitives and simple materials (no external assets): snow-covered street with lane markings, sidewalks, simple houses with snowy roofs on both sides, trees, parked cars, trash bins, and snowbanks as cover objects. Falling snow particles. Flat, bright, toy-like colors; soft shadows.
- Characters: simple stylized kids built from primitives (capsule/sphere body, head, winter hat, scarf) in distinct coat colors — player in red, enemies in blue/green/purple/orange. Simple procedural animation: bobbing while moving, lean into movement, crouch squash, jump arc with ground shadow, throw arm swing if feasible.
- Snowballs: white spheres with a small particle splat on impact. Curved snowballs visibly arc sideways. Fast snowballs are slightly smaller with a speed trail.
- HUD: hearts, wave number, score. Title screen ("SNOWBALL STREET", controls summary, "PRESS START"), pause overlay, game-over screen with score/KOs and restart prompt.
- Sound: simple synthesized or Godot-generated beeps/splats for throw, hit, jump, crouch, game over. No external audio files required. Select mutes.

== GAMEPLAY SYSTEMS ==
- Endless street generation: spawn cover and enemies ahead of the player, despawn behind. Houses/scenery repeat seamlessly.
- Enemies: strafe/peek near cover, throw snowballs at the player with slight lead prediction, 2+ HP (more in later waves), knocked out with a splat and fall-over/fade.
- Cover: cars and bins are solid (block movement and snowballs); snowbanks block snowballs and can be destroyed after several hits.
- Player damage: 1 heart per snowball hit, brief invulnerability + flashing after a hit, screen shake on hit. Jumping or crouching in cover avoids damage.
- Waves: wave number increases with distance; enemy spawn rate, throw speed, and HP scale up gradually. Keep early game easy and readable.
- Collision: player/enemies/snowballs vs cover and each other, using Godot physics bodies/areas appropriately (CharacterBody3D for player and enemies is fine).

== HOW TO WORK ==
1. First inspect the Godot project (or create one if empty) and tell me the Godot version and project structure you're using.
2. Build in milestones and RUN the game after each one to verify no errors: (a) street + camera + player movement with D-pad; (b) A-button state machine (crouch/jump/run); (c) B-button state machine (throw/fast/curve/aim); (d) enemies + cover + damage; (e) waves, HUD, title/pause/game-over; (f) polish (snow particles, sounds, splats, screen shake).
3. Use the Godot MCP for scene/node/script creation and for running the project and reading errors. Fix every error and warning you introduce; don't leave placeholder TODOs in place of working systems.
4. Keep scripts organized (e.g. player.gd, enemy.gd, snowball.gd, main.gd, hud.gd, input_state_machine or similar) and comment the tap/double-tap/hold logic clearly, since that's the heart of the control scheme.
5. Tune numbers so it feels good: walk/run speeds, throw cooldown (~0.3s tap, ~0.5s special), snowball speeds (normal ~14 m/s, fast ~20, aimed ~18 — adjust to your scale), enemy throw interval starting ~1.9s and decreasing per wave.
6. When done, report: how to run it, the control list, what each milestone verified, and any known limitations. If something in this spec conflicts with what the MCP/Godot version can do, say so plainly and implement the closest working equivalent rather than silently dropping it.

Acceptance test before you call it done: launch the game, press Start, run down the street holding A, crouch behind a snowbank with an A tap and confirm enemy snowballs splat harmlessly, double-tap A to jump over a snowball, tap B to throw, double-tap B with Left held and confirm the snowball curves left around cover, hold B and aim with the D-pad and release to throw, take a hit and lose a heart, pause with Start, and reach game over and restart. All of that must work without errors in the Godot console.
```

## 3. Setup: Godot, the project folder and the Godot MCP

**Engine and folder**

- Godot **4.7.2-stable**, Forward Plus renderer, Jolt Physics, viewport 1280 × 720.
- Godot binary on this PC: `/home/f1dg3t/.apps/Godot/Godot_v4.7.2-stable_linux.x86_64`.
- Project folder: `/home/f1dg3t/source/snowball-street` (no git repository).

**What was in the folder before the build started**

- `project.godot` — almost empty: the project name, config version, the
  `godot_mcp` plugin enabled and the Jolt physics setting.
- `icon.svg`, `snowball-street-godot-prompt.md`, `godot_mcp_addon.zip`.
- `addons/godot_mcp/` — the Godot MCP addon.
- No scenes, no scripts, no input actions.

**Godot MCP**

The Godot MCP connects an AI coding agent to a running Godot editor. The
editor runs the addon `addons/godot_mcp` (version 2026.12.11). The addon opens a
local WebSocket bridge (`ws://localhost:9080`), and the `godot-mcp` server
(version 2026.12.11) passes tool calls from the agent to that bridge. The tool
groups include `scene_edit`, `runtime`, `scripts`, `project`, `physics` and
`inspection`.

The first step in the chat was a read-only check of the connection:

1. Discover the Godot MCP tools.
2. Check the connection to the running Godot editor.
3. Inspect the open scene and its node hierarchy.
4. Read the project settings and input mappings.
5. Find existing scripts and their nodes.

Result: the editor process was running and the server answered, but the bridge
reported **disconnected** (`BRIDGE_DISCONNECTED`). So there was no open scene to
inspect. Reading `project.godot` from disk showed the project had no input map
and no scenes.

**How the build really ran**

During the build the MCP write and run tools never became reachable through the
client, and the bridge stayed disconnected. The build used the closest working
equivalent, as the prompt allows:

- `tools/setup_project.gd` — a small Godot script that writes the eight NES
  InputMap actions (keyboard + gamepad) into `project.godot` and builds
  `main.tscn` (root `Main`, `MainCamera`, `World`, `Actors`, `HUD` with their
  scripts attached). Run it again at any time to restore the defaults.
- Direct source file edits for the scripts.
- The Godot command line for imports, headless test runs and windowed
  screenshot runs.

The `godot_mcp` addon stays in the project and enabled. When the editor bridge
is connected, the MCP tools can inspect and edit the same project.

## 4. First build: the game from the prompt

The agent built the game in six milestones (a) to (f), as the prompt asked:

| Step | What was added |
| :--- | :--- |
| (a) | Endless streamed street (houses, trees, cars, bins, snowbanks), smooth top-down chase camera, 8-way D-pad movement. |
| (b) | A button: tap = crouch (near cover = IN COVER), double-tap = jump arc with ground shadow, hold = run. |
| (c) | B button: tap = normal throw, double-tap = special throw, hold = aim with dotted line + D-pad, release = aimed throw. |
| (d) | Enemies that peek near cover and throw with lead prediction, 2+ HP, knock-out fall/fade; solid cover vs destructible snowbanks; hearts, invulnerability, screen shake. |
| (e) | Waves that scale with distance, HUD, title screen, pause, game over, restart, Select help/mute. |
| (f) | Snow particles, synthesized sounds, splat particles, speed trails, camera shake. |

Key rules built in `scripts/input_state_machine.gd`
(`ButtonDetector`): tap = press and release within 0.25 s; double-tap = second
press within 0.32 s of the first tap; hold = longer than 0.28 s. Each button
reports tap, double-tap, hold start and hold end, so the actions never fire
each other by mistake.

No external art or audio was used in the first build. Every model is built
from Godot primitives (`game_visuals.gd`, `kid_visual.gd`), and every sound is
generated at runtime by a tiny synthesizer (`game_audio.gd`). The one exception
came later: the user's hand-made heart model (section 7).

**How it was checked**

- `tests/acceptance_test.gd` — headless test that drives the real `main.tscn`
  through the InputMap actions and follows the acceptance list in the prompt.
  First build: 233 checks, 0 failed.
- `tests/visual_tour.gd` — windowed run that plays a staged tour and saves
  8 screenshots for a visual check.
- One independent audit. It found two state bugs, which were fixed and covered
  by tests: an aimed throw could be dropped right after a fast throw, and the
  IN COVER badge could hide after pause/resume while protection was still on.

Known limits at that time: the milestone runs were not recorded one by one
(the finished game was checked by the acceptance suite, the screenshot tour and
the audit), no hand play with a physical gamepad, no listening test of the
audio, and the MCP write tools were not reachable (see above).

## 5. Second round: aim camera, maps, menus, options and multiplayer

After the first build I sent a bigger request: rework several parts and add
menus, maps and multiplayer. It was built on top of the first game.

**What changed**

| Request | What was built |
| :--- | :--- |
| Aim mode as a third-person over-the-shoulder camera. While aiming, the D-pad is a look stick with a speed ramp that reaches full speed in about 0.8 s. | `scripts/camera_follow.gd` blends to a shoulder view while solo play holds B (`LOOK_RAMP_TIME = 0.8`, 0.9 → 3.6 rad/s). The D-pad steers the look, and releasing B throws along that aim line. In multiplayer the view stays top-down and the D-pad snaps the aim to 8 directions. |
| Cover objects must not have collision above their model. | `scripts/cover.gd` fits each collider to its built model: the top is the highest visible point, and the footprint stays inside the model. |
| Snowballs need outlines to be more visible. | Every snowball has a dark inverted-hull outline (blue for the player, red for enemies, purple for homing) plus a soft ground shadow. |
| Double-tap becomes a homing snowball with a cooldown and a UI. | B double-tap throws a homing snowball that steers to the nearest target. Cooldown 6 s (`HOMING_COOLDOWN`). A round `HomingGauge` in the HUD shows "HOMING SHOT" with "READY — double-tap B" or "NOT READY  x.xs". This replaced the fast/curved double-tap from the first build. |
| Dynamic main menu; the template's `BackgroundTextureRect` is replaced by a 3D scene with an AI-vs-AI snowball fight. | `scenes/menus/main_menu.tscn` + `scripts/menus/snowball_main_menu.gd`, built on Maaack's `main_menu_with_animations` scene. `MenuBackdrop` adds a `SubViewport` with its own 3D world running `scripts/menu_battle.gd`: two teams of three AI kids throw snowballs at each other forever behind the buttons. Buttons: Play Solo, Multiplayer, Options, Credits, Exit. |
| A custom loading screen. | `scenes/loading_screen.tscn` + `scripts/loading_screen.gd` + `scripts/loading_art.gd`. `Game.goto_scene()` loads the target scene on a thread (at least 1.0 s) and shows a drawn snow scene: rolling snowball, progress bar, tips and the name of what is loading. |
| Multiple different maps. | `scripts/game_maps.gd` registers three endless maps, each with its own sky, palette, scenery and cover mix: **Snowball Street** (suburban street), **Frozen Park** (pine trails, frozen pond) and **Festival Plaza** (winter market, gifts). `scripts/menus/map_picker.gd` (+ `scenes/menus/map_picker.tscn`) is the solo map picker overlay in the main menu. |
| An options menu for input mapping, audio and video. | Maaack's options windows (`menuExamples/scenes/menus/options_menu/`, `menuExamples/scenes/windows/main_menu_options_window.tscn` and `pause_menu_options_window.tscn`). They open from the main menu's Options button and from the pause menu's Options button, and save through `PlayerConfig`. `override.cfg` remaps `ui_accept` (Enter, numpad Enter, Space, gamepad A) and `ui_cancel` (Esc, gamepad Start) so menus follow the NES-style controls. |
| Start opens the pause menu. | `scripts/pause_menu.gd`: Resume, Restart, Options, Main Menu / Leave Match, Quit Game. Solo pauses the game tree. In multiplayer the match keeps running, Restart is hidden and Main Menu becomes Leave Match. |
| Select opens the scoreboard in multiplayer. | `scripts/hud.gd`: scoreboard with PLAYER, KOs, DOWNS, HEARTS, DISTANCE, SCORE, sorted by score. In solo, Select keeps its help/mute job. |
| Multiplayer mode, top-down, usernames in the multiplayer menu. | `scripts/net/network_manager.gd` (autoload `Net`), `scripts/menus/multiplayer_menu.gd` + `scenes/menus/multiplayer_menu.tscn`, `scripts/match_sync.gd`, `scripts/remote_player.gd`. A lobby with usernames, host map choice, Start Match, up to 6 players, host = authority. This first version used ENet (IP + port). It was replaced with WebRTC in the third round (section 6). |

**New project pieces from the user**

- Maaack's Menus Template 1.8.1 (`addons/maaacks_menus_template`), plus
  `clean_copy_examples` and `plugin_updater` (0.5.1). `menuExamples/` holds the
  template examples and resources (theme `lab.tres`, options/credits windows,
  opening scene, Kenney input prompt images).
- The template main menu to build on:
  `res://menuExamples/scenes/menus/main_menu/main_menu_with_animations.tscn`.
  The game's own menu is `scenes/menus/main_menu.tscn`, with
  `scripts/menus/snowball_main_menu.gd`.
- Gamepad/keyboard prompt images: `res://menuExamples/assets/kenney_input-prompts/`.

**How it was checked**

- The headless acceptance test grew to cover the new camera, cover fit,
  outlines, homing gauge, menus, loading screen, maps, options, scoreboard and
  pause menu (302 checks at the end of that round; see the note below).
- A new two-process multiplayer test: `tests/mp_test.gd` + `tests/mp_test.tscn`
  and the launcher `tests/run_mp_test.sh`. It starts a host process, a client
  process (windowed with screenshots when a shots folder is given) and a late
  joiner. It checks lobby, map change, match sync, a real snowball hit and KO
  score, respawn, scoreboard, pause and host-leave handling.
- Another independent audit. Fixes from it: reject late joins during a match,
  ignore roster updates during a match, prefer "connection lost" over "lobby
  closed" on a host disconnect, block Select behind the pause menu, and handle
  Start as an input event.

That session reached its time limit with 3 failing checks: a new keyboard test
showed that Enter on the focused Options button in the pause menu closed the
pause menu instead of opening the options window. This was fixed in the third
round (see below).

## 6. Third round: opening scene and WebRTC multiplayer

Two more requests:

1. Use `res://menuExamples/scenes/opening/opening.tscn` as the main scene and
   let it link to `res://scenes/menus/main_menu.tscn` for a smoother intro.
2. Redo the networking with the WebRTC plugin and follow the configuration from
   a YouTube tutorial playlist:
   <https://www.youtube.com/playlist?list=PLeOVwx6Nzn1Dzy0pA4Lx_ZasICrwwlyik>

**Opening scene**

- `menuExamples/scenes/opening/opening.tscn` (Maaack's `Opening` node) first
  showed two logos: the Godot logo and `res://godot-webrtc-logo.png`. Since
  round 7 it shows three logos: the Godot logo, then the WebRTC logo, then
  the F1dg3t logo (`res://F1dg3t.png`) (section 10). Its
  `next_scene_path` is `res://scenes/menus/main_menu.tscn`.
- `project.godot` now sets `application/run/main_scene` to the opening scene.
  `tools/setup_project.gd` and `tools/compile_check.gd` match.
- Timing from the template: 0.5 s start delay, 0.2 s fade in/out, 1.6 s per
  logo, 0.5 s end delay — about 5 s for two logos, about 7.0 s for the three
  logos now. Space or Enter skips to the next logo; Esc skips straight to the
  main menu.
- After the intro, the game changes to `scenes/menus/main_menu.tscn` as before.

**The tutorial playlist and its configuration**

The playlist is AndrooDev's **"Godot Multiplayer Friendslop Co-Op Tutorial
Series"** (3 videos):

1. Part 1 — Server & Client Basics.
2. Part 2 — Peer to Peer with WebRTC (`Tube` plugin, tracker server, session ID).
3. Part 3 — Animations and Attacks (fork used for reference:
   `github.com/F1dg3tXD/AndrooDev-Friendslop-Co-Op-Tutorial-Part-3`).

What was taken from the tutorial, and the values used here:

| Tutorial configuration | Snowball Street |
| :--- | :--- |
| `Tube` addon (`godot-tube/tube`) in `addons/tube`, plugin enabled. | Copied to `addons/tube`, enabled in `[editor_plugins]` in `project.godot`. |
| `webrtc_native` GDExtension for WebRTC peer connections outside the browser. | `addons/webrtc_native/` (already added to the project by the user; Linux, macOS, Windows, Android and iOS libraries). |
| One `TubeClient` under `/root`, added with `add_child.call_deferred`. | `Net` (autoload) creates `TubeClient`, sets its context, and adds it to `/root` deferred. Tube's MultiplayerAPI becomes the tree's multiplayer API, so normal `@rpc` / `rpc()` / `rpc_id()` calls use WebRTC. |
| `TubeContext` resource: 15-character `app_id`. | `scripts/net/tube_context.tres`, `app_id = "SnowballStr2026"` (own id, not the tutorial demo id). |
| `session_id_characters_set = "ABCDEFGHIJKLMNPQRSTUVWXYZ123456789"`. | Same set. No `0`, `O` or similar look-alike characters. Session IDs are 5 characters. |
| Tracker: `wss://tracker.androodev.com`. | Same tracker. |
| STUN: `stun:stun.l.google.com:19302`, `stun:stun.cloudflare.com:3478`. | Same two STUN servers. |
| Optional TURN relay from `https://api.androodev.com/turn_complete`. | "Use relay (TURN) for strict networks" switch in the Create Session card (`Net.set_turn_enabled`, `Net.turn_ready`). |
| Host: `create_session()`, share the session ID. Client: `join_session(id)`, text upper-cased as typed; Join button disabled while the field is empty. | Same flow. The lobby shows the session ID with a Copy button, and the host's ID is copied to the clipboard when the lobby opens. |
| Client tells the host its name after `connected_to_server` (`register_player` RPC). | Same. The host keeps the roster and sends it to every client. |

**New networking code (`scripts/net/network_manager.gd`, autoload `Net`)**

- `host_game(username)` → `tube_client.create_session()`. The lobby opens when
  Tube emits `session_created`. `session_id` is the 5-character ID.
- `join_game(session_id, username)` → validates the ID (empty, 5 characters,
  characters from the set, WebRTC available) and calls
  `tube_client.join_session(id)`. The lobby opens on the host's first
  `receive_roster` RPC.
- `leave_game()` → `tube_client.leave_session()` and a clean local reset.
- Host is peer `1`. Client peer IDs come from WebRTC.
- Lobby RPCs: `register_player`, `rejected`, `receive_roster`, `receive_map`,
  `client_start_match`, `peer_left_notice`, `client_match_ready`,
  `all_ready_rpc`.
- Failure handling: `error_raised`, `session_left`, `peer_disconnected`,
  `connection_failed`, `server_disconnected`, plus a 10 s host timeout and a
  25 s join timeout.
- Signals kept from the ENet version: `roster_changed`, `lobby_joined`,
  `join_failed(reason)`, `lobby_left`, `match_started(map_id, by_host)`,
  `connection_lost(reason)`, `peer_left`, `peer_joined`, `all_players_ready`.
- Late join during a match is refused with "That game is already in a match."
- All ENet, IP address and port code is gone. `scripts/match_sync.gd` still
  relays match messages through the host: 20 Hz player state (position, pose,
  hearts, score, KOs), throws, and hits; the host applies each message, relays
  it to the other clients and emits the matching signal.

**Multiplayer menu changes (`scripts/menus/multiplayer_menu.gd`)**

- "CREATE A SESSION" card: name, relay switch, **Create Session** button.
- "JOIN A SESSION" card: **Session ID** field (5 characters, upper-cased as
  typed, hint `ABCDE`), **Join Session** button.
- Lobby: `SESSION ID` label with the 5 characters, **Copy** button, map row
  with Prev/Next Map (host only), roster with `(Host)` and `YOU` marks,
  Leave Lobby, Start Match (host only, enabled with 2+ players) or the waiting
  note.
- While a request runs, focus moves to Back to Menu so B / Esc still work.

**The pause menu Enter fix**

Godot's buttons handle `ui_accept` (Enter, Space, pad A) themselves, but they
do not mark the event as handled. So `Main._unhandled_input` also saw Enter and
closed the pause menu before the focused button could act. The fix:

- `Main._unhandled_input` now ignores `start` while `pause_menu.is_open()`.
- The pause menu's focused buttons get Enter, Space and pad A directly.
- `PauseMenu._unhandled_input` closes the menu on keyboard Esc or gamepad
  Start, and does nothing while the options window is open.
- The options window closes itself on Esc / gamepad Start first.

Now Enter on Options opens the options window, Esc closes only the window, and
a second Esc (or gamepad Start) closes the pause menu.

**How it was checked**

- Script compile check: 28 scripts + 6 scenes, 0 failed.
- Headless acceptance test: 343 checks, 0 failed. New checks cover the opening
  scene, the Tube setup, the TURN fetch, the new lobby UI, and the keyboard
  pause-menu path.
- Two-process WebRTC test (`tests/run_mp_test.sh`): host, client and late
  joiner all pass. The host writes its session ID to a temp file; the client
  and the late joiner read it instead of a port number.
- Windowed visual tour: 47 checks, 0 failed, 17 screenshots (opening logos,
  main menu, map picker, new multiplayer setup and lobby, solo maps, aim views,
  pause and options). I looked at the new screenshots.
- The independent audit of this round found stale "over ENet" tooltip text,
  dead failure-state fields and duplicated error strings. Fixes: the tooltip
  and comment now say WebRTC, one `_fail_pending()` helper with shared message
  constants, `_last_error` and the empty `_on_peer_connected` handler were
  removed, the Tube session is closed after Tube's own error handling ends, and
  focus moves to Back while a session request runs. A failed acceptance check
  also showed that the join-field handler must work when called directly; that
  was fixed too.

The final results table is in section 18.

Not checked by a person: a game between two different computers or networks
(the test used two processes on this PC through the public tracker), the
"tracker down" path and a real relay (TURN) connection.

## 7. Fourth round: hand throws, hearts, arena maps, game modes and mods

The next request changed gameplay and content across the whole game:

1. Snowballs must leave the kid's actual hand (players and enemies) instead of
   a fixed point above the feet, which let throws fly over cover.
2. Rival kids in solo play must drop health hearts. The heart uses
   `res://ent/heart.tscn`, the only 3D model the user made by hand.
3. Aiming must allow up and down, with an arc that can lob over cover. Holding
   B alone is look only. Holding B + A strafes left and right while aiming up
   and down.
4. Multiplayer maps must be finite free-area arena scenes (neighborhood style),
   not an endless street. Every map must be a real `.tscn` scene stored in
   `maps/`.
5. Implement the modes listed in `mods/ModHelp.txt`: `infinite, arena, koth,
   ctf, tdm, ffa`. A mod map (a folder in `mods/` with a scene and `map.gd`)
   must be usable for several modes by placing key-point entities from `ent/`
   (Area3D nodes). The Godot editor is the map editor.
6. Update this document and state the goal behind it all.

**The goal behind the project, and where it fell short**

My only goal was to avoid providing anything human-made. I wanted the game
built by AI without any hand-made art, sound or other content from me. I could
not do that. To get health hearts in the game I made one 3D model myself in
Blender, the heart in `ent/`: `ent/Heart.blend`, `ent/Heart.blend1`,
`ent/Heart.glb`, and the scene and script built on it, `ent/heart.tscn` and
`ent/heart.gd`. That heart is the only human-made 3D model in the project.
Every other 3D model, texture and sound is generated by code, and all game code
was written by the AI in this chat. The project also contains third-party
assets I added (section 19) and text I wrote: `mods/ModHelp.txt`, the two
prompts kept in sections 1 and 2, and the request messages for each round.

### Snowballs leave the kid's hand

- `Player.hand_position()` returns the position of the snowball mesh held in
  the kid's throw hand (`_held_ball`). The `throw_requested` signal now carries
  that point as the throw origin, and `Main` spawns the snowball there.
- The hand sits at about 0.39 m when the arm hangs, and about 0.8 m in the aim
  pose. The old fixed launch point was 0.92 m above the feet. Low throws now
  splat on cover in front of the kid instead of passing over it.
- Rival kids do the same in `scripts/enemy.gd`: `_throw_at_player()` reads the
  rival kid's held snowball node and sends it as the throw origin.
- `Main._on_enemy_throw` turns every enemy throw into a gravity lob from that
  hand: flight time `clamp(flat distance / speed, 0.55, 1.15)` s, landing at
  y = 0.95 m on the aim point. Lobs arc over cover and come down on the kid.
- Snowball modes: `NORMAL` and `HOMING` fly flat, `AIMED` and lobs fly under
  gravity (`Snowball.GRAVITY = 9.8`, stored in `arc_gravity` because `Area3D`
  already has a `gravity` property). A ball splats on the ground at
  y <= `Snowball.GROUND_Y = 0.06`.
- Hit tests use a horizontal radius plus a vertical body range, so a lob that
  comes down from above can hit a standing kid, while a jumping kid or one
  under cover is still safe (same rules as before).
- The snowball's ground shadow is a top-level disc that follows the ball's x/z
  at snow level (y = 0.035), so hand-height throws, lobs and arcs no longer
  push the shadow off the ground.
- Multiplayer homing balls pick their target the same way on every peer: the
  nearest kid to the throw that is not the thrower (the local kid counts as a
  target when the throw comes from another peer).

### Aim pitch, B-only look, B + A strafe

- Solo (over-the-shoulder view, hold B): left/right turns the look with the
  speed ramp as before, and up/down tilts the aim pitch between -0.45 rad
  (about 26 degrees down) and +1.05 rad (about 60 degrees up). The kid does not
  move: B alone is look only.
- Holding A while B is held switches to strafe mode:
  - D-pad left/right moves the kid sideways at 4.2 m/s along the aim line
    (`Player.AIM_STRAFE_SPEED`). The look yaw stays fixed.
  - D-pad up/down still tilts the aim pitch.
  - A does not crouch, run or jump while aiming.
  - Releasing A leaves strafe mode with B still held.
- Releasing B throws an aimed snowball along the 3D aim direction (pitch
  included): speed 18 m/s (`Player.AIMED_THROW_SPEED`), life 3.4 s, gravity
  9.8 m/s^2. A ball thrown with a raised aim clears cover in front of the kid
  and drops onto a rival kid behind it.
- The dotted aim line in front of the kid follows the real aimed flight, so
  tilting up shows the arc rising higher.
- Multiplayer (top-down view, hold B): left/right turns the kid at 2.4 rad/s,
  up/down tilts the same pitch range at 1.2 rad/s, and A + left/right strafes
  without turning. Aimed throws in multiplayer use the same 3D direction and
  arc.

### Health hearts

- Solo only (Infinite Run and Arena Survival). Each knocked-out rival kid can
  drop a heart: 45% chance per KO (`HEART_DROP_CHANCE`), and always on the
  third KO in a row without a drop (`HEART_DROP_EVERY = 3`).
- The heart is the scene `res://ent/heart.tscn` with the `HeartPickup` script
  (`ent/heart.gd`). `Main._spawn_heart` places it where the rival kid fell.
- Heart pickup: moving within reach (0.95 m plus the kid radius) collects it
  when the kid has fewer than 5 hearts, and it restores 1 heart. At full health
  it stays on the ground. It blinks in its last 3.5 s and expires after 16 s.
  Picking one up plays a sound and shows the toast `HEART  +1`.
- The heart model's `Heart_rigid` RigidBody3D is frozen, its physics layers are
  off and its collision shape is disabled, so it sits still as a pickup.
  `HeartPickup.HEART_SCALE = 0.4` scales the model down to pickup size.

### Arena map scenes in `maps/`

- Every map is now a real `.tscn` scene in `maps/`:
  `maps/street.tscn` (Snowball Street), `maps/park.tscn` (Frozen Park) and
  `maps/plaza.tscn` (Festival Plaza).
- `tools/build_maps.gd` (run through `tools/build_maps.tscn`) builds the three
  scenes from the map definitions in `scripts/game_maps.gd` and
  `scripts/map_props.gd`:
  - A walled neighborhood block with a play area of about 41 m x 41 m: ground
    collider at y = 0, four boundary walls (centered at x, z = +-21, inner face
    at +-20.4, 2.4 m high, 1.2 m thick) and a painted floor inside the walls
    (an icy street, a park path around a frozen pond, or a plaza).
  - Scenery outside the walls so the block looks like a snowy neighborhood:
    houses, snowy pines, lamp posts and snowmen for Snowball Street; a pine
    forest ring, lamp posts, snowmen and snowy bushes for Frozen Park; market
    stalls, pines, lamp posts, gift stacks and snowmen for Festival Plaza.
  - 15 to 16 covers (snowbanks, cars, bins, benches, forts, gift stacks),
    placed so they stay clear of the gameplay entities and the center.
  - Gameplay entities: 8 `FfaSpawn` points on a ring (radius 11.5 m), 3 red
    and 3 blue `TeamSpawn` points on each side, one red and one blue
    `FlagPoint` (at x = -15 and x = +15), and one `HillZone` at the center
    (radius 4.2 m).
  - Node groups in each scene: `Ground`, `Boundary`, `Scenery`, `Covers`,
    `Entities`.
- Run the builder again after changing map definitions:
  `"$GODOT" --headless --path . res://tools/build_maps.tscn`.
- Solo Infinite Run still streams the endless lane built from the map
  definition (`scripts/world.gd`), as before. Solo Arena Survival and every
  multiplayer mode load the map's `.tscn` scene itself as the arena.

### Game modes (from `mods/ModHelp.txt`)

`scripts/game_modes.gd` holds the modes (since round 17 versus modes are
best of 3 rounds; after every round the losing players pick one of 3 modifier
cards and the round winners get no card):

| Mode | Where | How it plays | Round target |
| :--- | :--- | :--- | :--- |
| `infinite` | Solo | Endless streamed street on a built-in map. Score = distance + 100 per KO. After every cleared wave the player picks 1 of 3 upgrade cards. | Survive as long as possible. |
| `arena` | Solo | Arena scene. Rival kids come from the map's spawn entities or a free ring around the kid and can throw from any side within 26 m. Wave n has min(12, 3 + 2n) rival kids; the next wave starts only after all of them are gone and an upgrade card is picked. Score = 100 per KO + seconds alive. | Survive as long as possible. Game over at 0 hearts. |
| `ffa` | Multiplayer | Free for all: every kid for themselves. Best of 3 rounds. | 3 KOs in a round. |
| `tdm` | Multiplayer | Red team vs Blue team. Best of 3 rounds. | 8 team KOs in a round. |
| `koth` | Multiplayer | King of the Hill: stand inside the hill zone while no other player is inside to score 1 point per second. Best of 3 rounds. | 10 s on the hill in a round. |
| `ctf` | Multiplayer | Capture the Flag: step into the enemy flag base to take the flag, carry it to your own flag base while your own flag is home. A downed carrier drops the flag. Best of 3 rounds. | 1 capture in a round. |
| `coop` | Solo + Multiplayer | Co-op Santa Hunt: a gated neighborhood of 6 rival-held districts plus Snowball Mall. Clear a district's rival wave (4-6 kids) to drop a comically large key, pick an upgrade, collect the key and open one gate (the neighborhood branches). Santa hides in a seed-picked hideout (55% the mall, 45% split equally across the 6 districts); the mall doors need the key, then the Mall Santa boss and his Mall Cops fight (cops halve Santa's damage while any stands). Save houses with chimney smoke and warm door light act as bed checkpoints that keep upgrades. Solo runs the same rules on a local seed; in multiplayer the host shares the seed and state. | Defeat Santa. |
| `story` | Solo | Story Mode: The Stolen Charity Fund. Santa is a wanted felon hiding in Snowball Mall. Three witnesses (Milo in South Gate, Rosa in Maple Row Center, Sam in Station Square) give clues; to reach them the kid clears district waves, takes the giant keys, opens gates and finally slides open the mall doors. Only then, at the hideout, does Santa come out behind his Mall Cops. | Beat the Mall Santa and his Mall Cops and bring the charity fund back. |

- Solo offers `infinite`, `arena`, `tutorial`, `coop` and `story`; multiplayer
  offers `ffa`, `tdm`, `koth`, `ctf` and `coop` (co-op and story are offered
  for every map; both build their own generated neighborhood).
- Teams in TDM and CTF come from the sorted list of peer IDs: index 0, 2, 4 are
  Red, index 1, 3, 5 are Blue (`GameModes.team_for_index`). The Red kid keeps
  the default red coat; the Blue kid's coat, sleeves and trim are repainted
  blue (`Player.apply_team_color`). The lobby roster shows `TEAM RED` /
  `TEAM BLUE` tags.
- When a target is reached, `Main._finish_match` sets `match_over`, stops the
  kid, and shows a result overlay: `YOU WIN!`, `<NAME> WINS`, `RED TEAM WINS!`
  or `BLUE TEAM WINS!`, with a detail line (for example
  `VICTORY  •  ROUNDS 2 — 0`, `DEFEAT`, or `Best of 3  •  ROUNDS 2 — 1`). The
  title is sunny yellow
  for a win and soft red for a loss. The winner's peer also sends a reliable
  `match_over` event through `MatchSync` (`event_received` now carries a
  `value` too: the winner peer id for FFA and KOTH, the winner team for TDM and
  CTF), so every peer ends the match with the same result even if the last
  20 Hz state packets are lost (for example a KOTH kid reaching 20 s and
  stopping state updates at once). Start still opens the pause menu so players
  can leave.
- Teams are stored on each player record (`rec["team"]`) when the match
  starts, and `_team_of` / `_spawn_for_peer` read the stored team, so a team
  does not flip when another player leaves mid-match.
- The multiplayer HUD chip shows the map, the mode and the player count; the
  round label shows the mode (`FFA`, `TDM`, `KOTH`, `CTF`); the score line
  shows the mode target and score. The scoreboard columns are now PLAYER,
  TEAM, KOs, DOWNS, HEARTS, SCORE.
- In Solo Arena Survival the HUD chip shows the map and `ARENA SURVIVAL`, the
  round label shows `WAVE 2`, and the info line shows wave and seconds alive.

### Key-point entities in `ent/`

All gameplay markers are Area3D scenes stored in `ent/`. Drop them into any
map scene in the Godot editor:

| Scene | Script | Exports | Role |
| :--- | :--- | :--- | :--- |
| `ent/ffa_spawn.tscn` | `ent/ffa_spawn.gd` (`FfaSpawn`) | — | Free-for-all and Arena Survival spawn point (kid start, arena rival kid spawn). |
| `ent/team_spawn.tscn` | `ent/team_spawn.gd` (`TeamSpawn`) | `team` (Red / Blue) | Team spawn point for TDM and CTF, and CTF respawn. |
| `ent/flag.tscn` | `ent/flag.gd` (`FlagPoint`) | `team` (Red / Blue), `capture_radius` = 1.6 | CTF flag base; `carried` tracks the flag. Its pole, base, cloth and label are editor-only debug shapes. |
| `ent/hill.tscn` | `ent/hill.gd` (`HillZone`) | `radius` = 4.2 | KOTH hill zone; its ring, rim and label are editor-only debug shapes. |
| `ent/heart.tscn` | `ent/heart.gd` (`HeartPickup`) | `lifetime` = 16, `heal_amount` = 1 | Health heart pickup (spawned on KO, not placed in maps). |

- Each spawn, flag and hill entity has a pad or ring, a 3D label and a
  collision shape, so it is easy to see and place in the editor. The heart
  scene has no pad or label: it is a pickup that the game spawns on a KO.
- The pads, rings, flags and labels are editor-only debug shapes (round 9):
  each entity script hides them in `_ready()` with `hide_editor_markers()`,
  and none of the scripts is `@tool`, so the scene editor shows them as
  authored while the running game and replay playback never draw them. The
  capture shapes, spawn points and scoring are unchanged.
- `Main._collect_map_entities` finds these nodes anywhere under the arena
  scene root.
- `GameMaps.analyze_scene` instantiates a map scene and counts its entities to
  work out which modes the scene can run.

### Mod maps in `mods/`

- The format is the user's text in `mods/ModHelp.txt`. A mod map is a folder
  in `mods/` with a scene and a `map.gd` text file:

```text
MapName: "name of the map"
MapAuthor: "name of the map creator"
MapScene: "name of scene file in this mods folder"
MapTypes: "infinite, arena, koth, ctf, tdm, ffa"
```

- `GameMaps.reload_mods` scans `res://mods/` for folders that hold a `map.gd`
  and a scene file (folders starting with `__` or `.` are skipped). The folder
  name in lower case becomes the map id.
- A mode is offered for a mod map only when it is listed in `MapTypes` AND the
  scene has the entities the mode needs (`GameModes.required_features`):

| Mode | Scene needs |
| :--- | :--- |
| `infinite` | Built-in streamed map only (mod maps are never offered Infinite Run). |
| `arena` | At least one spawn entity (`FfaSpawn` or `TeamSpawn`). A scene without spawns gets a fallback spawn ring. |
| `ffa` | At least one `FfaSpawn`. |
| `tdm` | At least one red and one blue `TeamSpawn`. |
| `koth` | At least one `HillZone`. |
| `ctf` | One red and one blue `FlagPoint`, and red and blue `TeamSpawn` points. |

- Mod maps can run several modes with one scene: the same scene with all the
  entities runs arena, koth, ffa and ctf, and it also runs tdm if `tdm` is
  listed in `MapTypes`.
- Infinite Run is built-in only: it streams the endless lane that is built into
  the game, so a mod map is never offered `infinite` even if `MapTypes` lists
  it. Its card shows `NOT AVAILABLE IN THIS MODE` while the picker is on
  Infinite Run.
- The Godot editor is the map editor: open or create a scene, add the entity
  scenes from `res://ent/`, add `Cover` nodes (`scripts/cover.gd`) and pick
  their Kind (snowbank, car, bin, bench, fort, gift) and Variant in the
  Inspector, save the scene in the mod folder, and write `map.gd`. A cover
  builds its model and fitted collider when the map runs, so in the editor the
  Cover node is an empty marker with its Kind shown in the Inspector.

### Menus and lobby

- Map picker (`scripts/menus/map_picker.gd`): a solo mode row above the cards
  with `Prev Mode` / `Next Mode` (`PrevModeButton`, `NextModeButton`), the mode
  name (`ModeLabel`), a one-line description, and a ready count. Cards come
  from `GameMaps.ids()` and include mod maps. A card that cannot run the chosen
  mode is dimmed and shows `NOT AVAILABLE IN THIS MODE`; enabled cards show
  `PLAY <MODE>  »`.
- Lobby (`scripts/menus/multiplayer_menu.gd`): a mode row with `Prev Mode` /
  `Next Mode` and `LobbyModeLabel` (host only; clients follow the host through
  `Net.mode_id`, `Net.set_mode` and the `receive_mode` RPC). The roster shows
  team tags in TDM and CTF. The map row now only offers maps that can run the
  chosen mode. `match_started` and `client_start_match` carry the mode id.
- `Game.start_solo(map_id, mode_id)` and `Game.begin_multiplayer_match(map_id,
  mode_id)` store the chosen mode in `Game.game_mode` for `Main`.

### How it was checked

- `tools/compile_check.gd` now also scans `ent/` and loads every entity and
  map scene: 35 scripts, 0 failed.
- `tools/build_maps.gd` built the three arena scenes: 0 failed.
- `tests/acceptance_test.gd` grew from 343 to 672 checks, 0 failed. New checks
  cover: the mode registry, every map scene in `maps/` (scene files, 8 FFA
  spawns, 3 + 3 team spawns, 2 flags, 1 hill, cover nodes, boundary walls,
  ground), the `map.gd` parser, hand throw origin for the player and for a
  rival kid, snowball spawn at the hand, B-only look (kid does not move, look
  turns), B + A strafe and pitch, aim dots arc, flat throws blocked by a
  snowbank while a raised aimed throw clears it and hits the rival kid behind
  it, enemy lob arc, heart model/pickup/full-health/expiry/drop rule/KO drop,
  temporary mod maps built and removed during the run (mode filtering by
  entities), the picker solo mode row and disabled cards, a solo Arena
  Survival run (free movement, waves, score, lobs, game over details, restart
  with a new arena scene), a mod map arena run, and single-peer multiplayer
  FFA/TDM/KOTH/CTF flows (wins, losses, captures, flag drop, contested hill,
  result overlay and Start opening the pause menu on the overlay), a reliable
  `match_over` event from another peer ending FFA and KOTH, teams staying Red
  after a team mate leaves, the result title colours, a snowball shadow on the
  snow under a hand throw, and the pause menu clearing `on_hill` and dropping a
  carried flag.
- `tests/mp_test.gd` (two real WebRTC processes + late joiner): host 100
  checks, client 93, late joiner 5, 0 failed. The lobby mode row is cycled by
  the host (FFA -> TDM -> FFA) and the client follows; checks cover the HUD
  chip, the FFA target, the scoreboard team column, spawn entities, the arena
  map scene in `maps/`, and a real snowball hit on the host standing at
  (15, 8.7) on the client's throw line.
- `tests/visual_tour.gd` (windowed): 57 checks, 0 failed, 23 screenshots,
  including the picker mode row, the Arena Survival picker state, the lobby
  mode row, an Arena Survival run on Frozen Park, aiming up with the arc dots,
  and a dropped heart. I looked at the new screenshots and fixed three things
  they showed: the picker card footer overlapped the cover line (tagline now
  stops at 2 lines), unused entity markers cluttered the solo arena (markers
  now hide per mode), and the heart pickup was small (scale 0.3 -> 0.4).
- One independent audit of this round ran afterwards. It found real gaps, and
  all of them were fixed and checked again:
  - KOTH wins never reached the other peers, because the winner stopped
    sending state at once. Fixed with the reliable `match_over` event.
  - Teams could flip when a player left mid-match (3+ players). Fixed by
    storing each player's team on the record and reading it everywhere.
  - A kid standing in the pause menu stayed invincible on the hill or holding a
    flag. Fixed: opening the pause menu now clears `on_hill`, drops a carried
    flag and sends a state packet.
  - Multiplayer homing balls steered at the wrong kid on other screens. Fixed
    with `_nearest_homing_target` (nearest kid to the throw that is not the
    thrower).
  - Snowball shadows sat under the snow after hand throws. Fixed with the
    top-level shadow disc.
  - A `<NAME> WINS` loss got the win colour. Fixed: `show_match_over` now takes
    the `win` flag.
  - `Cover.kind` and `Cover.variant` were not exported, so covers could not be
    chosen in the Inspector. Fixed with `@export` (the model still builds when
    the map runs).
  - Five wrong statements in this document (solo mode memory, arena size,
    scenery list, entity markers, tour settings note). Fixed.
  - The audit also suggested splitting `scripts/main.gd` into per-mode rule
    objects and running a two-process KOTH match in `tests/run_mp_test.sh`.
    Those two were not done: the mode rules stay in `main.gd` for now, and the
    two-process match test still covers FFA only while KOTH/CTF are covered by
    single-peer tests and the `match_over` event checks.

Not checked by a person: real hand play of the new aiming and strafing with a
gamepad, a two-machine WebRTC match of the new modes (the automated match test
ran two processes on this PC and plays FFA), and making a mod map by hand in
the Godot editor (the test mods were written by the test script).

## 8. Fifth round: sharing mods, 8 players, multiplayer aim and UI fit

The next request had ten parts:

1. Make the project a git repository first (done as commit `5d8906f`), then
   make a second commit after this document was updated, create a public
   GitHub repository with the MIT licence and push.
2. Add a short `README.txt` that says this is "my first, and probably last
   fully AI generated game".
3. Fill in `menuExamples/ATTRIBUTION.md`: heart model by F1dg3t
   (linktr.ee/F1dg3t), game icon by Meta Muse.ai, programming by F1dg3t with
   Freebuff.
4. Change the modding system to match the Corpse Tools mod loader idea: the
   game makes a mods folder in the user data folder, a user makes a single-map
   mod in the Godot editor in a folder under `mods/` (a `map.gd`, a scene and
   a preview image), and exports it to a `.pck` file to share. Mods are single
   maps, not map packs.
5. Multiplayer must use the same over-the-shoulder aiming camera as solo. The
   likely fix was to make the kid model its own reusable scene.
6. Every player in multiplayer needs a unique, synced colour; up to 8 players.
7. Holding B aims left/right (yaw) and up/down (pitch). Holding A + B must
   sidestep left/right and change the lob travel distance with up/down (not
   the camera pitch).
8. A new enemy wave must not spawn before every rival kid of the current wave
   is gone (Infinite Run and Arena Survival).
9. Every menu and overlay must fit on screen with padding: nothing off screen.
10. Multiplayer: no invulnerability frames after a hit, only spawn protection
    after a respawn. Solo keeps the hit invulnerability.

### Repo, README, licence and attribution

- The work folder became a git repository (`main` branch). Commit `5d8906f`
  holds the game before this round; the second commit holds this round.
- `README.txt` gives a short overview in plain words and starts with: "Snowball
  Street is my first, and probably last, fully AI generated game."
- `LICENSE` is the plain MIT licence text (Copyright (c) 2026 F1dg3t), so
  GitHub shows it as an MIT licence. `README.txt` notes that the third-party
  parts keep their own licences.
- `menuExamples/ATTRIBUTION.md` now lists the collaborators: heart model by
  F1dg3t (https://linktr.ee/F1dg3t), game icon by Meta Muse.ai, programming by
  F1dg3t with Freebuff. The template attributions (Godot, Maaack's Godot Menus
  Template, Git) stay below them.

### Mods system (folders, preview images, .pck export, Mods menu)

- `scripts/game_maps.gd` scans two places for mods, in this order:
  1. the user mods folder: `GameMaps.user_mods_dir()` =
     `<user data>/snowball_street/mods`. `GameMaps.ensure_user_mods_dir()`
     creates it and writes `ModHelp.txt` into it. It holds `.pck` files from
     other players and plain mod folders.
  2. the project's `res://mods/` folder (the example mod lives here).
  A `.pck` file is named `<mod folder>.pck` and stores its files under
  `res://mods/<mod folder>/`. It is mounted with
  `ProjectSettings.load_resource_pack`; Godot cannot unload a pack, so loaded
  packs stay mounted for the rest of the run. If a `.pck` is deleted while the
  game runs, its files stay mounted and block a project mod with the same
  name: restart the game after removing a pack. The same folder name in two
  places is one mod, and the user copy wins; names are compared through
  `GameMaps.canonical_mod_id` (lower case, spaces to underscores, a `mod_`
  prefix for built-in map names), so the folder `My Map` and its exported
  `my_map.pck` stay one mod. Inside the user mods folder, `.pck` files load
  before plain folders. Folders starting with `.` or `_` are skipped.
- A mod folder holds `map.gd`, a scene and an optional preview image:

```text
const MapName = "Snow Fort Arena"
const MapAuthor = "F1dg3t"
const MapScene = "arena.tscn"
const MapTypes = ["arena", "koth", "ctf", "tdm", "ffa"]
const MapPreview = "preview.png"
const MapDescription = "Example mod map: a snowy fort around a frozen pond."
```

  `map.gd` may use plain `Key: "value"` lines as in `mods/ModHelp.txt` or
  GDScript `const Name = value` lines with arrays. Keys: `MapName`, `MapAuthor`,
  `MapScene`, `MapTypes`, and the optional `MapDescription` and `MapPreview`
  (file name; when missing the game looks for `preview.png`, `preview.jpg`,
  `preview.jpeg` or `preview.webp`).
- `GameMaps` helpers: `preview_of(id)`, `preview_texture(id)` (loads the image
  bytes into an `ImageTexture`, so it works in the editor and from a `.pck`
  without an import step),   `description_of(id)`, `source_of(id)` (`builtin`,
  `project`, `pck` or `folder`), `can_export(id)` and
  `export_block_reason(id)` (project and user folder mods, plus packs this
  session exported itself; shared packs received from other players cannot be
  exported), `export_mod_pck(id)`, `open_user_mods_folder()`, and
  `reload_mods()`.
- `export_mod_pck(id)` packs the mod folder with `PCKPacker` into
  `<user mods folder>/<id>.pck`, with the mod files under
  `res://mods/<id>/...` plus the `.import` files and their imported targets so
  scenes load from the pack. It then rescans, so the shared mod shows up as
  `pck` at once. Result: `{ok, error, path, files}`. A `.pck` this session
  wrote itself can be exported again (overwritten); any other `.pck` with the
  same name in the user mods folder is never overwritten, and export returns
  an error instead (the Mods menu disables the button and shows the reason).
  Checked end to end: the example mod packs 3 files, reloads as a `pck` mod
  without duplicates, and a process that only has the `.pck` (project `mods/`
  folder moved away) still loads the mod with its preview and 5 modes.
- New Mods menu (`scenes/menus/mods_menu.tscn`, `scripts/menus/mods_menu.gd`),
  opened from the new **Mods** button on the main menu (between Multiplayer
  and Options). It lists the loaded mods, shows the preview image, name,
  author, description, modes and source, and has four buttons: **Play**
  (starts Arena Survival on the mod map), **Export .pck** (packs a project or
  folder mod into the user mods folder), **Open Mods Folder**
  (`OS.shell_open` on the mods folder) and **Back**. It sends
  `play_requested(map_id, mode_id)` to the main menu, which starts the solo
  run. A status line shows the mods folder path and the export result.
- Example mod `mods/example_arena/`: **Snow Fort Arena** by F1dg3t. The scene
  `arena.tscn` has a ground, four snow walls, a frozen pond, four pines, seven
  covers (3 snowbanks, 2 snow forts, 2 bins), a hill, two flags, six team
  spawns and eight free-for-all spawns, so it runs arena, koth, ctf, tdm and
  ffa. `preview.png` (960x518) is an AI-made picture of a snow fort. The mod
  loads with 5 modes and a valid preview texture.
- `mods/ModHelp.txt` was rewritten to match `GameMaps.MOD_HELP_TEXT` (the text
  the game writes into the user mods folder).

### PlayerPawn scene and 8 synced player colours

- The kid model is now its own scene: `scenes/player_pawn.tscn` with
  `scripts/player_pawn.gd` (`class_name PlayerPawn`). It builds the kid once
  (`KidVisual.build`: body, hat, scarf, arms, throw arm, held snowball, name
  area) and exposes `visual`, `shadow`, `throw_arm` and `held_ball`.
  `apply_palette(index)` paints the coat, hat and scarf in one of the eight
  palettes, and `apply_team(team)` paints the coat and sleeves in the team
  colour while the hat and scarf keep the player's own palette colour.
- `Player` adds the pawn as child `Pawn` and `RemotePlayer` does the same, so
  the local kid and every remote kid are the same scene. Tests look up
  `Pawn/Visual/...`.
- `GameModes.MAX_PLAYERS = 8` and `Net.MAX_PLAYERS = GameModes.MAX_PLAYERS`.
  `GameModes.PLAYER_PALETTES` holds 8 coat/hat/scarf palettes;
  `player_palette(index)` and `player_color(index)` look them up (wrapping for
  safety).
- Colour index of a player = its place in the sorted list of peer ids in the
  current roster (`Main._sorted_peer_ids`, `_color_index_of`). Every peer sorts
  the same lobby roster, so every screen agrees on who is which colour. The
  index is stored on the player record (`rec["color"]`), sent in the 20 Hz
  state packet (`color`), and a remote kid is repainted when the received
  index changes. In team modes the team colour paints the coat, as above.
- The lobby roster shows a coloured dot and the team tag for each player. The
  lobby header shows the count as `n / 8 PLAYERS` and the setup blurb says
  `Up to 8`; the old cap of 6 is gone.

### Multiplayer aim camera, A + B sidestep and lob distance

- Multiplayer now looks over the shoulder while B is held, like solo:
  `Player.aim_camera` is wired to the match camera in both modes, and
  `Main._on_player_aiming_changed` always calls
  `camera.set_aiming(aiming, player.facing)`. Left/right turns the look and
  the kid, up/down tilts the aim; the throw follows the camera forward vector.
  This replaced the old top-down turning in multiplayer. The audit fix pass
  removed the now unused top-down aim code (`_update_aim_topdown`,
  `TOPDOWN_TURN_RATE`, `TOPDOWN_PITCH_RATE`, `_td_yaw` and the `ots_aim` flag),
  so one aim path serves solo and multiplayer.
- Hold A while B is held (solo and multiplayer): D-pad left/right sidesteps the
  kid along the aim line at 4.2 m/s without turning the look, and D-pad
  up/down changes the arc travel distance instead of the camera pitch
  (`FollowCamera.set_strafe_active` makes `_update_aim_look` ignore up/down
  while strafing, so the camera pitch stays put; the dots redraw for the new
  lob distance).
- `Player.aim_distance` is where the lobbed snowball lands: 4 m to 30 m
  (`AIM_DISTANCE_MIN`, `AIM_DISTANCE_MAX`), default 14 m, changing at 11 m/s
  (`AIM_DISTANCE_RATE`). It goes back to the default when A or B is released
  or the kid is not in strafe mode.
- `Player.arc_direction(flat_dir, distance, from_height)` gives the launch
  direction of a low ballistic arc at the aimed-throw speed (18 m/s, gravity
  9.8 m/s^2) that lands `distance` metres ahead along `flat_dir`. Releasing B
  with A held throws along that direction (an aimed lob to the chosen
  distance). Plain B aiming still throws along the camera pitch.
- The dotted aim arc starts at the hand and, in strafe mode, splits the lob's
  flight time (`Player.aim_v_y()`) across the dots, so the last dots come down
  near the chosen distance. With plain B aiming the dots follow the real
  pitched throw.
- Test finding and fix: letting go of A after a lob (B released first, A still
  held for a moment) used to count as a quick A tap and toggled crouch. Now
  `Player._a_swallow` ignores that leftover A press until the button is
  released, so a lob never crouches the kid.

### Clear-based enemy waves (solo)

- Both solo modes now use the same rule: a wave spawns its rival kids one by
  one, and the next wave starts only after every rival kid of the current wave
  is gone, plus a short break. No new wave can arrive while an earlier rival
  kid is still up.
- Wave size: Infinite Run `min(10, 3 + wave)` (`ENEMY_CAP = 10`); Arena
  Survival `min(12, 3 + wave * 2)` (`ARENA_ENEMY_CAP = 12`).
- `Main._begin_wave(n)` sets `wave`, resets the spawn counters, shows the wave
  banner and plays the wave sound. `_update_solo_wave(delta, arena)` spawns up
  to the wave size and, when the last rival kid is gone, shows the toast
  `WAVE n CLEARED!` and starts the break (`INFINITE_WAVE_BREAK = 1.2` s,
  `ARENA_WAVE_BREAK = 2.0` s), then begins the next wave.
- The old distance trigger (Infinite) and fixed 25 s timer (Arena) are gone;
  `WAVE_DISTANCE` and `ARENA_WAVE_TIME` were removed. Score rules are
  unchanged: Infinite = distance + 100 per KO; Arena = 100 per KO + seconds
  alive.

### Multiplayer invulnerability

- Solo keeps its 1.7 s of blinking invulnerability after a hit (and cover,
  crouch and jumps still protect the kid).
- In multiplayer a hit gives no invulnerability frames: two snowballs that land
  close together both cost a heart. Only a respawn gives spawn protection
  (`RESPAWN_INVULN = 2.6` s, blinking), the same timer as before.
- `Player.hit_grants_invuln` is true by default and `Main` sets it to
  `not is_multiplayer`. `Player.take_hit` sets `invuln_time = 1.7` only when
  `hit_grants_invuln` is true; `revive()` keeps the 2.6 s spawn protection in
  both modes.

### UI fit at 1280x720

- Main menu: six buttons (Play Solo, Multiplayer, Mods, Options, Credits,
  Exit) at 48 px height with 10 px gaps, all above the footer hint.
- Map picker: cards are 288x300 with a 96 px preview box (the mod's preview
  texture when it has one, the drawn map preview otherwise), compact mode row
  (160x38 buttons), smaller fonts, 30/18 panel margins, a thin scrollbar and
  padding inside the card strip, with Back below it.
- Multiplayer lobby: compact session, map and mode panels; the roster sits in
  a `ScrollContainer` (`PlayersScroll`) with 26 px rows so all 8 players fit
  and scroll, while Leave Lobby and Start Match stay on screen; `Up to 8`.
- HUD: the help panel and the sound/Select label were moved and shrunk; the
  help text now explains the A + B sidestep and arc distance. Game over and
  match over panels use wrapped text with a 760 px minimum width and smaller
  titles, so long names and long detail lines stay on screen.
- Checked at the 1280x720 canvas (the smallest canvas with the expand stretch
  mode) by the acceptance bounds test, and in a real 1068x720 window
  (visible rect 1280x862) with 10 screenshots of every menu and overlay.

### How it was checked

- `tools/compile_check.tscn`: 37 scripts, 0 failed.
- `tests/acceptance_test.gd` grew from 672 to 836 checks, 0 failed (headless,
  0 script errors). New checks cover: the 8 palettes and palette wrapping;
  clear-based waves in Infinite Run and Arena Survival (wave size, no new
  wave while a rival kid is still up, break then next wave); solo hit
  invulnerability; multiplayer over-the-shoulder aim; no i-frames in
  multiplayer and respawn spawn protection; the A + B lob in multiplayer and
  the locked camera pitch; colour index, synced record colour, remote kid
  palette and team paint through the `Pawn`; the lob release no longer toggling
  crouch; the example mod (5 modes, preview texture, description, source),
  mods   menu (preview, details, buttons, export `.pck` to the temp mods folder
  and removal); canonical mod ids and the rule that a foreign `.pck` in the
  mods folder is never overwritten (8 audit-fix checks); and UI bounds at
  1280x720 (main menu 6 buttons, picker
  scrollbar and cards, mods menu, 8-player lobby roster scroll and dots, HUD,
  help, game over, match over and the 8-player scoreboard).
- `tests/mp_test.gd` (two real WebRTC processes + late joiner) was updated
  for the round: multiplayer aim camera on, no i-frames, the shared
  `PlayerPawn`, two different synced colours with matching coats, and respawn
  spawn protection blocking one hit while later hits land. Results: see the
  table in section 18.
- `tests/visual_tour.gd` (windowed): see the table in section 18.
- One independent audit of this round ran after the second commit; its
  findings and fixes are listed in section 18.

Not checked by a person: a real 8-player internet match (the lobby was
checked with a fake 8-player roster; the match test uses two peers), hand play
of the new multiplayer aim with a gamepad, and a mod exported on one PC being
played on a second PC (the export and pack-only load were checked in
separate processes on this PC).

## 9. Sixth round: lobby return, mod maps in multiplayer, replays, controller and touch input

The sixth request had these parts:

1. A better multiplayer lobby: after a round the players go straight back
   into the same lobby instead of going back to the main menu.
2. The host can load modded maps in multiplayer.
3. A Play of the Game style recap at the end of a round or game. Every
   player's input is recorded into a replay file. The game cuts the replay into
   a short 10-30 second clip and shows it at the end of the round. No dedicated
   server holds the replay data: every player saves the replay file on their
   own computer, and the files expire and are deleted after 30 days.
4. Replay files are Godot Resources stored in the user folder under
   `replays`. Players can save/copy a replay file to share it, or render an
   auto-generated highlight clip to video. A full replay cannot be rendered as
   video; only highlight clips up to 30 seconds, up to 1080p at 60 fps.
5. The in-game replay editor/viewer works like Overwatch's: players can be
   spectated, the camera can fly around the map, and so on.
6. Every menu can be traversed with controller inputs, and the Xbox / Nintendo
   inverted A/B buttons are taken into account (the player had to remap their
   controller because the face buttons were hard to find).
7. A mobile touch UI that only appears while playing on mobile or a web
   touchscreen, using the device checks from F1dg3t's GunSword project.
8. Web differences: no mods from user folders, no video rendering, and Save
   Replay downloads the replay file from the browser.
9. Add `build/` to `.gitignore` and commit before the work; update the docs
   and commit after.

### Git: build folder and the two commits

- `.gitignore` now ignores `build/` (the export folder).
- Commit `b5517af` ("Round 6 baseline: ignore build folder, save export presets
  and input bindings") was made on `main` before any round 6 code.
- The second commit (after this document was updated) holds all of round 6 on
  `main`. A follow-up commit holds the round 6 audit fixes (also on `main`).
  Nothing was pushed.

### Back to the lobby after a multiplayer round

- When a multiplayer match ends (`Main._finish_match`), every peer stops the
  match, finalizes and saves its own replay, shows the result overlay with the
  note "Replay saved • Play of the Game coming up...", and starts the Play of
  the Game flow. The old "back to the main menu only" path is gone for normal
  round ends.
- The Play of the Game is shown on every peer (host and clients, see below).
  When it finishes (or is skipped) the host returns everyone to the lobby:
  `Main._request_return_to_lobby()` calls `Net.return_to_lobby()`, which sends
  the reliable `client_return_to_lobby` RPC to every client and then runs
  `_enter_lobby_after_match()` on the host. That function keeps the session,
  the roster and the host role, sets `in_lobby = true`, `in_match = false` and
  `just_returned = true`, and emits the new `returned_to_lobby` signal.
- Every peer's `Main` listens to `returned_to_lobby` and calls
  `_go_to_lobby_scene()` -> `Game.goto_multiplayer_menu()`, so the loading
  screen leads straight back to the multiplayer lobby scene. The host waits
  1.6 s of recap time before returning (`POTG_RETURN_DELAY`), or 0.9 s when the
  recap was skipped (`POTG_RETURN_SKIP_DELAY`).
- `MultiplayerMenu` reads `Net.just_returned` when it opens: it shows the
  notice "Back in the lobby! Pick a map or mode, then start the next round.",
  clears the flag, and refreshes the lobby with the same session ID and
  roster. As host, Start Match is enabled and Next Map / Next Mode pick the
  next round; no new session is needed. The old session ID stays valid.
- Leaving on purpose still goes to the main menu: Pause -> Leave Match (client)
  or Main Menu (host) leaves the session; if the host leaves, the other
  players get the connection-lost message and go back to the main menu as
  before.
- Checked in `tests/mp_test.gd` (two real WebRTC processes): host forces a
  Free For All win -> result overlay -> Play of the Game -> skip -> prompt
  "RETURNING TO LOBBY" -> `MultiplayerMenu` in the same session with the same
  roster and the "Back in the lobby!" notice and Start enabled -> host picks
  the mod map and starts the next round. The client follows the same return
  and sees the map name and roster in the lobby.

### Modded maps in multiplayer (the host sends the `.pck`)

- The host can pick any mod map that supports the selected mode in the lobby
  map picker, exactly like solo: project mods, user folder mods and `.pck`
  mods already in the host's mods folder. The map title and author now travel
  with the roster and start packets (`Net.map_title()`, `Net.map_author()`).
- When the host presses Start Match on a mod map, the host first gets the mod
  pack bytes with `GameMaps.mod_pack_bytes(id)` (new):
  - for a `.pck` mod it reads the bytes of `<user mods>/<id>.pck`;
  - for a folder mod it first calls `export_mod_pck(id)` (which writes
    `<user mods>/<id>.pck`) and then reads that file, so one code path sends
    both kinds of mod;
  - built-in maps and unknown ids are refused.
- The host then sends the pack to every client over the existing host relay
  with five reliable RPCs on `Net`:
  - `client_mod_begin(mod_id, mode, map_name, map_author, total_bytes,
    pack_hash)` opens a download on the client (or checks the client's own
    copy against the host's mod fingerprint when it already has the mod);
  - `client_mod_request(offset)` asks for the next piece;
  - `client_mod_chunk(offset, chunk)` sends up to `MOD_CHUNK_SIZE` = 8192 bytes
    per message (the client asks for the next chunk when one arrives);
  - `client_mod_ready(has_mod, error_text)` tells the host the result;
  - `client_mod_abort(reason)` cancels the transfer on every client.
  The client appends the chunks with `PackedByteArray.append_array` (no
  per-byte loop), checks that the assembled size equals `total_bytes` (a short
  file is reported as a failure instead of being installed), and calls
  `GameMaps.install_received_pck(id, bytes)` (new), which refuses built-in ids
  and empty data, writes `<user mods>/<id>.pck` in the client's user mods
  folder and calls `reload_mods()`, so the map is playable without a restart.
  The client's own user mods folder is never touched on the web build (see web
  notes). A host on the web build cannot start a mod map at all
  (`start_match()` checks `OS.has_feature("web")` and emits `start_failed`).
- The host tracks `_mod_ready_peers` and only broadcasts the match start when
  every client is ready with the map (or has reported a failure, or
  disconnected; `_check_mod_start_complete()`). A transfer that takes longer
  than `MOD_START_TIMEOUT` = 45 s fails with `start_failed` and
  `client_mod_abort`. While this runs, `Net.is_start_busy()`,
  `Net.mod_transfer_progress()` and `Net.start_progress_text()` feed the lobby
  status line ("Sending map ...", "Downloading map ... xx%"), the map and mode
  buttons are disabled, and `start_progress_changed` refreshes the lobby.
- A client that has not downloaded the map yet (for example while still in the
  lobby before Start) accepts the host's unknown map id: `_accept_map_id()`
  keeps the raw id, `_valid_mode()` trusts the host's mode for a map the
  client does not know yet, and `Net.map_needs_download()` is true. The lobby
  shows the real map name and author from the metadata and a hint that the map
  downloads when the host starts. After the transfer the client has the mod
  loaded (`GameMaps.has_map(id)` is true) and the next rounds use it directly.
- Web players cannot install mods, so a host cannot start a mod map while a
  web player is in the lobby (`Net.has_web_players()`; Start Match is
  disabled with a hint), and a web client is refused (`register_player`) when
  it tries to join a lobby whose selected map is a mod. Web clients still
  play all built-in maps.
- Same-id mod check: the host also sends `pack_hash`, the SHA-256 from
  `GameMaps.mod_content_fingerprint(id)` over the sorted file names and bytes
  of its mod folder (works for project, user folder and mounted `.pck` mods).
  A client that already has a mod with the same id compares its own
  fingerprint. When the files match it answers ready; when they differ it
  answers `client_mod_ready(false, ...)` with a message to update or remove
  its local copy and restart, so the round never starts on different files.
  After `install_received_pck` the client checks the installed pack against
  `pack_hash` too; a pack whose files do not match is removed again and the
  start fails. Godot cannot unload or replace a mounted pack while the game
  runs, so to update a shared mod the player replaces the `.pck` in the mods
  folder and restarts the game.
- Checked in `tests/mp_test.gd`: the host copies the example arena into a
  temp `mp_fort` mod folder with the name "MP Fort" (the client has never seen
  it). The host and the client also each have an `mp_fort_bad` folder with
  different `map.gd` files: when the host picks `mp_fort_bad` and starts, the
  client refuses its local copy (`client_mod_ready(false, ...)`), the host's
  start fails and shows the "different version" message, and both stay in the
  lobby. The host then picks `mp_fort`: the client downloads the `.pck`
  through the chunk RPCs, `GameMaps.install_received_pck` writes `mp_fort.pck`
  into the client's temp user mods folder, the client reloads the mods,
  `GameMaps.has_map("mp_fort")` is true with title "MP Fort", the installed
  pack's fingerprint matches the host's, and both processes load the match on
  the mod map (HUD shows "MP FORT", throws sync). `Net.in_match` is true on
  the client after the transfer. `mods/ModHelp.txt` now mentions that hosts
  share mods with the lobby automatically.

### Replay recording and replay files

- Every peer records its own copy of the match. No dedicated server is
  involved and no replay data is uploaded anywhere.
- `ReplayRecorder` (`scripts/replay/replay_recorder.gd`) samples the match at
  20 Hz (`SAMPLE_INTERVAL = 0.05`, `MAX_TICKS = 60000`, `MAX_EVENTS = 4000`):
  - for every player: position, yaw, jump timer, the input mask, hearts, flags
    and score. The input mask uses the bits `INPUT_UP`, `INPUT_DOWN`,
    `INPUT_LEFT`, `INPUT_RIGHT`, `INPUT_A`, `INPUT_B`, `INPUT_AIM` and the
    other `ReplayData.INPUT_*` bits;
  - for AI enemies (solo): id, position, yaw and flags;
  - gameplay events via `add_event(kind, fields)`: `throw`, `hit`, `heart`
    and `capture`, each with time, player, victim, position and extra fields
    (throw direction/speed/mode, hit knockout value, ...).
- To record every player's inputs in multiplayer, the 20 Hz state packet now
  also carries the sender's `input` mask (`_local_input_mask`). Each peer
  stores the mask it receives for every other kid, so all players' inputs end
  up in every player's replay.
- `ReplayData` (`scripts/replay/replay_data.gd`, `class_name ReplayData`)
  extends `Resource` and is saved as a normal `.res` file. It stores the
  metadata (`replay_id`, `created_unix`, `expires_unix`, map, mode, players,
  result title/details, winner, score, KOs, distance, events, generated
  highlights) and the per-tick payload in a `PackedByteArray` written by
  `ReplayData.encode_payload()`: magic `"SSRP"`, `FORMAT_VERSION` 1, 20 Hz
  tick rate, player list, ticks and events. Helpers: `ticks()`,
  `decode_ticks()`, `decode_events()`, `input_at(peer, t)` (the input mask a
  player held at time t), `player_name()`, `local_peer()`.
- Recording is wired in `Main`: `_begin_replay_recording()` starts a fresh
  recording in `_ready` and when a new game starts (`_start_new_game`),
  `_update_replay_recording(delta)` ticks it every 0.05 s, and
  `_finalize_replay(result)` ends it when a solo run ends (`_trigger_game_over`)
  or a multiplayer match ends (`_finish_match`). The finished `ReplayData`
  (with `expires_unix = created_unix + 30 days` and its auto-generated
  highlights) is saved to the replays folder. The result overlay shows
  "Replay saved" in its note when the save worked.
- `ReplayStore` (`scripts/replay/replay_store.gd`) stores the files in
  `user://replays`, which is `<user data>/replays`:
  `~/.local/share/snowball_street/replays` on Linux,
  `%APPDATA%\snowball_street\replays` on Windows,
  `~/Library/Application Support/snowball_street/replays` on macOS, and
  browser storage (IndexedDB) on the web. Files are named `replay_<unix>_<id>.res` and are
  ordinary Godot Resources; a copy can be shared and dropped into another
  player's `replays` folder to watch. API: `replays_dir()`,
  `highlights_dir()`, `list_replays()`, `save_replay(data, path)`,
  `load_replay(path)`, `delete_replay(path)`, `copy_replay(src, dst)`,
  `purge_expired(now_unix)`, `export_bytes_to_path(path)`,
  `default_export_name(data, path)` and `replay_id_for(...)`. Tests set
  `ReplayStore.dir_override` and `highlights_dir_override` to temp folders.
- 30-day expiry: `ReplayStore.DAYS_KEPT = 30`, `SECONDS_KEPT = 30 * 24 * 60 *
  60`. Every replay gets `expires_unix = created_unix + SECONDS_KEPT`. The
  main menu calls `ReplayStore.purge_expired()` when it starts (so replays
  older than 30 days are deleted at game launch, without opening the Replays
  menu), and the Replays menu calls it every time its list opens. It deletes
  every `.res` in the replays folder whose `expires_unix` is in the past.
  Saved copies outside the replays folder never expire.
- Acceptance checks cover: recording two players with inputs, hearts, scores
  and an AI enemy; payload magic and duration; round-trip of ticks, player
  names, local peer, input masks at a time, and all four event kinds (throw
  direction, hit victim/knockout flag, heart, capture with id -1); auto
  highlights (length <= 30 s, short replay = whole clip); save/load/list;
  byte-identical shared copy; expiry (a replay recorded 31 days ago is purged
  and the fresh one stays; an expired replay left on disk is deleted when the
  main menu starts); negative yaw values (-0.4 rad player, -0.5 rad enemy) and
  yaw values above 2*PI wrap and round-trip instead of clamping to 0; mod
  fingerprints (a copied mod folder has the same SHA-256 as the project mod,
  an edited copy has a different one, built-in and unknown ids have none).

### Play of the Game recap

- `ReplayHighlights` (`scripts/replay/replay_highlights.gd`) turns a replay
  into clips: throws, hits/knockouts, captures, heart pickups and score
  changes are scored inside sliding windows of 10-30 seconds
  (`WINDOW_DEFAULT = 12`, `WINDOW_MIN = 10`, `WINDOW_MAX = 30`, at most 4
  highlights). The best window is index 0, the Play of the Game; the next
  different windows become the other highlights. A replay shorter than 10 s
  becomes one clip of its whole length. Each highlight is
  `{start, end, focus_peer, focus_name, title, reason, score}` and is stored
  on the replay (`replay.highlights`, `replay.potg_index = 0`).
- At the end of a solo run or multiplayer round, `Main._begin_potg_flow()`
  waits `POTG_DELAY` = 1.8 s on the result screen and then opens the recap.
  The best window's star (`focus_peer`) is the focus; its name and the reason
  ("4 POINTS", "KNOCKOUT", ...) are shown with the title.
- Multiplayer, with no server: the host picks its Play of the Game and sends
  the small choice over the existing match relay with
  `MatchSync.broadcast_data("potg", {...})` (clip window, focus player, title
  and reason). Clients wait up to `POTG_HOST_WAIT` = 1.4 s for that message
  and otherwise fall back to their own replay's best highlight, so the recap
  works even if the host's message is late or lost.
- `PotgOverlay` (`scripts/replay/potg_overlay.gd`) is a full-screen overlay
  over the result screen: "PLAY OF THE GAME", the star's name, the reason and
  a `SubViewport` playing the clip with `ReplayPlayback` (player camera on the
  star, recorded throws and hits acted out). It runs while the tree is paused
  (`PROCESS_MODE_ALWAYS`). A / Enter / click / B / Esc / Start skips it after
  a short 0.12 s grace; when the clip ends it closes by itself; it emits
  `finished(skipped)`. The bottom bar shows the clip time.
- Solo after the recap: the result overlay stays, the prompt is "PRESS START
  TO PLAY AGAIN", and the recap is never shown twice. Multiplayer after the
  recap: the host returns everyone to the lobby (see above); clients follow
  `Net.returned_to_lobby`.

### Replay viewer and editor (Overwatch style)

- `scenes/replay_viewer.tscn` + `scripts/replay/replay_viewer.gd`
  (`class_name ReplayViewer`), opened from the Replays menu with Watch Replay
  (`Game.goto_replay_viewer(path)` sets `Game.replay_path`), or with no path
  it opens the newest replay.
- `ReplayPlayback` (`scripts/replay/replay_playback.gd`) loads the recorded
  map (the arena scene, the streamed `StreetWorld` for solo Infinite Run, or a
  plain snow field when a mod map is not installed on this PC), spawns one
  `RemotePlayer` pawn per recorded player and enemies for AI ids, samples the
  recorded ticks at any time (for scrubbing), and replays recorded throws,
  hits and captures as snowball visuals and snow puffs. It shows the focus
  player's recorded input bits in the header ("SNOW KID'S INPUT: ...").
- Three cameras, like Overwatch's spectator modes: **Player** (chest camera
  looking ahead of the focused player), **Follow** (over-the-shoulder
  snowball cam) and **Fly** (free camera). In Fly, the D-pad/stick or WASD
  moves, right stick or right-drag mouse looks, Select rises and A falls
  (the fly toast says so), the mouse wheel changes fly speed, and the fly
  camera can leave the map area. B, Esc or Start leaves the fly camera
  first.
- Spectating: prev/next player buttons and Select (outside the fly camera)
  cycle through every recorded player (Tab/F on the keyboard); the playback
  follows that player and switches the camera to their kid.
- Timeline: scrub slider, Play/Pause, speed cycle 0.25x / 0.5x / 1x / 2x /
  4x, -5 s / +5 s, single frame step (1/30 s). Keyboard shortcuts and the pad
  hint line are shown under the top bar.
- Highlights: the auto-generated clips are listed (Play of the Game first)
  with prev/next clip and Play Clip. Mark In / Mark Out set a custom clip
  start/end (minimum 0.4 s, maximum 30 s); the clip bar shows the range and
  length. Play Clip stops at the clip out point (the viewer seeks to the clip
  end and pauses with a "Clip finished" note) instead of running on to the end
  of the replay; manual Play / scrubbing / stepping clear the clip mode.
- Render Clip opens the render dialog with four presets: 720p 30 fps, 720p
  60 fps, 1080p 30 fps, 1080p 60 fps. `HighlightRenderer.validate_clip()`
  rejects anything that is not a highlight: clips shorter than 0.4 s, clips
  longer than 30 s (so a full replay can never be rendered as video; the
  viewer explains this and asks to shorten the clip), resolution above
  1920x1080, odd width/height, fps above 60, and the web build. During the
  render a progress overlay shows frames done with a Cancel button that sets
  `cancel_requested`.
- Save Replay in the viewer (and Save Replay Copy in the Replays menu) is the
  same share/keep action as described below: it writes straight into
  `Documents/SnowballStreet/Replays` (no save-file dialog). Back (or B / Esc)
  returns to the main menu.
- The viewer is fully usable with a controller (MenuInput ring over all
  controls, B backs out of the render dialog first, then to the menu).

### Highlight video rendering (MJPEG AVI, no external tools)

- `HighlightRenderer` (`scripts/replay/highlight_renderer.gd`,
  `class_name HighlightRenderer`, extends `Node`) renders a clip:
  `render(replay, start, end, width, height, fps, focus_peer, out_path)`
  creates a private `SubViewport` with a `ReplayPlayback`, sets the camera on
  the focus player, seeks to the clip start, then for every frame (fixed
  1/fps step) updates the camera, waits for `RenderingServer.frame_post_draw`,
  reads the viewport image, converts it to RGB8, JPEG-encodes it (quality
  0.86) and appends it to an `AviWriter`. It emits `progress(frame, total)` and
  `finished(result)`; the result is `{ok, path, frames, error, cancelled}`; a
  broken partial file is deleted. Default output folder:
  `user://highlights` (`~/.local/share/snowball_street/highlights`).
- `AviWriter` (`scripts/replay/avi_writer.gd`, `class_name AviWriter`) writes a
  plain RIFF AVI file with one Motion-JPEG video stream: `avih` main header
  (56 bytes), `strl` stream list with `strh` (56 bytes) and `strf` (a 40-byte
  BITMAPINFOHEADER that starts with `biSize = 40`, then the clip width and
  height, planes 1, 24 bpp and compression MJPG), a `movi` list of `00dc` chunks
  (odd-sized frames padded to even) and an `idx1` keyframe index whose
  offsets are relative to the `movi` fourcc. Every LIST size is the byte count
  after its size field (fourcc plus sub-chunks), and on `close()` the writer
  patches the RIFF size, `avih` `dwMaxBytesPerSec` / `dwTotalFrames` /
  `dwSuggestedBufferSize`, `strh` `dwLength` / `dwSuggestedBufferSize` and the
  `movi` size. No ffmpeg or other external tool is needed.
- `tools/compile_check` and the acceptance suite check the renderer and the
  container without a display: `AviWriter` writes two fake JPEG frames and the
  test walks the whole RIFF tree, checking the RIFF size, the `hdrl` / `strl`
  LIST sizes against the real chunk ends, the 56-byte `avih` (dwTotalFrames,
  width, height, indexed flag, dwMaxBytesPerSec), the 56-byte `strh` (vids,
  MJPG, scale 1, rate 30, dwLength), the 40-byte `strf` with `biSize = 40`,
  width 64, height 36, planes 1, 24 bpp, MJPG, the exact `movi` LIST size and
  `00dc` frame bytes, and the 32-byte `idx1` (both entries' offsets and sizes,
  keyframe flags) ending exactly at the end of the file. `validate_clip`
  allows 720p30 and 1080p60 30 s clips and rejects >30 s, >1080p, >60 fps, web
  and <0.4 s.
- A real windowed render is checked by `tests/visual_tour.gd`: it renders a
  1.5 s clip from the tour replay at 640x360 30 fps through the real
  SubViewport pipeline and checks the AVI header and size (`1,117,078`
  bytes, 45 frames). A separate windowed probe rendered a 0.5 s clip at the
  top preset, 1920x1080 60 fps: ok, 30 frames, 3,307,732-byte AVI. `ffprobe`
  reads the tour clip as `mjpeg` 640x360 30/1 fps 45 frames 1.500 s and the
  probe as `mjpeg` 1920x1080 60/1 fps 30 frames 0.5 s; `ffmpeg` decodes both
  files with exit code 0 and no errors (the tour clip yields 31,104,000 raw
  RGB bytes = 45 * 640 * 360 * 3).
- Web builds cannot render video: `HighlightRenderer.is_web()` is true and
  `validate_clip(..., is_web=true)` returns the reason "Video rendering is not
  available in the web version. Use Save Replay to download the replay file
  instead." The Render Clip button shows that message instead of rendering.

### Save Replay: keep a copy or share the file

- Desktop: Save Replay (viewer) and Save Replay Copy (Replays menu) write a
  byte-identical copy straight into `Documents/SnowballStreet/Replays`
  (`ReplayStore.exports_dir()`, with `user://exports` as fallback) through
  `ReplayStore.save_copy_export(src, data)` and `save_copy_export()` /
  `copy_replay(src, chosen_path)`. There is no save-file dialog, so the
  action fits D-pad + A/B (the old dialog needed mouse or typing). That copy
  is never touched by the 30-day cleanup, and it can be shared with other
  players (they put it in their `replays` folder and it shows up in their
  Replays menu). The screen shows the export folder path; no delete or expiry
  applies to the copy.
- Web: the same button reads the replay bytes and calls
  `JavaScriptBridge.download_buffer(bytes, filename, "application/octet-stream")`
  so the browser downloads the `.res` file to the player's computer.
- Replays menu (`scenes/menus/replays_menu.tscn`,
  `scripts/menus/replays_menu.gd`, `class_name ReplaysMenu`): lists the
  saved replays with map, mode, date, duration, Solo/MP, shows the selected
  replay's metadata, auto-delete date and highlights, and has Watch Replay,
  Save Replay Copy, Delete (immediate, removes the file), Open Replays Folder
  (desktop only; hidden on web unless a test directory override is active),
  Back to Menu, and the 30-day note. Expired replays are deleted when the
  menu builds its list.

### Controller navigation in every menu

- `scripts/menu_input.gd` (`class_name MenuInput`) is a small node that menus
  attach to give their controls a clear controller ring:
  - `get_ring` (Callable returning the focusable controls in order; menus with
    changing contents return a fresh list each time) and `on_back` (Callable);
  - D-pad and left stick move through the ring with wrap-around. The stick
    has a 0.3 release / 0.55 press threshold, and focus changes only on the
    press edge, so holding the stick does not race through the ring.
  - A (`button_a`) confirms the focused button, on the pad and on its
    keyboard keys (X / K). When a pad press is still mapped to `ui_accept`
    the focused control handles it itself. If the player remapped `button_a`
    so it is no longer `ui_accept`, or presses its keyboard keys, MenuInput
    synthesizes a `ui_accept` press/release pair for the focused control, so A
    still works after remapping. Ctrl+Shift+A type remaps keep working for
    menus too. When a synthesized confirm opens another screen, the pending
    `ui_accept` release is sent before the node is disabled, so the action
    does not stay held.
  - B (`button_b`) calls `on_back`, on the pad and on its keyboard keys
    (Z / J): back out of the sub-menu, close the options window, hide the
    exit confirmation, leave the lobby, or return from the replay viewer.
  - Keyboard A / B keys are ignored while a LineEdit or TextEdit has focus,
    so X, K, Z, J and WASD still type into the name and session ID fields.
    Pad B still steps back out of a focused name/session field to its Type
    button. A Controls rebind field that is listening for a new input keeps
    pad presses too, so controller buttons can be bound
    (`KeyAssignmentWindow._input`,`MenuInput._rebind_field_capturing`).
  - A focused `HSlider` or `OptionButton` uses left/right to change its value
    or item instead of moving focus away, so options like volume, quality and
    the controller layout can be set with the controller alone.
  - It consumes the joypad event it handled, so Godot's built-in `ui_*`
    focus moves do not run a second time. It ignores input when its parent is
    hidden, when the focused control is gone or disabled, or when disabled
    itself (`enabled` / `set_enabled`) while a dialog or on-screen keyboard is
    open.
- Rings were added to: the main menu (7 buttons: Play Solo, Multiplayer,
  Mods, Replays, Options, Credits, Exit, plus the exit confirmation and the
  template Options/Credits window), the map picker (cards, mode buttons,
  Back), the Mods menu (rows, Play, Export .pck, Open Mods Folder, Back), the
  Replays menu (rows, Watch, Save Copy, Delete, Open Folder, Back), the
  multiplayer setup and lobby (name field, name Type button, turn toggle,
  Create Session, session field, session Type button, Join, Back, lobby
  map/mode/Start/Leave), the pause menu (Resume, Restart when shown, Options, Main Menu,
  Quit Game) and its options window, the replay viewer (and its render
  dialog), and the on-screen keyboard.
- Save Replay (Copy) no longer opens a `FileDialog`: both screens save to
  `Documents/SnowballStreet/Replays` directly, and a status label shows the
  saved path. (The `DialogBack` helper stays in the project for any other
  embedded dialogs.)
- Options tabs (`PaginatedTabContainer._input`): Select (Shift) switches to
  the next options tab and wraps around, so the tab bar no longer needs
  mouse clicks or extra shoulder buttons. The Controller tab hint shows it.
- The pause menu had a regression during integration: Godot's `start` action
  includes the keyboard Enter, so `_unhandled_input` closed the menu when
  Enter tried to confirm the focused button. Fixed: only joypad Start/B close
  the pause menu; keyboard Esc and Space/Enter go through the focused
  controls. Control hints in the menus say "D-pad: move • A / Enter: confirm
  • B / Esc: back".
- On-screen keyboard (`scripts/menus/onscreen_keyboard.gd`,
  `class_name OnscreenKeyboard`): the multiplayer setup name and session ID
  fields are in the controller ring (`FOCUS_ALL`), so keyboard players can
  reach them with Tab or the D-pad and type normally, including letters that
  are also game actions (Z, J, X, K, W, A, S, D): `MultiplayerMenu` leaves all
  keyboard keys to a focused LineEdit and calls Godot 4.7's `LineEdit.edit()`
  on `focus_entered` (focus from the ring does not start editing by itself),
  so typing works as soon as the ring lands on the field. Each field still
  has a **Type** button, and pad A on the focused field opens the same
  full-screen on-screen keyboard: A-Z, digits and SPACE _ - . for names, or
  A-Z and 1-9 (upper-cased, so typed lower-case letters become upper-case)
  for session IDs, plus DEL, CLEAR and DONE. The keys are a real 2D grid via
  `MenuInput.custom_move`: D-pad/stick left/right stay in the key row and
  up/down move one row (8 columns), A picks, B closes; it writes straight
  into the LineEdit and emits `text_changed`; closing it re-enables the
  lobby's MenuInput and puts focus back on the Type button. Pad B or Esc in
  a focused field steps back to the Type button instead of leaving the menu.
- Checked by acceptance: D-pad ring on the main menu (Play Solo -> Multiplayer
  -> Mods -> Replays, up to Mods), A opens Replays, B closes and restores
  focus to ReplaysButton, B opens the exit confirmation and B again cancels
  it; a standalone ring (two buttons + HSlider) moves with the D-pad, adjusts
  the slider with left/right, presses with A, and still confirms through a
  synthesized `ui_accept` when `ui_accept` was reduced to the Enter key;
  multiplayer setup starts focus on NameTypeButton; D-pad up focuses the name
  field and typing Z (also a game action key) appends to it; B and Esc in the
  field return focus to the Type button without leaving the menu; pad A on
  the focused field opens the on-screen keyboard on key A; the grid moves
  A -> I (down) -> J (right) -> B (up) and A types "B"; B closes it and
  returns focus to the Type button; the session keyboard turns "ab0c" into
  "ABC"; keyboard A / B (X / K and Z / J) work like pad A / B: X opens the map
  picker from Play Solo and does not leave `ui_accept` held, K confirms Next
  Mode in the picker, J cancels the picker and restores focus to Play Solo, K
  opens the Options window and Z closes it, Z cancels the exit confirmation,
  and X and Z still type in the focused multiplayer name field while it keeps
  focus; keyboard K types the focused on-screen keyboard key (A) and keyboard
  Z closes the keyboard and returns focus to the Type button.

### Xbox vs Nintendo A/B layout

- Godot numbers gamepad buttons by position: joypad button 0 is the bottom
  face button and 1 is the right face button. On an Xbox pad bottom = A and
  right = B; on a Nintendo pad (Switch Pro Controller, Joy-Con, many Switch
  pads) bottom = B and right = A. Without a swap, `button_a`, `button_b` and
  `ui_accept` feel inverted, which is why the player had to reassign buttons.
- `scripts/controller_layout.gd` (`class_name ControllerLayout`) holds
  `CustomSettings/GamepadLayout` = `auto` (default), `xbox` or `nintendo`
  (`get_layout()`, `set_layout()`, `layout_label()`). `is_nintendo_pad(name)`
  checks connected pad names for hints: nintendo, switch, joy-con / joycon,
  pro controller. In `auto`, `wants_nintendo_layout()` is true when a
  connected pad matches.
- `apply()` swaps joypad buttons 0 and 1 in every InputMap action that has
  them (`button_a`, `button_b`, `ui_accept`), and only those joypad events:
  keyboard bindings, D-pad, Start, Select and remapped non-face buttons stay
  untouched. It remembers snapshots of what it swapped, so it is reversible:
  switching back to Xbox or Auto restores the original buttons, and if the
  player replaces the events with their own remap, the layout notices and
  does not overwrite the remap. The layout is applied at startup, on every
  `joy_connection_changed`, and polled each frame by `Game` (`game_session.gd`)
  so plugging in a pad or changing the setting takes effect at once.
- Options -> **Controller** tab
  (`menuExamples/scenes/menus/options_menu/controller/controller_options_menu.tscn/.gd`,
  added to the Maaack options tabs as "Controller" before Audio and Video)
  shows the detected pads and offers Auto / Xbox / Nintendo buttons, saved to
  `CustomSettings/GamepadLayout`. Changing it applies live to menus and
  gameplay.
- Checked by acceptance: Nintendo pad names are detected and a non-Nintendo
  pad is not; Nintendo layout maps `button_a` to JOY_BUTTON_B (1),
  `button_b` to JOY_BUTTON_A (0) and `ui_accept` to 1; Xbox layout restores
  A (0) / B (1); Auto restores the default when no Nintendo pad is connected;
  key values are restored when the test ends.

### Mobile touch controls (only while playing on a mobile device)

- `scripts/mobile_controls.gd` (`class_name MobileControls`, a CanvasLayer)
  is a code-drawn touch HUD. The device check follows F1dg3t's GunSword
  project (`UI/mobile_controls.gd`, https://github.com/F1dg3tXD/GunSword):
  `OS.has_feature("mobile") or OS.has_feature("web_ios") or
  OS.has_feature("web_android")`, plus `OS.has_feature("web") and
  DisplayServer.is_touchscreen_available()` for a touch browser.
  `force_for_tests` and the `-- --mobile-ui` launch flag force it on for
  tests and a windowed preview.
- `Main` creates the overlay only on such a device, and every frame sets it
  active while the map is live: `state == PLAYING and not match_over and
  not pause_menu.is_open() and _potg_overlay == null`. Since round 8 it also
  switches to a result mode (`set_active(true, true)`) on a result screen
  that has no recap (all solo game overs, the tutorial complete screen and
  the end of a multiplayer match after the recap): result mode draws and
  hit-tests only the START button, so a touch player can always play again.
  It never appears in menus, the loading screen, the pause menu or during the
  Play of the Game, and it comes back when the pause menu closes.
  `set_active(false)` releases every action the overlay held, so the kid never
  keeps walking or throwing.
- Layout: bottom-left floating virtual joystick (dpad_left/right/up/down,
  radius scales with screen height), bottom-right B (throw / aim / homing) and
  A (crouch / jump / run) placed above the HUD homing gauge so the gauge never
  covers a button, top-right SELECT (help / mute / scoreboard) and START
  (pause, sent as a real `start` action event so Main and the pause menu see
  it). Multitouch is tracked per finger index (`InputEventScreenTouch` /
  `InputEventScreenDrag`), so one thumb moves while the other throws. Test
  hooks: `joystick_center()`, `joystick_radius()`, `button_center(id)`,
  `pressed_state(id)`, `is_active()`, `set_active()`, `is_result_mode()`,
  `force_for_tests`.
- Round 8 slide-to-A: a finger that lands on A or B can slide to the other
  button without lifting. The button the finger landed on (the anchor, for
  example B while aiming) stays held for the whole gesture; the other button
  (A) goes down while the finger is over it and is released when the finger
  slides back to the anchor or lifts. So one thumb can hold B + A (aim, then
  lob or strafe); lifting the finger releases both. `_slide_drag()` stores the
  slid-onto button per finger in `_slide_touches`; `_button_held_by_other()`
  keeps a button down while another finger still holds it.
- Checked by acceptance (forced mobile device): controls visible and active
  while playing; button positions; touching B presses `button_b`, releasing
  it releases; sliding a held B finger onto A presses A while B stays down,
  sliding back releases A only, sliding onto A again and lifting releases
  both, and the A-to-B slide works the same way; dragging the joystick
  right/up/down/left presses the matching D-pad action and releasing releases
  it; hiding the controls releases a held B; they hide when the pause menu
  opens and return when it closes; on the solo game over screen they stay on
  in START-only result mode and a touch on START plays again. The visual tour
  shows the overlay on the park gameplay screenshot.

### Web version differences

- No mods from user folders: `GameMaps.is_web()` is true on the web build,
  Mods menu hides Export .pck / Open Mods Folder, the host cannot start a mod
  map while a web player is in the lobby (and a web host cannot start a mod
  map at all), and a web client is refused by a lobby whose map is a mod.
  Built-in maps work as usual.
- No video rendering: `HighlightRenderer.is_web()` makes `validate_clip`
  refuse every render and the viewer shows the reason.
- Replays still record and save in the browser's storage (`user://replays`
  -> IndexedDB). Save Replay / Save Replay Copy downloads the `.res` file
  with `JavaScriptBridge.download_buffer` instead of opening a file dialog.
- The 30-day cleanup and the Replays menu work the same. Mobile web browsers
  with a touchscreen get the same touch controls as mobile apps.
- The Web build loads through the custom shell `html/shell.html`: "SNOWBALL
  STREET" and its subtitle, a small animated scene of one kid running down a
  snowy street while snowballs fly past him, a snowball-tipped progress bar,
  then a fade into the game; engine start errors show in the overlay.

### How it was checked

- `tools/compile_check.tscn`: 52 scripts, 0 failed (also loads every scene,
  including the new Replays menu, replay viewer, controller options tab and
  the earlier ones).
- `tests/acceptance_test.gd` grew from 836 to 1095 checks, 0 failed
  (headless, 0 script errors). New round 6 checks cover: everything listed
  under replays, highlights, viewer, controller layout, menu rings, on-screen
  keyboard, mobile controls and solo recap above, plus `AviWriter` structure,
  `validate_clip` rules, replays menu rows/save copy/delete/bounds and replay
  viewer load/cameras/scrub/fly/spectate/Mark In-Out/render validation. The
  round 6 audit fixes are covered too: a real RIFF walker over the AVI chunks
  (LIST sizes, 40-byte `strf` with `biSize = 40`, exact `movi` size, `idx1`
  offsets); negative and large yaw round trips; Play Clip stopping at the
  clip out point (0.2-0.8 s clip on a 4 s replay ends paused at 0.8 s);
  an expired replay deleted when the main menu starts; the name field
  reachable with the D-pad, typing Z in it (also a game-action key), B and
  Esc returning to the Type button without leaving the menu, pad A opening
  the keyboard, the 8-column key grid moving A -> I -> J -> B and typing "B";
  pad B closing the Save Replay file dialog while keeping the viewer open;
  pad B and Esc closing the Replays menu Save Copy dialog with the menu still
  open, navigation re-enabled and focus back on the Save button; mod
  fingerprint equality for a copied mod folder, a mismatch after an edit, an
  export round-trip through a mounted `.pck` and cleanup back to the project
  mod; and the client mod mismatch check (the host's fingerprint passes, a
  different one is refused with the "different version" message, built-in
  maps skip the check).
  Round-6 expectations for older checks were updated where the UI changed
  (7 main menu buttons, 5 options tabs with the Controller tab at index 2,
  hidden template tab 1, audio/video tab indices 3/4, pause options tabs).
- `tests/mp_test.gd` (two real WebRTC processes + late joiner) was updated
  for the full round 6 flow: first round ends -> every peer saves a replay
  (checked saved/loaded/events/highlights/30-day expiry) -> Play of the Game
  overlay on both peers (host broadcast and client) -> skip -> "RETURNING TO
  LOBBY" -> both land in `MultiplayerMenu` in the same session with the same
  roster and the "Back in the lobby!" notice -> host picks `mp_fort_bad`
  (both peers have a different version of that mod) -> start refused, both
  stay in the lobby with the "different version" message -> host picks
  `mp_fort` -> `.pck` transfer to the client (the installed pack's
  fingerprint matches the host's) -> second round starts on the mod map and
  syncs -> host leaves through the pause menu -> client gets the main menu
  and the lost signal. Results: host 149, client 134, late joiner 5 checks
  (288 total), 0 failed.
- `tests/visual_tour.gd` (windowed, 1280x720): 71 checks, 0
  failed, 31 PNGs plus one rendered highlight clip
  (`tour_highlight_clip.avi`, 1,117,078 bytes, 45 frames, 640x360 30 fps,
  1.5 s). New screenshots: main menu with the 7 buttons, Replays menu,
  Replays menu with a selected replay, replay viewer (Player camera, playing
  a highlight, Fly camera), mobile touch controls on the park match, solo
  game over with "Replay saved", and the Play of the Game overlay.
  The rendered AVI files are now checked with real video tools as well:
  `ffprobe` reads the tour clip as `mjpeg`, 640x360, 30/1 fps, 45 frames,
  1.500 s, and `ffmpeg -i clip.avi -f null -` decodes every frame with exit
  code 0 and no errors (the decoded raw RGB stream is 31,104,000 bytes =
  45 * 640 * 360 * 3). A separate windowed 1080p 60 fps render probe (0.5 s
  clip of the tour replay) produced a 30-frame, 3,307,732-byte MJPEG AVI;
  `ffprobe` reads 1920x1080, 60/1 fps, 30 frames, 0.5 s and `ffmpeg` decodes
  it with exit code 0. A small headless `AviWriter` probe (320x180, 30
  frames, 66,598 bytes) was also checked with `ffprobe` / `ffmpeg` the same
  way (30 * 320 * 180 * 3 = 5,184,000 decoded bytes).
  The screenshots were inspected: the first pass showed two layout problems,
  both fixed and re-checked: the Replays menu footer (Open Replays Folder) was
  cut off at 720 px and the replay viewer's subtitle/hint line overlapped
  the top bar, and the mobile B button overlapped the HUD homing gauge. After
  the audit fixes the tour was run again (71 checks, 0 failed, 31 PNGs); the
  multiplayer setup and replay viewer highlight screenshots were looked at
  again and are unchanged (the fixes were input behavior, not layout).
- Two independent audits ran: the first after the round 6 code commit and a
  second after its fixes (see section 18).

Not checked by a person: real hand play with an Xbox pad, a Nintendo Switch
pad or a phone (controller layouts, touch controls and the on-screen keyboard
were exercised with synthetic input events and a forced mobile flag); two
real PCs transferring a mod map over the internet (the mod transfer and the
same-id mod mismatch rejection ran between two processes on this PC through
the real WebRTC relay); a mod map that the host only has
as a `.pck` (the transfer test used a folder mod, which the host exports to
`.pck` first, and the pack bytes were sent as a `.pck`); a browser build
running the web paths (checked by code and the
`is_web` validation, not in a browser); and playing a rendered highlight AVI
in a GUI video player such as VLC (the files were checked with `ffprobe` and
`ffmpeg`, which read the header and decoded every frame without errors, but
were not opened in VLC or another media player window).

## 10. Seventh round: "99% Slop" subtitle, opening logo, fixes and itch.io media

The round 7 request: change the subtitle on the title screen main menu to
"99% Slop", run the project, take screenshots, and make media for the itch.io
page. All of it is in the working tree (nothing was committed or pushed).

**Main menu subtitle**

- `scripts/menus/snowball_main_menu.gd` sets the subtitle label to
  "99% Slop" when it builds the main menu (the script overrides the template
  label at runtime, so the scene file is not where the text comes from).
- `tests/acceptance_test.gd` checks the new subtitle and the opening logos.

**F1dg3t logo in the opening**

- `menuExamples/scenes/opening/opening.tscn` shows three logos in this order:
  the Godot logo, then the WebRTC logo, then the user's `res://F1dg3t.png`
  logo (about 7.0 s: 0.5 s start delay, 0.2 s fades, 1.6 s per logo, 0.5 s
  end delay; Space or Enter steps to the next logo, Esc skips to the main
  menu).
- `tools/compile_check.gd` now also scans `res://tools`, so the helper
  scripts in `tools/` get the same load check as the game scripts (57 scripts,
  0 failed).

**Fixes found while making the media**

- Replay viewer: the highlight name label in row 2 was squeezed out by an
  empty spacer and the text ran over the panel edge.
  `scripts/replay/replay_viewer.gd` no longer adds the spacer in row 2, so
  the highlight label gets the whole row.
- Replay playback: the snow puff burst timer called back into a freed lambda
  and printed "Lambda capture ... was freed" errors when a replay was
  scrubbed or ended. `scripts/replay/replay_playback.gd` now tags each burst
  with a `burst_id` and checks `is_instance_id_valid` before it calls back.
- Mods: `scripts/game_maps.gd` `_scan_project_mods()` listed `res://mods`
  with `DirAccess.open` only. Once any mod `.pck` is mounted (for example the
  `example_arena.pck` the user exported into the real mods folder), a game
  running from the project folder (Godot editor) no longer sees the loose
  project mod folders there. It now also lists the project `mods` folder on
  disk when the loose project file `res://project.godot` exists; an exported
  game keeps using the pack listing.
- Acceptance test isolation: the `Game` autoload scans the real user mods
  folder at start, before the test sets `user_mods_dir_override`, so the
  user's `example_arena.pck` shadowed the project mod and hid the temp test
  mods. The test now cleans its temp mods folder, scans again after setting
  the override and checks that the run ignores the real folder. The round 6
  UI checks also set the window to 1280x720 like the round 5 UI test does
  (the headless window starts at 948x502, which gives a 1359x720 expand
  canvas; the Replays menu footer and the touch checks assumed 1280).

**itch.io media (`itch/`)**

- `cover.png` (1260x1000): title, "99% Slop" subtitle, a framed gameplay
  crop of `shots/arena_aim.png` (Frozen Park, over-the-shoulder aim) and the
  footer line.
- `screenshots/01…13_*.png` (1920x1080): main menu ("99% Slop" + live AI
  backdrop), map picker (Infinite Run mode, "3 maps ready": mode row
  Infinite Run / Arena Survival / Tutorial and the Snowball Street, Frozen
  Park and Festival Plaza cards; the Training Yard and example mod cards are
  further right in the scrollable row), arena aim (Frozen Park), homing shot
  (top-down homing snow puff and trail, HUD "HOMING SHOT — CHARGING 5.7s",
  no caption), Tutorial level (Training Yard, step prompt), Play of the Game,
  replay viewer, Fly camera, Render Clip dialog, real two-player WebRTC lobby
  (session VILMV, Host F1dg3t and Snow Kid), Snowball Street, Festival Plaza,
  mobile touch controls. Round 8 added the tutorial shot and rebuilt the set.
- `trailer.mp4` (1920x1080, 60 fps, H.264 High + AAC stereo 48 kHz,
  limited-range BT.709, about -16 LUFS): opening, main menu, map picker, park
  arena survival (solo: aim, throw, homing shot), Play of the Game (from a
  one-player FFA match, see Capture tools), Replays menu and replay viewer
  (including Fly camera), real WebRTC lobby with the guest, Tutorial level,
  Infinite Run on Snowball Street and on Festival Plaza, end card. Captions
  are in a pill at the bottom of the frame, except "REPLAY VIEWER / FLY THE
  CAMERA" (top) and "NO SERVER • SHARE A 5-LETTER CODE" (header above the
  lobby); the title, menu and end cards have no caption. 0.35 s cross-fades
  between chapters.
- `gameplay.gif` (640x360, 15 fps, 5.4 s): cut from the park arena part of
  the same recording (over-the-shoulder aim, throw, homing snowball).
- `page.md` (page copy: short description, description, controls, how to play
  online, builds, credits, limits) and `README.md` (file list, upload
  checklist, how to regenerate).

**Capture tools**

- `tools/itch_media.tscn` / `tools/itch_media.gd`: capture driver with two
  modes. `shots` saves 17 PNGs at 1920x1080 (the shot fails if the image is
  not 1920x1080). `trailer` drives the full tour and writes
  `ITCH MEDIA MARK <name> frame=<n> t=<s>` lines to the log for the cut. It
  drives the real menus, sets match inputs, opens the viewer, uses the Render
  Clip dialog and prints `ITCH MEDIA done fails=0` at the end.
- `tools/itch_guest.tscn` / `tools/itch_guest.gd`: headless second game process
  ("Snow Kid"). It joins the host's session through the public tracker (no
  TURN relay: the TURN switch is off by default and the driver never turns it
  on), stays in the lobby and leaves when the lobby closes or `--stay` seconds
  pass. Only the lobby chapters are two-player; the street, plaza and tutorial
  runs in the trailer are solo, and the Play of the Game chapter is a
  one-player FFA match on Frozen Park started through the normal multiplayer
  match code (after round 8 replays and the recap exist only for multiplayer
  matches).
- `tools/itch_post.py`: copies the curated screenshots to `itch/screenshots`,
  cuts the raw AVI at the markers into 11 chapters with cross-fades, upscales
  each segment once from 1280x720 to 1920x1080 (Lanczos), converts the
  full-range BT.601 MJPEG to limited-range BT.709 `yuv420p`, normalises the
  audio to about -16 LUFS with a single-pass `loudnorm` and encodes H.264
  High / AAC. It also builds the GIF (shared palette) and the cover (Pillow,
  Open Sans), and exits with status 1 when a screenshot, the trailer, the GIF
  or the cover is missing.
- `tools/make_itch_media.sh`: one command that runs the shots mode, the
  trailer mode and `itch_post.py` with a temporary `XDG_DATA_HOME`, so the
  player's own settings, replays and highlights are never touched. `timeout`
  is used to cap each run when it is installed (it is optional).
  `tools/itch_media.gd` defaults `--out` to `user://itch_media_shots` because
  shots mode cleans its output folder and must never clean the curated
  `itch/screenshots`.

**Desktop capture notes**

- The desktop's tiling rules shrunk the Godot window to 960x540. The capture
  runs therefore go through `gamescope -W 1920 -H 1080 -w 1920 -h 1080 -r 60`,
  which gives the game its own 1920x1080 display (the shots are 1920x1080).
- Godot Movie Maker records at 1280x720 60 fps, so the 1080p trailer is an
  upscale of that recording, not a native 1080p render.
- The Replays menu screenshot shows the temporary capture folder
  (`/tmp/snowball_itch_media/replays/...`) as the replay path. It is kept out
  of the 13 page screenshots.
- `build/` (the Windows/Linux zips and `build/web/index.pck`) was exported
  before rounds 7 and 8: the `build/web` pack still has the old menu
  subtitle and none of the round 8 changes. Re-export fresh builds before
  uploading them to itch.io.

### How it was checked

- `tools/compile_check.tscn`: 58 scripts, 0 failed (the 58th script is
  `scripts/tutorial_director.gd`).
- `tests/acceptance_test.tscn` (headless): 1187 checks, 0 failed, 0 script
  errors. This includes the round 7 checks (opening logos, new subtitle,
  tests ignoring the real user mods folder) and the round 8 checks (solo
  runs record no replay and open no Play of the Game, the mobile result-mode
  START button restarts a solo run, the B-to-A slide holds both buttons,
  Tutorial mode and Training Yard map registry, and the seven tutorial steps
  from MOVE to LOB through to "TUTORIAL COMPLETE!" and Start).
- Media (round 8 rebuild): the trailer, GIF and cover were looked at on
  contact sheets (chapter starts, captions, the two-player lobby with Snow
  Kid, the tutorial step prompt). `ffprobe` reads `itch/trailer.mp4` as H.264
  High, 1920x1080, 60 fps, `yuv420p`, limited range, BT.709 + AAC LC 48 kHz
  stereo, 62.4 s, 35.3 MB; `ffmpeg` `ebur128` reads -16.9 LUFS integrated
  (range 8.1 LU). `itch/screenshots` holds 13 PNGs at 1920x1080,
  `gameplay.gif` is 640x360 / 15 fps / 5.4 s, `cover.png` is 1260x1000.
  The first rebuild showed the tutorial step panel over the map chip and the
  status panel; `GameHUD.set_tutorial_step()` now hides both in the tutorial,
  and the `tutorial.png`/`tutorial` chapter were inspected again in the
  second rebuild.
- `bash tools/make_itch_media.sh` was run end to end twice (exit 0 both
  times), with `ITCH MEDIA done fails=0` for the shots run and the trailer
  run in `/tmp/snowball_itch_media/{shots,trailer}.log`.

Not checked by a person: the trailer audio (measured only, not listened to),
real hand play of the game (and of the touch slide) on a phone or tablet,
the itch.io page with the files uploaded, and the web build (the one in
`build/web` is older than rounds 7 and 8).

## 11. Eighth round: no solo replays, mobile slide-to-A and the Tutorial

The round 8 request: (1) the replay system must not apply to single player
games, because on mobile the game got stuck in the recap state with no touch
buttons drawn; (2) the mobile UI needed a slide-to-A function so a finger
holding B can slide onto A and hold both buttons; (3) add a tutorial level.

**Solo runs record no replay and have no recap**

- `scripts/main.gd`: `_begin_replay_recording()` only creates a
  `ReplayRecorder` when `is_multiplayer`; `_finalize_replay()` and
  `_begin_potg_flow()` return early for solo runs. `_trigger_game_over()`
  shows `show_game_over(...)` without a replay or recap note and no longer
  starts the Play of the Game. Replays, highlights and the recap are
  multiplayer-only; the replay viewer, Replays menu and the   multiplayer Play of the Game flow are unchanged. The solo branches of the
  replay helpers (`_replay_players_meta`, `_replay_players_states`, the old
  enemy snapshot recorder and its ids) were removed; solo replays that were
  saved before round 8 still play in the replay viewer.
- The solo game over screen is the end state: "GAME OVER", "PRESS START TO
  PLAY AGAIN", no timer and no overlay to skip.

**Mobile controls: result-screen START and slide-to-A**

- The stuck state: `Main._process()` set `pad_live` false on GAME_OVER, so
  `MobileControls` hid every button while the result screen still needed
  Start. Now `Main` passes result mode on a result screen without a recap
  (solo game over, tutorial complete, and the end of a multiplayer match
  after the recap): `MobileControls.set_active(true, true)` draws and
  hit-tests only START, and `_touch_down` ignores the joystick area. Tapping
  START sends the `start` action event, which `Main` handles as
  `_start_new_game()` (or the pause menu on a multiplayer result).
- Slide-to-A in `scripts/mobile_controls.gd`: `_touch_drag()` now forwards
  drags of a finger that owns a button to `_slide_drag()`. A finger that
  landed on A or B (the anchor) keeps that button held while it slides onto
  the other button; the other button goes down while the finger is over it
  and releases when the finger leaves it. Lifting the finger releases both.
  `_slide_touches` holds the slid-onto button per finger index and
  `_button_held_by_other()` stops one finger from releasing a button another
  finger still holds. With B anchored, sliding onto A holds `button_b` +
  `button_a`: the kid aims, then strafes or lobs (Player reads A while B is
  held as strafe / lob), and lifting the finger throws the lob.

**Tutorial level: Training Yard map + Tutorial mode**

- `scripts/game_modes.gd`: new solo-only mode `TUTORIAL := "tutorial"`.
  `ALL` stays the six arena modes from `mods/ModHelp.txt`; new `KNOWN`
  includes Tutorial, and `SOLO_MODES = [infinite, arena, tutorial]`. The map
  picker's mode row cycles Infinite Run -> Arena Survival -> Tutorial; in
  Tutorial mode only the Training Yard card is enabled, and the Training
  Yard card is disabled in the other modes. After a mode change
  `_refresh_cards()` calls `_reveal_selected()`, which scrolls the card strip
  (`ensure_control_visible`) to the selected or first enabled card, so the
  last card (Training Yard) is in view in Tutorial mode. `display_name` "Tutorial",
  `short_name` / `round_title` "TUTORIAL", `required_features` =
  "any_spawn".
- `scripts/game_maps.gd`: `ORDER = [street, park, plaza, tutorial]`; the
  `tutorial` theme is "Training Yard" (types: `["tutorial"]`, bright winter
  sky, fixed cover mix). `modes_for_map()` loops `GameModes.KNOWN`, so the
  yard lists only `tutorial` and the three tournament maps still list the
  six arena modes.
- `maps/tutorial.tscn` is built by `tools/build_maps.gd` (the builder loops
  `GameMaps.ORDER`): a walled yard with a shoveled training lane, the start
  mat at FfaSpawn1 (0, 0, 8) facing down the lane, 8 FfaSpawns, a fixed
  cover layout (snowbank at (-2.6, 5.6) for the cover lesson, a fort, a
  second snowbank, a bench and a bin, all clear of the lane), and snowy
  pines, lamps and snowmen outside the walls. No hill, flags or team pads.
- `scripts/tutorial_director.gd` (`class_name TutorialDirector`, owned by
  Main): seven steps — MOVE (walk 2.5 m), JUMP, COVER (crouch next to the
  snowbank so `Player.is_protected()` is true), THROW (tap B), AIM (hold B,
  release), HOMING SHOT (double-tap B), LOB (hold B + A, release B). Main
  forwards `notify_jump()`, `notify_throw(mode, player.strafe_holding)` and
  `notify_target_down()`; the director shows each step on the HUD
  (`GameHUD.set_tutorial_step(step, total, title, text)`, a top-centre
  panel) and asks Main for passive practice targets
  (`_tutorial_spawn_target` + `Enemy.make_target(1)`): a passive rival kid
  stands still, never throws, faces the kid and goes down in one hit.
  `Main.tutorial_target_spot()` picks a spot in front of the kid with a
  clear ray to it, so a snowbank never blocks the lesson. Targets stay up
  when a step is cleared (a ball in the air can still knock its target out)
  and are removed on restart or when the next target step needs the yard
  clear.
- `scripts/main.gd`: `is_tutorial` flag; `_resolve_mode()` falls back
  through the solo modes a map supports; `_uses_arena_scene()` includes
  Tutorial; `_update_playing()` calls `_update_tutorial()` (no waves, no
  timer, no wave banner, no heart drops). `GameHUD.set_tutorial_step()` hides
  the map chip (its text is "TRAINING YARD • TUTORIAL") and the status panel
  (score line "TUTORIAL") so the step panel has the top of the screen to
  itself; the homing gauge stays. Completion shows "TUTORIAL COMPLETE!" with a "PRESS START TO PLAY
  AGAIN" prompt in GAME_OVER state; Start restarts the tutorial from step 1,
  and the pause menu Restart does the same.
- `scripts/hud.gd`: the tutorial panel (`_build_tutorial_panel`,
  `set_tutorial_step`, `clear_tutorial_step`) hides on `show_playing()`,
  `show_game_over()` and `show_match_over()`.
- `scripts/menus/map_picker.gd`: the Training Yard card gets its own preview
  (fence posts, snowbank, target post and yellow lane marks, `"scenery":
  "tutorial"` and `"center_style": "yard"` in `scripts/game_maps.gd`)
  instead of the street house-and-road picture.
- `scripts/enemy.gd`: `passive` flag + `make_target(target_hp)`; the passive
  branch in `_physics_process` keeps the kid standing and facing the player.

**Tools, media and docs**

- `tools/itch_media.gd`: the park arena chapter is solo gameplay only
  (solo runs have no replay or recap); the Play of the Game, replay viewer
  and Replays menu chapters now come from `_mp_recap_capture()`, a
  one-player FFA match on Frozen Park recorded through the normal
  multiplayer match code (won with the 10th KO, so the real replay is saved
  and the real recap opens). A new Tutorial chapter and shot were added
  (`_tutorial_run`), and `--out` defaults to `user://itch_media_shots`.
- `tools/itch_post.py`: 13 curated screenshots (new `05_tutorial`), trailer
  chapters `arena` (to the new `arena_end` marker) and `tutorial`, exit code
  1 when a screenshot, the trailer, the GIF or the cover is missing, imports
  moved to the top, and the dead `max_w` parameter and return removed from
  `draw_centered`.
- `tools/make_itch_media.sh`: `timeout` is optional (`run_game()` only adds
  it when `command -v timeout` succeeds; no empty array under `set -u`).
- `tests/visual_tour.gd`: the solo game over step now checks that no Play of
  the Game overlay opens and that no replay is recorded or saved, and saves
  `29_solo_game_over_result.png` (tour run in round 8: 72 checks, 0 failed).
- `itch/` was rebuilt from the round 8 build with
  `bash tools/make_itch_media.sh` (exit 0), and `itch/page.md`,
  `itch/README.md`, `DOCUMENTATION.md` and `README.txt` now describe the
  tutorial, the touch slide, the result-screen START button and the
  multiplayer-only replays.


## 12. Ninth round: editor-only debug shapes, ignored itch folder, macOS

The round 9 request: (1) add the itch folder to the `.gitignore`; (2) hide the
"spawn" and entity debug shapes that are intended for the map editor — they
must not be visible in the game, but must stay visible in the editor as debug
shapes; (3) redo the trailer and media, and say that the game is available
for macOS too (the owner plans to build that version as well).

**Debug shapes are editor-only**

- The map entity scenes in `ent/` carry editor markers: `FfaSpawn` and
  `TeamSpawn` have a `Pad` and a `Label` ("SPAWN", "RED SPAWN", "BLUE
  SPAWN"), `FlagPoint` has `Pole`, `Base`, `Cloth` and a `Label`, and
  `HillZone` has `Ring`, `Rim` and a `Label`. Before round 9,
  `Main._apply_entity_markers()` and `ReplayPlayback._apply_entity_markers()`
  showed the markers of the current mode during a match, so spawn pads, team
  pads, flag models and the hill ring were visible in the game and in
  replays (the trailer showed a floating "SPAWN" label in its replay part).
- Now `ent/ffa_spawn.gd`, `ent/team_spawn.gd`, `ent/flag.gd` and
  `ent/hill.gd` are `@tool` scripts. In the editor (`Engine.is_editor_hint()`)
  their `_ready()` returns after the debug look is applied, so the scene
  editor draws the pads, flags, hill ring and labels as debug shapes and they
  follow the exported values: a Blue `TeamSpawn` shows a blue pad with "BLUE
  SPAWN", a Blue `FlagPoint` a blue cloth with "BLUE FLAG" (the `team`
  setter refreshes the look when it is changed in the Inspector), and the
  `HillZone` ring and rim follow `radius`. In the running game and in replay
  playback `_ready()` sets up the entity and calls `hide_editor_markers()`.
  `set_markers_visible()` and the two `_apply_entity_markers()` functions were
  removed. The capture shapes and entity positions still do their gameplay
  job (spawns, flag capture, hill scoring); only the debug visuals are gone.
  `HillZone.apply_size()` now scales both `Ring` and `Rim` (the rim kept its
  authored 4.2 scale before when `radius` changed). `FlagPoint.apply_look()`
  still sets the cloth colour and the "TAKEN" label text for the editor and
  for tests, but the cloth is always hidden at runtime, so the `carried` flag
  is the state to read.
- `tests/acceptance_test.gd`: the map scene test checks that entity debug
  shapes are visible in the stored map scene; a new loop instantiates each of
  the four entity scenes, checks the markers are visible before `_ready()`
  (the editor view) and hidden after the node enters the tree; the TDM, KOTH
  and CTF tests check that team pads, the hill ring/rim/label and the flag
  cloth/label/pole are hidden in a running match (the old CTF checks that
  expected the cloth to be visible were changed to check `flag.carried`).
  Additional checks: Blue team spawn shows "BLUE SPAWN" with the Blue team
  colour, Blue flag shows "BLUE FLAG" and "BLUE FLAG (TAKEN)" when carried,
  and a hill with `radius = 6.0` scales both Ring and Rim to 6.0.

**itch folder ignored**

- `.gitignore` now lists `/itch/`. The page copy (`page.md`, `README.md`) and
  the generated media (screenshots, trailer, GIF, cover) stay in the working
  copy but are no longer tracked by git. `itch/` was never committed, so
  nothing is removed from the repository.

**macOS**

- The game is now listed for Windows (64-bit), macOS (Universal: Apple
  silicon and Intel) and Linux (64-bit), plus the web browser build:
  `tools/itch_media.gd` end card ("WINDOWS • MACOS • LINUX • WEB BROWSER"),
  the cover footer in `tools/itch_post.py`, `itch/page.md` (Builds),
  `README.txt` (with export commands and the macOS user data paths),
  `mods/ModHelp.txt` and `GameMaps.MOD_HELP_TEXT` (macOS mods path).
- `export_presets.cfg` gains a `macOS` preset (  `build/snowball_street_macos.zip`,
  Universal, ad-hoc signing, no notarization) and lists it in
  `[runnable_presets]`. `project.godot` enables
  `rendering/textures/vram_compression/import_etc2_astc` because a universal
  (arm64) export needs the ETC2/ASTC texture format; the project was
  re-imported with `--import`. Test export on this Linux machine:
  `godot --headless --path . --export-release "macOS" /tmp/mac_test.zip`
  exits 0 and writes a zip with `Snowball Street.app` (universal binary
  170,963,648 bytes, `Snowball Street.pck`, icons, the WebRTC framework and
  `_CodeSignature`). The macOS build was not run on a Mac (there is none
  here) and was not uploaded; the preset is ready for the owner's macOS build.
- First export check: the zip was 74,326,494 bytes and the pck 15,274,804
  bytes, because the export packed 14 `res://itch/*.import` files (the page
  screenshots and cover, about 4 MB) and `res://build/web` images. Fixed:
  `itch/.gdignore` and `build/.gdignore` were added (the media script keeps
  the `itch/` folder out of Godot's resource scan) and all four presets in
  `export_presets.cfg` use `exclude_filter="itch/*,build/*"`. New export
  check: exit 0, 0 stored files under `res://itch/` or `res://build/`, zip
  70,198,114 bytes, `Snowball Street.pck` 11,137,960 bytes.

**Trailer and media redone**

- `bash tools/make_itch_media.sh` was run again after the debug shapes were
  hidden and the platform line changed: 13 screenshots, trailer, GIF and
  cover in `itch/` (numbers in section 18). The new captures show no spawn
  pads, team pads, flags, hill ring or entity labels, and the end card and
  cover list macOS.


## 13. Tenth round: new subtitle "Malicious Compliance Covered in Snow"

The game jam page has a required rule: "AI must be part of the build". The
goal of this project is a game made fully by AI, so the subtitle now reads
"Malicious Compliance Covered in Snow". It was "99% Slop" from round 7; the
new line follows the jam rule on purpose, to the letter, while the game is
still covered in snow.

- `scripts/menus/snowball_main_menu.gd` sets the menu subtitle label
  (`SubTitleLabel`) to the new text. The template scene
  `menuExamples/scenes/menus/main_menu/main_menu_with_animations.tscn` has
  the same text for the editor preview; `scenes/menus/main_menu.tscn`
  inherits it.
- `tests/acceptance_test.gd`: the main menu subtitle check expects the new
  text; compile check 58 scripts, 0 failed and acceptance 1216 checks,
  0 failed.
- Media tools: `tools/itch_media.gd` puts the new subtitle on the trailer
  title card (font 40 px) and end card (font 34 px), and `tools/itch_post.py`
  puts it on the cover (`fit_font` bold, max width 980 px), so the longer
  line fits. `bash tools/make_itch_media.sh` was run again and rebuilt the
  13 screenshots, trailer, GIF and cover (numbers in section 18). The main
  menu screenshot (`01_main_menu.png`), the trailer title and end cards and
  the cover were inspected.
- Copy and docs: `itch/page.md` (short description, description opening and
  the "How it was made" heading; the short description is 116 characters,
  under the 120-character itch.io limit), `itch/README.md`, `README.txt` and
  the file table in section 17 name the new subtitle. The other "99% Slop"
  mentions in section 10 stay because they describe round 7.


## 14. Eleventh round: an indestructible training dummy in the Tutorial

The Tutorial first used passive rival kids as practice targets:
`Enemy.make_target(1)` made one that stood still, went down in one hit and
freed itself 1.05 s later. `TutorialDirector` kept those targets in a list
(`_targets: Array[Enemy]`) and walked it when a new target step started and
when the LOB throw finished the tutorial. After a thrown snowball knocked a
target out, the list still held the freed object: the cast in
`TutorialDirector._remove_targets()` then failed with "Trying to cast a freed
object" (the stack ran `notify_throw()` -> `_advance()` -> `_remove_targets()`
on the LOB throw). The fix removes that failure class: the Tutorial now uses
one training dummy that cannot die.

- `scripts/training_dummy.gd` (new, `class_name TrainingDummy`, `Node3D`): a
  snowman-style target dummy on a wooden post with a painted red bullseye,
  crossbar arms, scarf, hat and a ground shadow, built from `GameVisuals`
  primitives. It has no health pool: `take_hit(damage, dir)` accepts any
  damage and always returns true, adds to `hits_taken` and `damage_taken`,
  flashes and wobbles for a moment, and `is_knocked_out()` is always false.
  It turns to face the kid, lives in the `TrainingDummy.GROUP` group
  (`"training_dummies"`) and has a `StaticBody3D` (`DummyBody`) on the
  character layer 4, so the kid cannot walk through it. Only Main clears it,
  together with the other actors on a restart.
- `scripts/tutorial_director.gd`: the director moves one dummy instead of
  spawning and removing targets. `_place_dummy(distance)` asks Main for a
  clear spot (`tutorial_target_spot`) and creates the dummy on the THROW step
  (5 m) or moves the same dummy on the HOMING SHOT step (8 m); the dummy
  stays up for AIM and LOB and through the TUTORIAL COMPLETE screen.
  `restart()` only forgets the reference; it is kept as an untyped value and
  checked with `is_instance_valid` before any cast, so a dummy that Main
  freed during a restart is never touched. `notify_target_down()`,
  `_remove_targets()` and the unused `cleanup()` are gone. The THROW and
  HOMING SHOT step texts now name the training dummy.
- `scripts/main.gd`: `_tutorial_spawn_dummy(pos)` replaces
  `_tutorial_spawn_target(pos)` and adds a `TrainingDummy` to the `Actors`
  node; `_on_enemy_defeated()` no longer forwards tutorial target knockouts.
  The Tutorial never adds a rival kid to the `enemies` list. With no KOs the
  Tutorial score stays 0, so `_trigger_tutorial_complete()` calls
  `hud.show_match_over(..., show_score = false)` and the result screen no
  longer shows a `FINAL SCORE 00000` row (`scripts/hud.gd` keeps a reference
  to the `FINAL SCORE` caption and hides the caption and the number;
  `show_game_over()` shows them again and multiplayer results keep them).
- `scripts/snowball.gd`: solo snowballs hit the dummy through
  `TrainingDummy.GROUP` (body range 0.05 m to 2.1 m, the dummy's height) and
  splat on it. Homing uses `_valid_homing_target()` and
  `_pick_homing_target()` (which replaces `_pick_enemy_target()`): it chases
  the best valid target from the `enemies` and `training_dummies` groups, and
  a knocked-out or freed target counts as gone. Multiplayer homing (remote
  players) is unchanged.
- `scripts/enemy.gd`: the `passive` flag, the passive branch in
  `_physics_process()` and `make_target()` are removed; rival kids are only
  the real opponents again.
- `tests/acceptance_test.gd`: the tutorial test now checks the dummy. THROW
  places it in the `training_dummies` group with no rival kids in the yard
  and a solid `DummyBody` on layer 4; a real normal snowball hits it
  (`hits_taken` goes up, no KO, no score); 1.2 s later the dummy is still in
  the yard and the director still points at it; `take_hit(999999, ...)` adds
  the damage and never knocks it out; HOMING SHOT moves the same dummy 8 m
  ahead, the homing snowball locks onto it and hits it, and it is still
  standing; the LOB throw completes the tutorial with the dummy still in the
  yard and the result screen hides the FINAL SCORE row. After Start, the old
  dummy is cleared and the test plays the whole throwing sequence again with
  a fresh dummy, so the second run also completes at LOB.
- Copy: `README.txt` and `itch/page.md` now say the Tutorial is against a
  training dummy that takes any hit and never goes down. The screenshots,
  trailer, GIF and cover were not rebuilt: the tutorial capture in the media
  (`05_tutorial.png` and the trailer's tutorial chapter) shows the JUMP step,
  before the THROW step where the dummy first appears.
- Menu A / B keys (same round): the game actions A and B include the keyboard
  keys X / K and Z / J, but `MenuInput` only handled joypad events, so those
  keys did nothing in any menu (pad A / B and Enter / Esc worked).
  `MenuInput._handle_key()` now handles keyboard B keys (calls `on_back` when
  the screen has one) and keyboard A keys (synthesizes `ui_accept`, as for a
  remapped pad A), and ignores keys while a LineEdit or TextEdit has focus so
  X, K, Z, J and WASD still type in the multiplayer name and session ID
  fields. `set_enabled(false)` sends a pending synthesized `ui_accept` release
  so the action does not stay held when a confirm opens another screen.
  Acceptance adds 22 checks: keyboard A (X) opens the map picker from Play
  Solo and does not leave `ui_accept` held; keyboard A (K) confirms Next Mode
  in the picker; keyboard B (J) cancels the picker and restores focus to Play
  Solo; keyboard A (K) opens the Options window and keyboard B (Z) closes it;
  keyboard B (Z) cancels the exit confirmation; X and Z still type in the
  focused multiplayer name field and keep its focus; keyboard K types the
  focused on-screen keyboard key (A) and keyboard Z closes the keyboard and
  returns focus to the Type button. Compile check 59 scripts, 0 failed;
  acceptance 1263 checks, 0 failed.


## 15. Twelfth round: a custom web loading shell

The Web export used Godot's default HTML shell: a black page with a splash
image and a plain progress bar. The project now has its own shell for the
browser build, `html/shell.html`, and the Web preset in `export_presets.cfg`
points at it (`html/custom_html_shell="res://html/shell.html"`).

- The shell keeps everything the default Godot 4.7.2 shell does: the
  `$GODOT_URL` engine script, the `<canvas id="canvas">` game canvas, the
  `$GODOT_CONFIG` / `$GODOT_THREADS_ENABLED` boot code, the required Web
  feature check (with the service-worker reload for cross-origin isolation),
  the `engine.startGame()` download progress callback and the fatal error
  notice. It uses five Godot placeholders: `$GODOT_PROJECT_NAME`,
  `$GODOT_HEAD_INCLUDE`, `$GODOT_URL`, `$GODOT_CONFIG` and
  `$GODOT_THREADS_ENABLED`.
- The loading overlay uses the menu colors (navy panel, ice-blue border,
  white title, sunny-yellow subtitle) and shows "SNOWBALL STREET",
  "Malicious Compliance Covered in Snow", a rounded scene card, a yellow
  progress bar with a little snowball at its tip, a percentage, and the error
  notice (rose border, dimmed scene) when the engine fails to start. While
  the total download size is unknown the bar slides as an indeterminate
  strip and the percentage reads "…"; then it shows LOADING and the real
  percentage. When `startGame()` resolves the overlay fades out and is
  removed, and the engine's canvas takes over.
- The scene card is a 2D canvas drawing in plain JavaScript, with no images,
  fonts or external files: one kid in a red coat, navy pom-pom hat, yellow
  scarf and dark boots runs down a snowy street (houses, snow-capped pines,
  sidewalk, road with yellow lane dashes, falling snow) while five snowballs
  with puffy trails and speed lines fly past him from behind, some in front
  of him and some behind. The picture is a pure function of time
  (deterministic hashed layout, looping snowballs and a run cycle), it scales
  to the card size with the device pixel ratio, and with
  `prefers-reduced-motion` it draws one still frame instead of running the
  frame loop (and redraws that frame when the card changes size).
- `export_presets.cfg`: the Web preset's `html/custom_html_shell` now names
  `res://html/shell.html`. The new `html/` folder holds only the shell.
- `tests/acceptance_test.gd`: `_test_web_shell()` adds 22 checks: the shell
  file exists and is a full page; `export_presets.cfg` loads and the Web
  preset uses the shell; the shell keeps the five Godot placeholders, the
  engine script tag, the game canvas, `new Engine(GODOT_CONFIG)`,
  `engine.startGame()`, `Engine.getMissingFeatures()` and
  `installServiceWorker()`; the loading overlay has the progress bar and
  notice; the title and subtitle are shown; the 2D scene canvas, `drawScene`,
  `drawKid`, `drawSnowball` and the snowball list exist; the loop uses
  `requestAnimationFrame` and `prefers-reduced-motion`; `onProgress` drives
  the bar; the overlay fades and is removed after start; errors show the
  notice; and the shell has no `http://` or `https://` URLs.
- Input bindings now follow the committed `project.godot` (commit `b52af66`,
  made by the user after round 11): the `start` action is Enter, gamepad
  Start and Escape, and numpad Enter is no longer bound. The pause test used
  to check that Escape does not open the pause menu; it now checks that
  Escape opens the pause menu and a second Escape closes it again (the old
  check is replaced by two, so +1 net check; round 12 adds 22 web-shell
  checks and 1 net pause check: 1286 total). The Start row in the controls
  table now reads Enter or Esc.
- How it was checked: compile check 59 scripts, 0 failed; acceptance 1286
  checks, 0 failed; `--export-release "Web"` wrote the build to a temp
  folder (`index.html` is the custom shell with all placeholders filled and
  the favicon, touch icon and manifest injected in the head; the only export
  warning is the known missing `webrtc_native` wasm32 library). The exported
  build was served with cross-origin isolation headers and loaded in the
  Chromium browser on this computer: the engine downloaded with
  `crossOriginIsolated == true`, the loading overlay was removed, and the
  main menu appeared (the console only showed the known web `webrtc_native`
  GDExtension errors). The loading overlay was rendered from the exported
  HTML with a stub engine at 1280x720, 1920x1080, 740x360 and 390x844, and
  inspected on screenshots: the desktop, short landscape and phone layouts
  fit; the indeterminate bar, the 42% bar, the error notice, the running kid
  and the snowballs with their trails were checked. The animation itself was
  viewed in the browser on the live page; the screenshots used frozen times.

## 16. Thirteenth round: the rigged kid, the animation blend tree and low-end rendering

The kid was a pile of primitive capsules and spheres posed by code (`KidVisual`
built about twenty meshes; the throw arm was a rotated node and the crouch was
a scaled cylinder). This round replaces that with a real character asset,
gives every kid a skeletal animation blend tree and turns on the Godot 4.8
rendering features the game needs to run on weak hardware (a Raspberry Pi 400,
or more likely a Chromebook running the Android build in an emulator).

### The kid model (`models/kid.glb`, source in `src/`)

- The user upgraded the project to Godot 4.8-stable (their working-tree
  changes: `project.godot` `config/features` 4.8, `textures/streaming/enabled`,
  `occlusion_culling/use_occlusion_culling`, Blender/FBX import on Android and
  Web, plus regenerated `.import` files). All Godot work in this round used
  `/home/f1dg3t/.apps/Godot/Godot_v4.8-stable_linux.x86_64`
  (`4.8.stable.official.6b1d9928d`).
- The model is generated by Python scripts that run inside Blender 5.3.0 and
  now live in the new `src/` folder, which is in `.gitignore` (`/src/`):
  `src/kid_core.py` (mesh, six material slots, 25-bone `KidRig` armature,
  procedural skin weights), `src/kid_anim.py` (the eight actions),
  `src/kid_finish.py` (baked maps, final materials, studio camera and lights)
  and `src/build_kid.py` (entry point; writes `src/kid.blend`, `models/kid.glb`,
  `models/kid_textures/*.png` and `src/kid_stats.json`). The saved
  `src/kid.blend` was also opened in the live Blender window. An empty
  `src/.gdignore` stops Godot from importing or exporting the source folder.
- Look: late-Wii-style cartoon realism with Jak-and-Daxter squash and stretch:
  a kid in a puffer coat (fur hem, hood rim, cuffs, pockets, placket, toggles),
  snow pants, boots, two-wrap scarf with ribbon tails and pom ends, beanie
  with fur brim and fluffy pom-pom, big head with ears, sclera, iris,
  highlights, brows, button nose and smile. Mid poly: 3,930 vertices,
  4,280 faces, **7,728 triangles**.
- Six separate simple colour materials: `KidCoat`, `KidHat`, `KidScarf`,
  `KidTrim`, `KidSkin`, `KidDark`. The GLB's default colours are player
  palette 0 (`e63946`, `b5172b`, `ffd166`, `fff4e6`, `f6c8a8`, `2b3a55`).
- Skeleton: 25 bones: `Root`, `Hips`, `Spine`, `Chest`, `Neck`, `Head`,
  `PomPom`, `Clavicle_L/R`, `UpperArm_L/R`, `LowerArm_L/R`, `Hand_L/R`,
  `UpperLeg_L/R`, `LowerLeg_L/R`, `Foot_L/R`, `ScarfA1/A2`, `ScarfB1/B2`.
- Actions (30 fps, 75 channels each; loops have first frame == last frame):
  `Idle` (48 f loop), `Run` (20 f loop), `Crouch` (40 f loop), `Aim` (40 f
  loop: throwing hand cocked by the ear, other arm pointing forward), `Jump`
  (22 f one-shot: anticipation, launch, tuck, fall, landing squash), `Throw`
  (14 f one-shot overhand whip with follow-through), `Hit` (12 f one-shot) and
  `Knockout` (28 f one-shot ending flat on the back).
- Baked maps in `models/kid_textures/`: 512² Cycles bakes of the procedural
  surface detail: `kid_diffuse.png` (base-colour mottling),
  `kid_normal.png` (fur, quilting and fabric bump) and `kid_roughness.png`.
  All six GLB materials embed diffuse, normal and roughness maps, so the GLB
  works alone; the game's runtime materials use the streamed copies instead.
- Export: `models/kid.glb` (1,568,820 bytes) was written with the user's
  `Godot_GLTF` export preset
  (`~/.config/blender/5.3/scripts/presets/operator/export_scene.gltf/Godot_GLTF.py`).
  `src/build_kid.py` reads the preset with Python `ast` and passes its keys to
  `bpy.ops.export_scene.gltf`, skipping only keys Blender 5.3 no longer has
  (`at_collection_center`, `export_image_add_webp`,
  `export_image_webp_fallback`) and setting the file path and `use_selection`.
  The studio camera, lights and floor are not exported.

### Runtime: KidModel, streamed maps and the animation blend tree

- `scripts/kid_model.gd` (`KidModel`, new): instances `models/kid.glb` under a
  child `Model` node, finds the `Kid` mesh (6 surfaces), the `Skeleton3D`
  (25 bones) and the `AnimationPlayer` (8 clips), and sets the loop mode per
  clip in the blend tree (`Idle`, `Run`, `Crouch`, `Aim` loop; the rest hold
  or play once). It adds a `BoneAttachment3D` on `Hand_R` holding the
  snowball (radius 0.125), so the throw origin and the visible ball follow the
  skeletal hand, and sets `extra_cull_margin = 0.6` on the skinned mesh so the
  frustum culler does not pop during jumps.
- Painting: coat, hat, scarf and skin are plain colour `StandardMaterial3D`s
  (no diffuse texture; `albedo_color` from the palette, team colour or rival
  colour) with the baked normal and roughness maps; trim and dark keep the
  baked diffuse atlas (trim is tinted with the trim colour the caller passes).
  Materials are cached and shared by colour, and all
  kids share the one imported mesh resource; surface overrides are per
  `MeshInstance3D`.
- Godot 4.8 texture streaming:
  `models/kid_textures/kid_{diffuse,normal,roughness}.png` are imported with
  the new `streamed_texture_2d` importer (`type="StreamedTexture2D"`, outputs
  `.s3tc.stex` and `.etc2.stex`; `compress/normal_map=1` for the normal map)
  and load at runtime as `StreamedTexture2D`. `project.godot` turns on the
  streaming memory budget (`memory_budget_enabled=true`,
  `memory_budget_mb=128`) on top of the user's `textures/streaming/enabled=true`.
  Godot also extracts the GLB's embedded maps into `models/kid_kid_*.png` for
  the scene's own (un-overridden) materials.
- Animation blend tree (built in code by `KidModel`; an `AnimationTree` with
  an `AnimationNodeBlendTree` root, 16 nodes): `Idle <-> Run` (`Locomotion`
  blend from speed) -> `+ Crouch` (`Ground`, 1 while crouched) -> `+ Aim`
  (`AimBlend`, 1 while aiming or peeking) -> `ThrowShot`, `JumpShot`,
  `HitShot` one-shots (fired by `play_throw()`, `play_jump()`, `play_hit()`)
  -> `+ Knockout` (`KnockoutBlend`, 0 standing to 1 flat on the snow; the clip
  holds its last frame). `reset_anim()` aborts the one-shots and returns to
  Idle.
- `scripts/kid_visual.gd` now only assembles `Visual` -> `KidModel` plus the
  flat ground shadow and returns `visual`, `shadow`, `held_snowball`,
  `meshes` and `animator`. `scripts/player_pawn.gd` exposes `drive_anim(move,
  crouch, aim)`, `play_throw()`, `play_jump()`, `play_hit()`,
  `set_knockout()`, `reset_anim()` and `part_color(part)`. The old primitive
  pose variables (`throw_arm`, `_bob_phase`, `_hit_flash`, `_knock_side`,
  `stagger_side`) were removed with the primitive kid.
- `scripts/player.gd`: `_animate` feeds the blend tree (move amount from
  speed, crouch, aim) instead of bobbing, scaling and rotating an arm; the
  jump starts the Jump one-shot; throws, hits and knockout call
  `play_throw()`, `play_hit()` and `set_knockout(1.0)`. Yaw, a small speed
  lean, the jump arc height, shadow shrink, blink, aim dots and the held-ball
  visibility stay in code.
- `scripts/remote_player.gd`, `scripts/enemy.gd` and `scripts/menu_battle.gd`
  drive the same blend tree: remote kids mirror the local kid from synced
  state (Jump one-shot on the rising edge), rivals use Idle/Run/Aim/Throw/Hit/
  Knockout with their own palette and skin tone, and the menu diorama kids
  wind up in Aim, fire the Throw one-shot and fall with Knockout when hit.
  Rivals are recoloured copies of the same GLB, not separate models.

### Godot 4.8 low-end rendering (Raspberry Pi 400 / Chromebook Android emulation)

- Texture streaming (above): the first project textures on the new
  `StreamedTexture2D` path, with a 128 MB budget for low-memory devices.
- Mobile renderer: `project.godot` sets
  `renderer/rendering_method.mobile="gl_compatibility"`, so Android and other
  mobile devices use the Compatibility renderer (OpenGL ES 3) while desktop
  keeps Forward+. On mobile, `Main._apply_low_end_defaults()` also turns MSAA
  off, snow particles drop from 280 to 150 and the sun shadow range from 55 m
  to 38 m; the main-menu diorama (`MenuBattle`) drops MSAA and snow particles
  (150 to 90) too. Note: Godot 4.8.0 prints "Texture streaming is not supported
  with the Compatibility renderer" — on Compatibility (Android override, Web,
  Raspberry Pi 400) the streamed maps load as ordinary textures; desktop
  Forward+ (and the Mobile renderer, if `rendering_method.mobile` is set back
  to `mobile`) use the streaming path.
- Frustum culling: Godot culls every instance against the camera; the kid
  mesh has an extra cull margin so animated squash and stretch stays inside
  the culling box, and the GLB importer generates LODs for the mesh
  (`meshes/generate_lods=true`).
- Distance culling: `StreetWorld._apply_scenery_ranges()` sets
  `visibility_range_end = 95 m` with a 15 m fade (`FADE_SELF`, so the fade
  starts at 80 m) on every geometry instance of a streamed segment, while the
  lane still streams 150 m ahead.
- Occlusion culling: the user enabled
  `rendering/occlusion_culling/use_occlusion_culling`.
  `MapProps.build_house()` adds an `OccluderInstance3D` (`HouseOccluder`) with
  a `BoxOccluder3D` (5.5 x 4.7 x 4.9 m) matching the solid house; streamed
  houses are named `House_L` / `House_R`, and houses saved in map scenes get
  the same occluder in `Main._load_arena_scene()`.
- Shadows: the sun uses two shadow splits (the old default was four) with a
  55 m range in matches (`DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS`), 38 m
  in the menu diorama, so the shadow pass covers the play area, not the whole
  street.
- Not checked: the target hardware was not available here (no Raspberry Pi
  400, no Chromebook), so frame rate and memory were not measured. Godot 4.8
  export templates are not installed on this computer (only 4.6.1 and 4.7.2
  are), `export_presets.cfg` has no Android preset and no emulator AVD is set
  up, so an Android build was not exported or run in an emulator. ETC2
  textures are already enabled in the project
  (`rendering/textures/vram_compression/import_etc2_astc=true`).

### Tests

- `tests/acceptance_test.gd` has a new `_test_kid_model()` block (41 checks):
  `models/kid.glb` exists and loads; the three baked maps exist and import as
  `StreamedTexture2D`; the GLB has the 25-bone skeleton (with hand, head and
  foot bones), all 8 actions, the 6 named colour materials and embedded
  baked maps; texture streaming is on with the 128 MB budget; occlusion
  culling is on; the mobile renderer is `gl_compatibility`; a built house
  carries a `BoxOccluder3D`; a built street segment sets 95 m visibility
  ranges with `FADE_SELF` on all geometry and its houses carry occluders;
  `PlayerPawn` builds the rigged `KidModel` with 6 surfaces; the
  `AnimationTree` blend tree is active and has `Locomotion`, `Ground`,
  `AimBlend`, `ThrowShot`, `JumpShot`, `HitShot` and `KnockoutBlend`;
  `drive_anim` sets the Locomotion, Ground and Aim blends, `set_knockout`
  sets the Knockout blend and `reset_anim` returns to Idle; the coat is a
  plain palette colour material; palette materials use the streamed normal
  and roughness maps; trim keeps the baked (streamed) diffuse plus normal and
  roughness; every surface gets a runtime material; `apply_palette` and
  `apply_team` repaint the parts; a rival uses the same rig, its own palette
  coat and skin tone material, the shared mesh resource and a different coat
  material.
- The old primitive-kid colour checks (multi-peer block, TDM block and
  `tests/mp_test.gd`) now read `PlayerPawn.part_color()` and
  `KidModel.surface_material("KidCoat")` instead of `Pawn/Visual/Body`
  `material_override`.
- The arcing-throw-over-cover check uses a 0.10 aim pitch (was 0.23): the Aim
  pose now holds the throwing hand up by the ear (about 1.23 m), so the arc
  starts higher and further back; at 0.23 the ball passed over the rival's
  head, at 0.10 it clears the 1.06 m cover and lands on the rival.
- `bash tests/run_mp_test.sh` also ran on Godot 4.8 (its default `GODOT` now
  points at the 4.8 binary): host 149, client 134 and late joiner 5 checks
  (288 total), 0 failed, `MP TEST PASSED`. Its remote-kid colour check now
  reads `KidModel.surface_material("KidCoat")`.

## 17. Fourteenth round: the kid model remake (fused sculpt meshes, new UVs, looping clips)

The user was not happy with the round 13 kid: it looked like assembled
primitive shapes, its UVs were poor, and looping clips did not loop
correctly in Godot. This round remakes the model with the new Blender agent skills
(`~/.agents/skills/`: `blender-director` for the production brief,
`blender-modeler`, `uv-workflow`, `rigging`, `animation`, `materials`,
`texture-workflow`, `godot-export`, `realistic-style`, `qa-review`) into a
cohesive, slim, Wii-era semi-realistic kid (No More Heroes 2 style).

### Source and pipeline (`src/`, git-ignored)

- `src/PRODUCTION_BRIEF.md` is the production brief (`blender-director`) with
  the checked pipeline list.
- Scripts: `src/kid_mesh.py` (geometry builders, sculpt displacement, BVH
  source index, voxel remesh, smooth, decimate, Smart UV Project, UV packing
  and texel-density stats), new `src/kid_parts.py` (all source parts),
  `src/kid_core.py` (group sculpting, UVs, weights, face shape keys, armature,
  `build_all()`), `src/kid_finish.py` (vertex paint, 1024 bakes, tinted final
  materials, studio, save, export, GLB inspection), `src/kid_anim.py` (clips
  with loop flags), `src/build_kid.py` (entry point) and `src/kid_review.py`
  (Cycles review renders, not part of the build). The build is one command:
  `blender --background --factory-startup --python-exit-code 1 --python src/build_kid.py`
  (about 6 seconds) and writes `src/kid.blend`, `models/kid.glb`,
  `models/kid_textures/*.png` and `src/kid_stats.json`.
- Fused remeshed groups: `coat` (torso + hood + collar + sleeves + pockets),
  `pants` (pelvis + legs), `boot_R/L` (shaft + cuff + foot + sole + toe +
  heel), `mitten_R/L` (hand + thumb), `scarf` (two wrap coils + knot + both
  tails + pom ends), `skull` (head loft + neck + nose + wings + brow ridges +
  eye rims + ears + chin + lips) and `hat` (cuff + slouched crown). Each group
  is built from closed smooth source forms, voxel-remeshed and smoothed into
  one continuous surface, displaced with cloth folds / knit / leather creases
  / lip crease / nostrils, then a copy is decimated to the game mesh.
- Shells with parametric UVs (not remeshed): fur trims (hem, cuffs, hood rim,
  hat band), placket, three horn buttons, pom-pom, seven fringe locks,
  sideburns, side hair, five nape locks, eyeballs, irises and eye sparkles.
- Two skinned meshes: `Kid_Body` (12,528 triangles: coat, trousers, boots,
  mittens, scarf and the body shells) and `Kid_Head` (6,372 triangles: skull,
  face, ears, beanie, fur band, pom-pom, hair, eyes) with three facial blend
  shapes `Blink`, `Smile` and `Angry`. Total 18,900 triangles, 9,522 verts.
  The high-poly bake sources (147,572 + 89,044 triangles) stay in the blend in
  the hidden `COL_HighPoly` collection and are not exported.
- UVs: Smart UV Project (66 degrees, 64 for the skull) on each remeshed low,
  parametric UVs on the shells, then multi-object Average Islands Scale and
  Pack Islands (rotate, 0.007 margin). Texel density is uniform: body
  363 px/m (std 26), head 362 px/m (std 38) at 1024, 42% atlas fill (was a
  few stretched seam unwraps with 0.18-989 px/m spread before).
- Materials and paint: the six source materials read a per-vertex
  `DetailCol` paint (RGB albedo, A roughness) painted per sculpt-group label
  (so shells never steal skin labels): soft cloth shading and folds on the
  coat, knit ribs on the hat and scarf, fur mottling, placket stitching,
  trousers shading, leather boots with tan laces, brown hair strands,
  blue-gray irises with pupils, sclera, eyebrows, lash lines, nostrils, lips,
  mouth line and cheek blush. High-to-low Cycles bakes at 1024² write
  `kid_diffuse.png`, `kid_normal.png` and `kid_roughness.png` (4 samples,
  4 px margin, both high/low pairs share one atlas). All six GLB materials
  use the atlas: diffuse is multiplied by the default palette 0 colour
  (`e63946`, `b5172b`, `ffd166`, `fff4e6`, `f6c8a8`; white for `KidDark`,
  which stores full colours: navy trousers, brown leather boots, hair, brows,
  lashes, eyes and buttons) with the baked normal and roughness maps, so the
  GLB shows a properly coloured kid on its own (`baseColorFactor` exported).
- Rig: the same 25 bone names and hierarchy as round 13, rest positions fitted
  to the slimmer mesh (height 1.72 m with the pom-pom). Procedural weights
  from the source label and position (torso chain; sleeve elbow/wrist blends;
  hips/upper leg/knee blends; boots foot/lower leg; mittens hand/forearm;
  fur cuffs; scarf tails along ScarfA1/A2 and ScarfB1/B2; pom-pom on PomPom;
  head blend Chest/Neck/Head), normalised to at most 4 influences.
- Loop flags: the looping clips are named `Idle_loop`, `Run_loop`,
  `Crouch_loop` and `Aim_loop`; every action sets Manual Frame Range
  (`use_frame_range=True`, frame 1 to the last key) and the looping actions
  also set `use_cyclic=True`. Godot 4.8's glTF importer treats names that
  begin or end with `loop`/`cycle` as linear loops and strips the suffix, so
  the imported clips are `Idle`, `Run`, `Crouch`, `Aim` with
  `Animation.loop_mode == LOOP_LINEAR`, and `Jump`, `Throw`, `Hit`,
  `Knockout` stay `LOOP_NONE` (verified by `--import` probe and the
  acceptance test).

### Godot side

- `models/kid.glb` (3,299,440 bytes): `KidRig` with 25 joints, `Kid_Body`
  (4 surfaces: coat, scarf, trim, dark), `Kid_Head` (4 surfaces: hat, trim,
  skin, dark; 3 morph targets), 6 materials `KidCoat`, `KidHat`, `KidScarf`,
  `KidTrim`, `KidSkin`, `KidDark`, and 8 animations (names in the GLB carry
  the `_loop` suffix). Embedded images are the three 1024² PNG bakes.
- `scripts/kid_model.gd` (`KidModel`) now finds both meshes, indexes every
  surface across them (`_surface_index` maps a material name to a list of
  every `[mesh, surface]` that uses it, because `KidTrim` and `KidDark` exist
  on both meshes), sets the 0.6 cull margin on both, and overrides all eight
  surfaces with `_tinted_material()`: the streamed diffuse atlas tinted by
  `albedo_color` plus the streamed normal and roughness maps. The material
  resources are named after the material (`KidCoat`, ...) and shared through
  the cache. The blend tree
  is unchanged (`Locomotion`, `Ground`, `AimBlend`, one-shots, `KnockoutBlend`)
  and plays the imported clips `Idle`, `Run`, `Crouch`, `Aim` as linear loops
  and `Jump`, `Throw`, `Hit`, `Knockout` without looping. `meshes` holds both
  meshes, so the rival knockout fade applies to the head as well. The
  primitive-kid and palette-only material code is gone.
- `models/kid_textures/*.png` were re-imported with the Godot 4.8
  `streamed_texture_2d` importer (`compress/normal_map=1` for the normal map,
  S3TC/BPTC and ETC2 outputs, `StreamedTexture2D`), replacing the round 13
  512² maps; `models/kid_kid_*.png` are re-extracted by Godot for the GLB's
  own materials.

### Checks

- Build: `BUILD_EXIT 0`; UV stats body `td_mean 363.5, std 25.7`,
  head `td_mean 362.5, std 37.9`; GLB inspection: 2 meshes (4 + 4
  primitives), 3 morph targets, 25 joints, 8 animations, 3 embedded images,
  18,900 triangles.
- Godot `--import`: exit 0; `res://tools/compile_check.tscn`: 60 scripts,
  failed=0.
- `tests/acceptance_test.gd` was updated for the two-mesh model, tinted atlas
  materials, loop modes, separate body/head meshes and facial blend shapes.
  It checks all 8 surfaces on both meshes have a runtime override whose
  albedo, normal and roughness textures are `StreamedTexture2D`, and that a
  custom trim colour reaches both the body and the head `KidTrim` surfaces
  (an earlier `_surface_index` keyed only by material name let the head entry
  overwrite the body entry, so body `KidTrim` and `KidDark` surfaces had no
  override; a review found it and it is fixed):
  `ACCEPTANCE checks=1333 fails=1` — the only failure is the pre-existing
  `heart model RigidBody is frozen with physics off` check from round 12;
  every kid-model check passes, including the arcing throw over cover with
  the new skeleton and the 0.10 aim pitch.
- `bash tests/run_mp_test.sh`: host 149, client 134, late joiner 5 checks
  (288 total), 0 failed, `MP TEST PASSED`.
- Visual check: Cycles review renders (front, three-quarter, side, back, face
  close-up, run/aim/throw/jump/crouch poses) and an in-engine Godot windowed
  capture of `KidModel` with palette 0 and palette 2 (teal) confirmed the
  tinted materials, skinning and face read correctly in Godot.
- Not checked: the look is judged from these renders only; the earlier
  hardware limits still hold (no Raspberry Pi 400 / Chromebook, no Godot 4.8
  export templates, no Android emulator).

## 18. Fifteenth round: the kid rebuilt from clean quad parts with real materials, baked down

The user said texture painting was not the way to go, that the round 14
topology was even worse than round 13, and imported a reference character as
the collection `Travis TouchdownExample` into `src/kid.blend`: "make the model
using materials on separate parts that get baked down like how the example was
done."

### What the example showed

The imported `Travis TouchdownExample` collection holds 18 objects of the No
More Heroes: Heroes' Paradise Travis model (an A-pose 84-bone armature plus
separate outfits: `Travis_UpperJacketShirt` = 3,988 triangles with 4 material
slots, `Travis_UpperShirt`, `Travis_UpperHandsNoGlove`, `Travis_LowerJeans1-5`,
`Travis_UpperGlasses`, `Travis_LowerBeltPouches`, ...). Every garment or body
part is its own mesh, and every part has its own real material with its own
texture map (`TRV001_fce_C.png` for skin/face, `TRV001_eye_C.png`,
`TRV001_jkt01_C.png`, `TRV001_jns01_C.png`, `TRV001_gls01_C.png`, ...). There
are no vertex colours and no per-vertex painting anywhere. The example is a
clean kit of separate parts, each with a material, and the textures are
baked/delivered per part.

### The new pipeline (`src/`, git-ignored)

- `src/kid_quads.py` (new): the quad mesh toolkit. `ring()` builds horizontal
  superellipse rings; `loft()` stacks them; `arc_rows()` / `sweep()` sweep
  rings along a path with parallel-transport frames; `torus()` builds quad
  rings; `quad_sphere()` makes an all-quad sphere from a subdivided cube with
  six box-projected UV patches. Every grid is emitted with a metric UV layout
  (u around the rings, v along the length in metres), so each loft is a
  rectangular, zero-stretch UV grid with the seam on the hidden back/inner
  side. `apply_subsurf()` rounds the garment cages with Catmull-Clark while
  keeping quads; `recalc_normals()`, `validate()`, `uv_stats()` and
  `pack_all()` complete the toolkit.
- `src/kid_parts.py` (rewritten): 91 parts, each a closed clean quad mesh with
  one target material class and one real source material. Coat: torso loft
  (11 rings), two 8-ring sleeve sweeps with an elbow loop, hood quad sphere,
  two pocket pads, fur hem ring, fur cuffs, hood fur arc, placket sweep, three
  horn buttons. Trousers: pelvis loft and two 9-ring leg sweeps with knee
  loops. Boots (each): shaft loft, fold-over cuff, foot sweep heel to toe,
  flattened sole slab, four lace sweeps. Mittens with thumbs. Scarf: two wrap
  loops, knot, two flat hanging tail sweeps, two pom-poms. Head: skull loft
  (12 rings, 16 segments, one subdivision), neck, nose sweep + two alae, ears
  with inner ear, eyeballs, irises, pupils, sparkles, upper and lower eyelid
  arcs, upper lash arcs, eyebrow sweeps, upper and lower lips, mouth line, six
  fringe locks, two sideburns, two side-hair locks, five nape locks, beanie
  cuff + slouched crown, hat fur band, pom-pom.
- UVs: every part keeps its metric grid UVs; one multi-object Average Islands
  Scale + Pack Islands (rotate, 0.006 margin) packs all 91 parts into one
  0..1 atlas: body mean 450 px/m (median 439, std 53), head mean 455 px/m
  (median 440, std 78), 70% atlas fill.
- Source materials (`make_source_materials()` in `src/kid_finish.py`): 23
  real Principled materials, one per kind of surface: `Src_CoatWool` (red
  twill, neutral detail), `Src_FurTrim`, `Src_Mitten`, `Src_PomPom`,
  `Src_KnitScarf`, `Src_KnitHat`, `Src_Placket`, `Src_Skin`, `Src_EarInner`,
  `Src_Lips`, `Src_EyeWhite`, `Src_EyeSparkle` (neutral, tinted at runtime)
  and full-colour `Src_Button`, `Src_Trouser` (navy twill), `Src_BootLeather`,
  `Src_BootSole`, `Src_Lace`, `Src_Iris`, `Src_Pupil`, `Src_Hair`, `Src_Brow`,
  `Src_Lash`, `Src_MouthLine`. Each has procedural noise/wave colour and bump
  networks plus its own roughness; tinted materials multiply their neutral
  detail by a `Tint` RGB node set to the palette 0 colour for lookdev.
- Bake down (`bake_source_materials()`): one temporary joined copy of all
  parts (`Kid_BakeSource`) carries all 23 source materials. Cycles bakes at
  1024 with margin 6: DIFFUSE colour (every `Tint` node is set to white for
  the bake, so tinted parts store neutral luminance and `KidDark` parts store
  full colour), ROUGHNESS, NORMAL (all material bumps and waves baked into the
  tangent-space map) and AO (distance 0.28 m). The diffuse is multiplied by
  `0.68 + 0.32 * AO^0.6` in linear space for contact shadows under hood,
  scarf, chin and fur. The three maps are written as PNGs into
  `models/kid_textures/kid_{diffuse,normal,roughness}.png` (1.0 MB, 2.1 MB,
  0.16 MB). The six final materials `KidCoat`..`KidDark` are then built exactly
  as before: diffuse atlas multiplied by the default palette colour plus the
  baked normal and roughness maps.
- Rig, weights and shapes (`src/kid_core.py`): same 25-bone `BONES` list and
  rest pose. Each part carries a weight label (`torso`, `sleeve_R/L`,
  `cuff_R/L`, `mitten_R/L`, `scarf_wrap`, `knot`, `tailA/B`, `pomA/B`,
  `pelvis`, `leg_R/L`, `boot_R/L`, `skull`, `neck`, `head`, `pompom`) and the
  weights are written per part before joining (max 4 influences, normalised);
  joined vertex groups merge by bone name. `Blink`, `Smile` and `Angry` are
  added to every head part: Blink rotates the upper lids and lashes about 70
  degrees down around the eye centre (lower lids 15 degrees up, brows dip
  6 mm); Smile lifts and widens the mouth corners (left corners move 5 mm to
  the left, right corners 5 mm to the right, up 8.5 mm at the outer ends);
  Angry drops and pulls in the inner brows, pulls the mouth corners 2.5 mm
  outward and 3 mm down, and narrows the upper lids 10 degrees.
- Blend structure (`src/kid.blend`): `COL_Geo` holds the rigged `Kid_Body` and
  `Kid_Head` with the baked `Kid*` materials (visible, animated); `COL_Source`
  holds the 91 separate parts with their real `Src_*` materials and clean
  quad topology (hidden by default, switch it on to inspect or edit parts);
  `COL_Lookdev` holds the camera, lights and snow floor. The old voxel-remesh
  module `src/kid_mesh.py` and the vertex paint pass are removed.
- Reference collection kept: the user's `Travis TouchdownExample` collection
  existed only in the live Blender session, not in the old `src/kid.blend` on
  disk. A snapshot of it was saved to `src/travis_reference.blend` (18
  objects, mesh + materials; its textures still point to the user's Downloads
  folder). `save_blend()` appends that collection into the new `src/kid.blend`
  (hidden in viewport and render, toggle the eye icon to show it), so the
  saved file is 1,921,408 bytes and keeps the reference where the user put
  it. The GLB export is unaffected (same MD5 before and after; the exporter
  writes only the selected kid objects). The live Blender window was pointed
  at the new `src/kid.blend` at the end of the round.

### Final asset

- `models/kid.glb` (4,975,644 bytes): `KidRig` (25 joints), `Kid_Body`
  (4 surfaces: KidCoat, KidScarf, KidTrim, KidDark; 15,580 triangles),
  `Kid_Head` (4 surfaces: KidHat, KidTrim, KidSkin, KidDark; 11,278
  triangles; morph targets Blink, Smile, Angry) = 26,858 triangles, 6
  materials, 3 embedded 1024 images, 8 animations (`Aim_loop`, `Crouch_loop`,
  `Hit`, `Idle_loop`, `Jump`, `Knockout`, `Run_loop`, `Throw`). Each of the
  four head primitives lists the three morph targets; the `KidHat` and
  `KidTrim` targets are empty because hat and trim vertices do not move.
- Topology of the parts before export: 13,292 quads + 274 cap triangles, 0
  n-gons, 0 boundary edges, 0 non-manifold edges. Every deformation surface
  is quads with ring loops at elbows, knees, shoulders, hips, waist and neck;
  the only triangles are the hidden fan caps at tube ends (sleeve tops, leg
  tops, lace ends, hair roots, lid ends).
- Godot side needed no script changes: `scripts/kid_model.gd` already finds
  both meshes and tints all 8 surfaces from the streamed `kid_textures` maps;
  the existing `--import` re-imported the overwritten PNGs and GLB, and
  `models/kid_kid_*.png` were regenerated by Godot. `src/PRODUCTION_BRIEF.md`,
  `README.txt` and `tests/acceptance_test.gd` expectations stay in sync (the
  acceptance test needed no edits this round; its checks were already written
  for the two-mesh, six-material, tinted-atlas model).

### Checks

- Build: `BUILD_EXIT 0`; `TOPOLOGY_PARTS {'quads': 13292, 'tris': 274, 'ngons': 0,
  'boundary': 0, 'nonmanifold': 0}`; UV body mean 450.4 px/m (std 53.4),
  head 454.8 px/m (std 78.3); bakes: diffuse mean 0.59, roughness 0.71,
  normal 0.50/0.50/0.98, AO 0.17; GLB inspection as listed above.
- Godot `--import`: exit 0; `kid_diffuse.png.import` still uses the 4.8
  `streamed_texture_2d` importer; `res://tools/compile_check.tscn`: 60
  scripts, failed=0.
- `tests/acceptance_test.gd`: `ACCEPTANCE checks=1333 fails=1` — the only
  failure is the pre-existing `heart model RigidBody is frozen with physics
  off` check from round 12. All kid checks pass (two meshes, 8 surfaces, 6
  materials, 3 blend shapes, 25 bones, loop modes, streamed overrides, custom
  trim on body and head, arcing throw).
- `bash tests/run_mp_test.sh`: host 149, client 134, late 5 checks, 0 failed,
  `MP TEST PASSED`.
- Shape keys measured in the saved blend: Blink moves 412 vertices (max
  3.9 cm, all in the eye/brow region z 1.351..1.423, lids close over the
  eyes), Smile moves 74 lip and mouth-line vertices (max 1.0 cm, left corners
  dx -5.0 mm, right corners dx +5.0 mm), Angry moves 398 vertices (max
  0.83 cm). A first audit pass caught that `_rot_x_about()` had dropped the
  pivot centre (lids jumped to the origin) and that the single centred lip
  parts mirrored to one side; both are fixed and the numbers above are from
  the rebuilt file.
- Visual checks: Blender Cycles renders (front, three-quarter, side, back,
  face, run/aim/throw/jump/crouch poses) plus Blink, Smile and Angry
  expression renders, and a windowed Godot 4.8 capture of `KidModel` with
  palette 0 and palette 2 (teal hat, dark skin) confirmed the baked materials,
  shape keys, rig deformation and runtime tinting.
- Known limits: the look is still a stylized Wii-era boy with a simple wedge
  nose and a small mouth, judged from renders only; the earlier hardware
  limits still hold (no Raspberry Pi 400 / Chromebook, no Godot 4.8 export
  templates, no Android emulator).

## 19. Sixteenth round: ragdolls on death

Knocked-out kids go limp now. The player kid, rival kids and downed remote
players turn into a physics ragdoll: the body launches away from the hit,
tumbles through the air, bounces on the snow and lies where it lands. Before
this round a knocked-out kid played the `Knockout` clip; the clip is still
used by replay actors and the menu battle diorama.

### Why a custom ragdoll

Godot 4.8's built-in `PhysicalBone3D` / `PhysicalBoneSimulator3D` was tried
first and rejected: under the project's Jolt Physics backend the physical
bones did not move the visible skeleton in a bare test, and a simple test
chain shot upward out of the map. The game therefore uses its own ragdoll
(`scripts/kid_ragdoll.gd`, `class_name KidRagdoll`, child of `KidModel`):
`RigidBody3D` bodies joined by `Generic6DOFJoint3D` joints, with the skeleton
bones written from the bodies every physics frame while the `AnimationTree`
is off.

### Bodies and colliders (22 bodies, 21 joints)

Each body is one bone of the kid rig. Its collider is fitted to that bone's
part of the mesh: the bounds of the skinned vertices weighted to the bone in
`models/kid.glb` (`Kid_Body` and `Kid_Head`), in the bone's rest space. Bones
with no dominant vertices (`Root`, `Clavicle_R/L`; the clavicles sit inside
the shoulders and chest) have no body, and their bones ride on their parent.

| Body | Shape (m) | Mass (kg) | Fitted to |
| :--- | :--- | :--- | :--- |
| Hips | box 0.42 x 0.25 x 0.32 | 5.5 | coat hem and pelvis |
| Spine | box 0.32 x 0.17 x 0.26 | 4.5 | waist |
| Chest | box 0.34 x 0.20 x 0.33 | 6.5 | chest, hood and shoulders |
| Neck | capsule r 0.100, h 0.21 | 0.9 | scarf wrap and collar |
| Head | capsule r 0.150, h 0.42 | 3.2 | head, face, hair and beanie |
| PomPom | sphere r 0.052 | 0.15 | pom-pom on the hat |
| UpperArm_R/L | capsule r 0.058, h 0.26 | 1.1 | sleeve |
| LowerArm_R/L | capsule r 0.068, h 0.225 | 0.9 | cuff and sleeve |
| Hand_R/L | capsule r 0.053, h 0.18 | 0.55 | mitten |
| UpperLeg_R/L | capsule r 0.072, h 0.215 | 2.3 | trouser thigh |
| LowerLeg_R/L | capsule r 0.067, h 0.195 | 1.7 | trouser calf and boot shaft |
| Foot_R/L | box 0.10 x 0.165 x 0.27 | 0.95 | boot, flat sole on the ground (rest-aligned box) |
| ScarfA1/A2/B1/B2 | capsules r 0.032-0.036, h 0.11-0.17 | 0.12 | the two scarf tails and their pom-poms |

The boot boxes are axis-aligned in the rest pose, so the soles sit flat on
the floor (the foot bone itself is tilted along the boot). Total mass is
about 36 kg. Bodies are on collision layer 16 (bit 5) with mask 1 | 2 | 4 | 16:
they hit the ground, walls and props (layer 1), the standing player (layer 2)
and rival (layer 4) bodies and other ragdolls (layer 16), but not snowballs
(layer 8). Friction 0.75, bounce 0.04, linear damp 0.05, angular damp 0.6,
continuous collision detection on. `KidRagdoll.set_solid(false)` sets every
body's layer and mask to 0 (used for a rival body once it has fully faded).

### Joints and limits

Each joint is a `Generic6DOFJoint3D` ball joint at the child bone head:
shoulders (off the Chest body), elbows, wrists, hips, knees, ankles, spine,
chest, neck, head, pom-pom and the two scarf chains. Linear motion is locked
to zero. The joint frame is the kid's own upright frame at the moment the
ragdoll starts (x right, y up, z back); it follows the facing yaw, so elbows
and knees bend the right way whichever way the kid faces. Angular limits in
radians (right-hand rule about that frame):

| Joint | x (pitch: + lifts a hanging limb forward) | y (twist) | z (roll) |
| :--- | :--- | :--- | :--- |
| Elbow | -0.12 .. 2.35 | ±0.25 | ±0.25 |
| Knee | -2.35 .. 0.10 | ±0.15 | ±0.15 |
| Hip | -0.90 .. 1.90 | ±0.50 | ±0.85 |
| Shoulder | -1.10 .. 2.40 | ±0.90 | ±1.40 |
| Wrist | ±0.60 | ±0.30 | ±0.50 |
| Ankle | ±0.60 | ±0.35 | ±0.45 |
| Spine | -0.35 .. 0.45 | ±0.35 | ±0.30 |
| Chest | -0.30 .. 0.45 | ±0.35 | ±0.30 |
| Neck | -0.45 .. 0.55 | ±0.55 | ±0.40 |
| Head (on neck) | ±0.45 | ±0.65 | ±0.40 |
| Pom-pom | ±0.60 | ±1.50 | ±0.60 |
| Scarf tails | ±1.10 | ±0.80 | ±1.00 |

Jolt Physics note: Godot's `angular_limit_*` values are clockwise-positive
under the Jolt backend (the wrapper maps `[lower, upper]` to `[-upper, -lower]`
and Jolt's 6DOF rotation is swing-twist: twist about x, swing about y and z).
`KidRagdoll` negates and swaps the limits so the table above holds; this was
measured with isolated joint probes (elbow forward +2.35 / back -0.12, knee
back -2.35 / forward +0.10, hip +1.9 / -0.9, neck ±0.45, for facing yaw 0 and
1.1 rad).

### How it is started and driven

- `KidModel.start_ragdoll(velocity, spin)` lazily creates the `Ragdoll` child,
  reads the current bone world poses (standing, running, jumping...), builds
  the bodies at those poses and launches every body with `velocity` plus a
  small random drift and `spin` plus a random wobble.
- While active the ragdoll turns the `AnimationTree` off, raises the mesh cull
  margin to 2.5 m (bones can travel far from the model origin) and writes
  each body's transform back onto its skeleton bone in `_physics_process`;
  `Root` and the clavicles keep the local pose they had at start.
- `KidModel.stop_ragdoll()` removes every body and joint, resets the bone
  poses, turns the `AnimationTree` back on and resets the blend tree to Idle.
- `PlayerPawn` forwards `start_ragdoll`, `stop_ragdoll`, `is_ragdolled` and
  `ragdoll_hip_position`.
- Launch: `KidRagdoll.knock_launch(flat_dir, fallback, speed, lift)` builds
  the velocity and tumble for every caller: `speed` m/s along the snowball's
  flat travel direction (or `fallback` when there is none) plus `lift` m/s
  up, a tumble of about 2 rad/s about the sideways axis and a small random
  drift and spin. Snowball hits use `KNOCK_SPEED` 3.4 and `KNOCK_LIFT` 2.5;
  downed remote kids use the softer `REMOTE_KNOCK_SPEED` 1.9 and
  `REMOTE_KNOCK_LIFT` 2.0 and always fall backward. `snowball.gd` passes
  `direction` into `Player.take_hit(1, direction)`.
- Visual normalisation: before the ragdoll captures the bone world poses, the
  caller puts the model at unit scale and upright (scale ONE, position zero,
  rotation x/z zero, facing yaw kept). This matters for a rival kid knocked
  out during the 0.45 s emerge (scaled 0.15 to 1): without it the skeleton
  would be captured shrunken while the colliders stay full size. The player
  landsquash and lean are cleared the same way.
- Player: a lethal hit starts the ragdoll and sets the dead capsule to
  collision layer 0 and mask 0, so neither rivals nor the kid's own ragdoll
  hit the empty standing capsule (the ragdoll bodies are the physical body).
  The downed `_animate` branch keeps the visuals visible, hides the held
  snowball and aim dots, and moves the flat shadow under the ragdoll's hips.
  `revive()` and `reset_state()` call `stop_ragdoll()`, restore collision
  layer 2 and mask 1 | 4 | 16, reset the visual and shadow and keep the
  facing yaw (so `set_spawn()` then `revive()` in multiplayer does not spin
  the kid around).
- Rival kids (`Enemy._knock_out`): the visual is normalised and the ragdoll
  starts before the fade; the knockout timeline is now 0.80-1.35 s fade,
  freed at 1.45 s (was 0.35-0.90, freed at 1.05). The knocked-out capsule has
  collision layer 0 and mask 0. The body stays solid to the player and other
  rivals while it is visible; when the fade reaches 1.0 (1.35 s) the enemy
  calls `KidModel.set_ragdoll_solid(false)` so the invisible body stops
  blocking anyone for the last 0.1 s before the node is freed at 1.45 s. The
  shadow follows the hips and shrinks by 35 %.
- Remote players: a downed remote kid normalises the visual and starts one
  backward ragdoll locally (the knock direction is not sent over the
  network); the shadow and the name tag follow the hips. The ragdoll stops
  when the state says the kid is up again, keeping the current facing yaw
  (the normal path then turns toward `target_yaw`). The small random wobble
  is rolled on each machine, so the exact resting pose of a remote kid is
  cosmetic and can differ between clients.
- Replay actors: `ReplayPlayback` sets `ragdoll_enabled = false` on its
  remote kids, so scrubbing and the Play of the Game stay deterministic and
  use the `Knockout` clip.

### Ground collision and walking into downed bodies

The arena scenes (`maps/street.tscn`, `park.tscn`, `plaza.tscn`,
`tutorial.tscn`, `mods/example_arena/arena.tscn`) already carried a `Ground`
`StaticBody3D` on layer 1 (a 72 x 1 x 72 m box with its top face at y = 0),
built by `tools/build_maps.gd`. The solo Infinite Run lane (`scripts/world.gd`,
`StreetWorld`) had only meshes, so a ragdoll there fell through the level.
`StreetWorld._build_static_world()` now builds a `Ground` `StaticBody3D` on
layer 1 (`collision_mask` 0) with a `GroundShape` `BoxShape3D` 160 m wide,
1 m thick and 20 km long, placed so its top face is at y = 0 (the level the
kid feet stand on; the snowy plane sits 4 cm below it). Player and rival
capsules stay above the floor (their bottoms are 3.5-4 cm above y = 0 and they
move horizontally only), spawn checks look at y = 0.7-0.75 m and never touch
it, and a snowball that reaches the ground splats on it.

The standing kids can walk into ragdolls while the body is still on screen:

- `Player.BODY_MASK` is `1 | 4 | 16` and `Enemy.BODY_MASK` is
  `1 | 2 | 4 | 16` (`KidRagdoll.LAYER` is 16), so both scan the ragdoll
  layer. Ragdoll bodies scan the player and rival layers back, so a
  tumbling body also bumps off a standing kid.
- Walking into a body collides with it. `Player._push_ragdolls(delta,
  walk_velocity)` adds a gentle push along the walk direction (30 % of the
  walk speed, capped at 6 m/s per second of contact, applied at the body
  centre) so the kid shoves the body ahead and slides around it instead of
  passing through it. It takes the intended walk vector from before
  `move_and_slide()`, because a head-on contact zeroes `velocity` along the
  contact normal and would otherwise stall the push.
- A low body can slide the capsule upward in `move_and_slide()`; after the
  move both `Player` and `Enemy` set `global_position.y = 0.0`, so the kid
  never ends up floating above the ground after stepping on a limb.
- A knocked-out rival body is solid only while it is visible: when the fade
  reaches 1.0 the enemy checks `KidRagdoll.is_solid()` and calls
  `KidModel.set_ragdoll_solid(false)` (`KidRagdoll.set_solid`), which sets
  every body's collision layer and mask to 0 for the last 0.1 s before the
  node is freed.

### Checks

- `res://tools/compile_check.tscn`: 61 scripts, failed=0 (the 61st script is
  `scripts/kid_ragdoll.gd`).
- Headless ragdoll probe: 22 bodies + 21 joints created; a launched kid
  settles on the floor with no body below y = 0.046, max joint drift 3 mm
  and the skeleton bone pose matching the hips body exactly; `stop()` removes
  all bodies and joints.
- Gameplay probes: a rival KO launches the ragdoll (1.46 m travel in 30
  frames), fades and frees it by frame 150; a lethal player hit ragdolls
  (2.57 m travel, hips on the floor) and `revive()` restores the standing
  kid; a downed remote kid ragdolls (1.03 m in 40 frames) and stops on
  revive; a replay actor stays on the `Knockout` blend with no ragdoll.
- Joint limit probes (facing yaw 0 and 1.1): see the table above.
- Ground, walk and fade probes: `StreetWorld` builds `Ground` (layer 1,
  `BoxShape3D` 160 x 1 x 20000, top at y = 0); a ragdoll launched in the lane
  lands and stays up (min body origin y 0.011, hips y 0.255); a downed
  player's own ragdoll leaves 2.3-2.6 m and settles on the lane floor. Walk
  probe (6 runs, after the pre-slide walk vector fix): the player collides
  with the ragdoll bodies every time, is turned aside 0.43-0.69 m and shoves
  the hips 0.003-1.45 m (five runs 0.2-1.45 m; one glancing contact only
  deflected the kid), the whole time at y = 0 (no floating). Rival fade
  probe: body solid at 1.18 s (layer 16), collision layer and mask 0 at
  1.38 s (fade 1.0), node freed by 1.5 s.
- Visual checks (windowed Godot 4.8 captures at 800x800 and 900x640): the
  collider overlay in front, side, three-quarter and top views shows the
  shapes enclosing the head, torso, arms, legs and boots; the in-flight and
  settled shots show the kid in the air after the hit and then sprawled on
  the snow.
- Acceptance ragdoll checks (`_test_ragdoll` in `tests/acceptance_test.gd`,
  37 checks: 17 from the first ragdoll round and 20 new ground/collision
  checks): `start_ragdoll` turns the kid into a ragdoll; 22 bodies and 21
  joints; bodies on layer 16 with mask 1 | 2 | 4 | 16; the AnimationTree goes
  off; the launched body travels, stays above the floor and moves the
  skeleton hips bone; `stop_ragdoll` removes the bodies and restores the
  blend tree. Player: a lethal hit ragdolls, collision layer 0 and mask 0
  while downed, `revive()` stops the ragdoll, restores the blend tree, layer
  2 and mask 1 | 4 | 16 and keeps the facing yaw. Rival kid: collision mask
  1 | 2 | 4 | 16 while up and 0 when knocked out; a knock-out during emerge
  ragdolls at unit scale with full-size body spacing. Lane: `StreetWorld`
  has a layer-1 `Ground` collider spanning the street, and a ragdoll at
  x = 30 (outside the test floor) lands on it and rests on the snow surface.
  Walk: the player walking into a ragdoll collides with its bodies, is turned
  aside or shoves the body, and stays on the ground plane. Fade: a knocked-out
  rival ragdoll starts solid, stays solid while visible, and the player walks
  into the fading rival body at about 1 s (collision while transparency is
  still below 1). The fade-off check watches the state every physics frame:
  the body stops blocking (layer and mask 0) on the frame it becomes fully
  faded, and the node is freed right after.
- `tests/acceptance_test.gd`: 1370 checks, 1 failed (the same pre-existing
  `heart model RigidBody is frozen with physics off` check).
- `bash tests/run_mp_test.sh`: host 149, client 134, late 5 checks, 0 failed,
  `MP TEST PASSED`.

## 20. Seventeenth round: roguelike upgrades, co-op Santa Hunt, versus modifier cards, victory ceremony, death replay and modal menus

This round changed the game flow, added a new multiplayer mode, two new
Blender builds and a modal UI rule. The request: make solo and co-op play
more like a roguelike (pick an upgrade after every cleared wave), add a
multiplayer co-op mode in a random open neighborhood with the mall Santa as
the final boss and an end score, let the losers of a versus round pick
modifier cards (the winner gets none), play a victory cinematic with the
winner's name and a victory animation before the Play of the Game, keep
multiplayer ragdolls until respawn with a skippable death replay and a 10 s
respawn timer (timer skippable only in 1v1), and stop menu input from
reaching a menu behind the one in focus.

### Roguelike upgrades and modifier cards
- `scripts/upgrades.gd` (`Upgrades`) holds the card table and pure stat
  computation: `compute(cards)`, `snowball_mods(cards)`, `roll(...)`,
  `roll_wave_upgrades(...)` and `roll_vs_cards(...)`.
- Upgrade cards: `big_homing` (BIG HOMING SNOWBALL: 45% bigger, +1 damage,
  1.2 s longer), `long_homing` (LASTING HOMING: +2 s, turns 25% sharper),
  `all_homing` (ALL SNOWBALLS HOMING), `heart` (+1 heart and heals one),
  `damage` (+1 damage per hit), `resistance` (-1 damage per hit, minimum 1),
  `dash` (SWAP JUMP FOR DASH: double-tap A becomes a 0.24 s snow dash that
  cannot be hit, no more jumping), `big_snowball` (+25% size), `speed`
  (+12% move), `rapid` (-25% throw cooldown), `homing_charge` (-35% homing
  cooldown).
- Round 24 adds `do_u_lift` ("DO U LIFT"): tap A near a trash can or box to
  wear it as a shield (trash can 6 HP, box 4 HP and soaks up snow; see section
  24c). It is a one-time card and is not offered again once owned. In the mall
  upgrade shop it can also be bought with rival money.
- Solo (Infinite Run and Arena Survival, not the Tutorial): after the last
  rival kid of a wave is gone the run pauses on `UpgradeOverlay` with three
  cards from `roll_wave_upgrades` (dash and all-homing are not offered again
  once owned). Picking a card applies it to `Player` (`apply_upgrade`),
  updates the heart bar and homing gauge, and the 0.9 s wave break runs
  before the next wave starts. The tutorial keeps its old short break.
- Versus (`ffa`, `tdm`, `koth`, `ctf`): matches are best of 3
  (`GameModes.ROUNDS_TO_WIN = 2`). Round targets are `ROUND_TARGET_FFA = 3`
  KOs, `ROUND_TARGET_TDM = 8` team KOs, `ROUND_TARGET_KOTH = 10` s and
  `ROUND_TARGET_CTF = 1` capture. The host decides the round end
  (`_host_finish_round`), resets the round counters and sends `round_cards`
  (`losers`, round wins) and `round_start`/`round_final` control messages over
  `MatchSync`. Losers pick one of three modifier cards from `VS_CARD_IDS`
  (no dash, no all-homing); winners see a waiting panel and get no card. The
  host waits for every loser's `card_picked` (45 s safety timeout) before
  starting the next round. Card ids travel in the player state packet
  (`cards`, `max_hearts`), so every peer spawns the same remote snowball
  size, damage and homing life.

### Co-op Santa Hunt
- `GameModes.COOP = "coop"` is in `MULTIPLAYER_MODES` and is offered for every
  installed map (the mode builds its own world). The lobby mode row and map
  picker show it as "Co-op: Santa Hunt". `GameMaps.modes_for_map` appends
  `coop` for every map and mod map.
- `scripts/neighborhood.gd` (`Neighborhood`) builds a random open
  neighborhood from a seed: a walled 88 x 112 m block with a main road, rows
  of houses, a mall at the far end, 23+ cover nodes, trees, street lights,
  three wave zones (`wave_slots`, `wave_center`), entrance spawns
  (`player_spawn_points`) and the mall plaza where Santa waits
  (`santa_spot`). The layout is deterministic for the same seed.
- Host-authoritative run: three waves of rival kids (`2 + wave` rivals, slower
  throws: `throw_interval_scale = 1.45`), an upgrade pick after every cleared
  wave for every player (`coop_clear`, `coop_pick`), then the mall Santa boss
  (`scripts/santa_boss.gd`, 24 HP + 12 per extra player, 2-damage heavy lobs,
  knockback and a defeat animation). The host sends the seed (`coop_seed`),
  a ~12 Hz snapshot of rivals and Santa (`coop_state`), lob throws (`coop_lob`)
  and phase changes (`coop_next`); clients build the same neighborhood and
  puppet views (`scripts/coop_enemy_view.gd` and a remote `SantaBoss`).
- Co-op snowballs use `Snowball.coop_mode`: player balls hit the host's
  rivals/Santa (or the client views), rival lobs are team `enemy` balls with
  victim-side hits. KO credit goes to the peer whose snowball landed last
  (`Enemy.last_attacker_peer`, `SantaBoss.last_attacker_peer`), sent as
  `coop_ko` and `coop_santa_hit` events.
- Defeating Santa wins the run. Score = 100 per rival KO + 25 per point of
  Santa damage + 10 per remaining heart + 500 win bonus. The result screen
  says "SANTA DEFEATED!" with YOUR SCORE, TEAM SCORE and MVP; the MVP gets the
  victory cinematic.

### Victory cinematic, Play of the Game order and death replay
- `scripts/replay/victory_cinematic.gd` (`VictoryCinematic`) is a modal
  SubViewport stage: a 3D winner kid on a podium, confetti, orbiting camera,
  the winner's name and "VICTORY" in the UI, and one of the five Blender
  victory clips (`Victory_Wave`, `Victory_Jump`, `Victory_Spin`,
  `Victory_Dance`, `Victory_Flex`). It plays for 5.5 s, or A/B/Enter/Esc/
  click skips it after a 0.2 s grace.
- New flow: `_finish_match` saves the replay, shows the result overlay and
  starts `_begin_victory_flow`; when the cinematic finishes,
  `_on_victory_finished` calls `_begin_potg_flow`. The Play of the Game
  overlay therefore always opens after the full game end and after the
  victory cinematic.
- Multiplayer respawn: `MP_RESPAWN_TIME = 10.0` s. Going down opens
  `scripts/replay/death_replay_overlay.gd` (HOW YOU DIED): the last 4.5 s of
  the replay (`ReplayRecorder.build_clip`) plays from the player's chest
  camera while the timer runs. The replay can always be skipped. With two or
  fewer players (`respawn_skippable = mp_players.size() <= 2`) skipping also
  skips the respawn timer and respawns at once. With more than two players the
  skip only closes the replay and the timer keeps counting (the DOWN banner
  shows it). The natural end of the clip only closes the replay.
- Ragdolls persist: the local kid's 22-body ragdoll stays down until
  `revive()` on respawn stops it, and remote downed kids keep their ragdoll
  until the respawn state arrives (`RemotePlayer` has no fade timer).

### Modal menus (no clicking behind the focused menu)
- `scripts/ui_modal.gd` (`UiModal`) is a stack of focused modal Controls. On
  push it adds a full-screen mouse blocker (`ModalBlocker`,
  `MOUSE_FILTER_STOP`) as the previous sibling of the modal, so mouse clicks
  cannot reach any button behind it. `UiModal.blocks(node)` returns true for
  any control that is not inside the top modal; `MenuInput` ignores input
  when blocked, and `Main` ignores Start/Select while `UiModal.any()`.
- Wired modal screens: main menu sub-menus (Replays menu, map picker, mods,
  options...), `PauseMenu` root and its options window, `OnscreenKeyboard`,
  `UpgradeOverlay`, `VictoryCinematic`, `DeathReplayOverlay` and
  `PotgOverlay`. A sub-menu or dialog must be dismissed before the screen
  behind it can be used again. Standalone `MenuInput`s (the lobby, the replay
  viewer, tests) are not blocked when no modal is up.

### Blender: mall Santa and victory animations
- `src/santa_parts.py` (73 quad parts) and `src/build_santa.py` build Santa
  with the same technique as the kid: clean all-quad parts with real
  materials, a 1024 baked diffuse/normal/roughness atlas, rig, and the same
  material names (KidCoat, KidHat, KidSkin, KidTrim, KidDark). Output:
  `models/santa.glb` (11,728 quads, 0 warnings) and
  `models/santa_textures/santa_{diffuse,normal,roughness}.png`;
  `scripts/santa_model.gd` (`SantaModel`) extends `KidModel` and swaps the
  asset prefix, so Santa gets the same blend tree, gestures and hit
  reactions. He wears a red coat with white fur trim, hat, beard and belt.
- `src/kid_anim.py` gained five victory actions (Wave, Jump, Spin, Dance,
  Flex) baked into `models/kid.glb` and `santa.glb` as `Victory_Wave`,
  `Victory_Jump`, `Victory_Spin`, `Victory_Dance` and `Victory_Flex`.
  `KidModel.play_victory_anim(clip)` plays them on the raw AnimationPlayer;
  `stop_victory_anim()` / `reset_anim()` restore the gameplay blend tree.

### Edge cases covered after the audit pass
- Co-op homing balls steer at rivals, client rival views and Santa (not at
  teammates); `_on_mp_throw` leaves the homing target to `_pick_homing_target`
  in co-op.
- Co-op rivals and the mall Santa chase and throw at the nearest living player
  (`Main._coop_nearest_player_node`), not only the host. They stop when every
  player is down. Santa's final knocked-out snapshot is sent before the result
  delay so client puppets play the defeat animation.
- `big_homing` joins `dash` and `all_homing` as a one-time wave card that is
  not offered again once owned.
- `_reset_versus_round` clears leftover snowballs and restores full hearts;
  the Play of the Game flow has a fallback that returns the lobby after the
  usual delay when a replay is missing or empty.
- The skip input of the death replay, victory cinematic, Play of the Game and
  upgrade picker only works while that overlay is the top modal
  (`UiModal.is_top`). Lobby/map-picker mode descriptions and
  `GameModes.target()` now show the best-of-3 round targets.

### Checks
- New acceptance checks in `_test_round7` cover: Upgrades compute/mods/rolls;
  Player +1 heart, +1 damage, resistance, dash (no jump), homing mods and the
  HUD heart bar; co-op mode registry and map support; santa.glb, baked maps,
  materials, 5 victory clips on Santa and kid; Neighborhood slots, spawns,
  cover, bounds, determinism; SantaBoss hits/defeat/snapshot; CoopEnemyView
  group/snapshot/damage rule; UiModal stack, blocker and blocking; pause menu
  + options modal stack; UpgradeOverlay pick/waiting; VictoryCinematic name,
  title, clip, model, modal and finish; DeathReplayOverlay title, modal,
  unskippable/skippable respawn rules; ReplayRecorder.build_clip window;
  and a full single-peer co-op run through waves 1-3, the mall Santa, the
  end score, the victory cinematic and the Play of the Game start after it.
  `_test_single_peer_modes` now plays FFA, TDM, KOTH and CTF as best-of-3
  rounds with modifier cards, the winner waiting panel, the victory
  cinematic and the 1v1 death replay + 10 s respawn timer. The solo wave
  checks pick an upgrade card at the wave-clear picker.
- `tests/mp_test.gd`: host and client play three FFA rounds with modifier
  cards, the winner waiting panel, the death replay (skippable respawn in
  1v1), persistent ragdolls, the victory cinematic with HostKid and the Play
  of the Game after it, then return to the lobby.

## 21. Eighteenth round: D-pad + A/B input pass, Story Mode with Dialogue Manager, input icons and solo Santa Hunt

### D-pad + A/B + Start/Select input pass

- Every screen now fits the NES/Game Boy set: D-pad, A, B, Start and Select.
  The old extra pad shortcuts (LB/RB in the replay viewer and options tabs)
  are gone.
- Options tabs (`addons/maaacks_menus_template/base/nodes/menus/options_menu/paginated_tab_container.gd`):
  Select (Shift on the keyboard) switches to the next tab and wraps. The
  Controller tab hint says so.
- Controls rebind (`key_assignment_window.gd`): the window now has its own
  `_input` while it listens for a new input, so pad buttons can be bound too
  (a LineEdit alone only reports keys). `MenuInput._rebind_field_capturing`
  lets that focused field keep pad presses, while normal name/session fields
  still keep their keys and return to their Type button on pad B or Esc.
- Upgrade card picker (`scripts/upgrade_overlay.gd`): the hint row shows
  `[input_dpad_left][input_dpad_right] Choose [input_button_a] Pick a card`.
- Replay viewer: in the fly camera (MenuInput is off there), the D-pad
  moves, hold B + D-pad looks around, Select rises, A falls, Start (Enter or
  pad Start) cycles the fly speed and a tap of B or Esc leaves the fly
  camera; outside the fly camera Select switches the focused player. Right
  stick, right-drag mouse and the wheel still work as optional extras. The
  fly toast shows the pad controls.
- Save Replay / Save Replay Copy writes straight into
  `Documents/SnowballStreet/Replays` (no save-file dialog):
  `ReplayStore.exports_dir_override` (tests), `exports_dir()`,
  `exports_dir_absolute()` and `save_copy_export()` in
  `scripts/replay/replay_store.gd`. The Replays menu and viewer status labels
  show the saved path.
- Mobile result screens already needed only START; the on-screen keyboard,
  pause menu, mods, map picker and lobby rings stay as before.

### Dialogue Manager, cinematics and input icons

- The `dialogue_manager` plugin is used for all character dialogue. Two
  resources hold the lines: `dialogues/tutorial.dialogue` and
  `dialogues/story.dialogue`.
- `project.godot` sets `[dialogue_manager] runtime/balloon_path` to
  `res://scenes/dialogue_balloon.tscn` (`SnowballDialogueBalloon`,
  `scripts/dialogue/dialogue_balloon.gd`). The balloon pauses the scene tree
  and pushes a `UiModal` entry so nothing behind it reacts. A advances the
  line or finishes the typewriter; B finishes the typewriter. In a cinematic
  (`allow_skip = true`) Start skips the whole balloon. A balloon skipped
  before its deferred start is safe: `start()`/`open_for()` return, the tree
  is never left paused and no modal is left on the stack. `finished(skipped)`
  tells the caller how it closed.
- Input icons (same idea as GunSword's prompt labels):
  - `InputIcons` autoload (`scripts/input_icons.gd`) maps tokens `dpad`,
    `dpad_left/right/up/down`, `a`, `b`, `start`, `select` to the Kenney
    prompt art in `res://menuExamples/assets/kenney_input-prompts/`.
  - It picks the set from the device in use: Nintendo Switch icons when
    `ControllerLayout.is_swapped()` is true, Xbox Series icons when a pad is
    connected (or on mobile), and Keyboard & Mouse icons when the last input
    came from the keyboard.
  - `DialogueIconLabel` (`scripts/dialogue/dialogue_icon_label.gd`) replaces
    `[input_button_a]`-style tokens in Dialogue Manager lines with
    `[img]` tags, so speech bubbles show the real buttons. `InputIconText`
    (`scripts/dialogue/input_icon_text.gd`) does the same for plain labels
    such as NPC prompts.
- `StoryNpc` (`scripts/npc.gd`) is a kid pawn with a name Label3D, a World
  speech bubble and a screen-space prompt bubble. The prompt says
  `[A icon] Talk` and the clue stays above the kid after the talk. The
  bubbles hide while the kid is behind the camera or more than 34 m away and
  come back when the kid turns to or walks back to the neighbor: logical
  `_speech_shown` / `_prompt_shown` flags drive visibility, not the panel's
  own `visible` state.
- Cinematic letterbox: `StoryDirector` hides the HUD and shows top/bottom
  black bars while a cinematic balloon is open, and restores both when it
  closes or is skipped.

### Tutorial taught by Coach Frost

- `scripts/tutorial_director.gd` loads its lines from `tutorial.dialogue`
  (cues `move`, `jump`, `cover`, `throw`, `aim`, `homing`, `lob`; one cue
  per step, with the D-pad / A / B tokens for that step). A `StoryNpc` named
  Coach Frost stands beside the training dummy and says each step in a
  speech bubble with the input icons for that step. The HUD step chip still
  shows MOVE / JUMP / COVER / THROW / AIM / HOMING SHOT / LOB. The speech
  bubble text replaces the old HUD sentence; the Tutorial steps, dummy rules
  and complete screen are unchanged.

### Story Mode: The Stolen Charity Fund

- Solo mode `story` (`GameModes.STORY`) is offered for every map and builds a
  generated `Neighborhood` like Santa Hunt. The Mall Santa took the Snowball
  Street charity fund instead of giving it to the children's hospital.
  `StoryDirector` (`scripts/story_director.gd`) runs the whole story:
  1. **intro** cinematic balloon: the charity jar was full, Santa vanished
     toward the mall with it.
  2. **explore**: three neighbor kids wait at `wave_slots` - Milo, Rosa and
     Sam. Walk up for the icon prompt and talk: each plays their
     `npc_kid` / `npc_shop` / `npc_skater` balloon (B/A/Start as above) and
     leaves a clue speech bubble.
  3. **clues_done** balloon, then **to_mall**: the objective says
     `FIND THE MALL SANTA AT THE MALL (NORTH)`.
  4. Walking to the north end (z <= -32) starts **confront**: a letterboxed
     cinematic balloon at Santa's grotto, then the `SantaBoss` fight at
     `SANTA_SPOT` with 44 HP. Santa lobs heavy 2-damage snowballs. The HUD
     shows his HP next to the objective.
  5. Defeating him opens the **santa_defeat** ending cinematic, then the
     result screen: title `CHARITY FUND RECOVERED!`, detail
     `MALL SANTA DEFEATED  •  THE CHARITY FUND IS BACK FOR THE CHILDREN'S HOSPITAL`.
     Story runs record no replay and have no Play of the Game or victory
     cinematic. Start plays again with a new seed and a fresh StoryDirector.
- The story text lives in `dialogues/story.dialogue`; Santa's lines include
  `[input_button_b]` tokens so the confrontation also shows input icons.

### Solo Santa Hunt and the shared seed

- Co-op Santa Hunt is now in `GameModes.SOLO_MODES` as well as the
  multiplayer mode list. Solo uses the same generated `Neighborhood`, the
  same 3 rival waves with upgrade cards, the same Mall Santa boss (normal
  24 HP), the same score and the same result screen in solo form. The kid is
  placed at the south entrance. A solo knockout keeps the 10 s respawn timer
  and HUD countdown, but no death replay overlay opens (solo runs record no
  replay). There is no victory cinematic, Play of the Game or replay in
  solo; the result says `SANTA DEFEATED!` and Start rolls a new seed and
  restarts at wave 1.
- Multiplayer co-op and solo co-op share the same host functions:
  `_setup_solo_coop` / `_update_solo_coop` reuse the host logic with
  `match_sync == null`. In multiplayer the host rolls the seed and sends it
  to clients through `match_start`; that shared seed is the only difference
  between solo and multiplayer Santa Hunt.
- The map picker lists COOP and STORY for every installed map and jumps to
  the card when the mode changes.

### Checks

- `compile_check`: 76 scripts, 0 failed.
- Acceptance `_test_round8` covers: input icons and token replacement for
  Xbox, Switch and keyboard; the Options tab Select cycle; the replay viewer
  Select/A fly controls, hold B + D-pad look, Start fly speed and Select
  player switch; replay export to the Documents folder; the upgrade hint
  icons; solo Santa Hunt waves, upgrade pick, no death replay on a knockout,
  boss, score result, no replay/POTG and Start restart with a new seed;
  StoryNpc bubbles returning after leaving view; Story intro, neighbors,
  clues, mall trigger, confrontation cinematic, boss HP and lob, ending,
  result screen and restart; Dialogue Manager balloon A/B/Start rules.
  `_test_tutorial` checks that Coach Frost spawns and teaches the MOVE step
  in a speech bubble with a D-pad icon; the dialogue file checks cover the
  seven step cues and the MOVE line.

## 22. Nineteenth round: gated roguelike neighborhood, Mall Cops, save houses, day/night sky and clamped map picker

### Gated roguelike neighborhood (Santa Hunt and Story Mode)

- `Neighborhood` (`scripts/neighborhood.gd`) builds one large neighborhood
  (`HALF_W 54`, `HALF_D 70`, entrance at z 64) split into 7 districts:
  `a0` South Gate (0, 52), `a1` Maple Row West (-36, 22), `a2` Maple Row
  Center (0, 22), `a3` Maple Row East (36, 22), `a4` Cedar Lane (-27, -10),
  `a5` Station Square (27, -10) and `mall` Snowball Mall (stage inside at
  0,-54).
- 8 gates (`Gate` nodes built from `models/gate.glb` with `Open`/`Close`
  clips, a closed blocker 8.4 m wide that spans the 7.2 m wall opening (no
  walking around a closed gate), collision that opens with the leaves and an
  A prompt naming the district on the player's far side):
  a0 to a1/a2/a3 (branching start), a1 to a4, a2 to a5, a3 to a5,
  a4 to a5, a5 to mall, plus the sliding mall doors (`MallDoors` from
  `models/mall_doors.glb`). The mall front gate opens without a key; every
  other gate spends one giant key, and the mall doors spend one key.
- Rival waves: each of the 6 hunt districts has its own deterministic spawn
  slots and rival wave (4 for South Gate, 5/6 deeper). Clearing the wave
  drops one `KeyPickup` (spinning `models/key.glb`, PICKUP_RADIUS 2.0) and
  offers 3 upgrade cards; the player then walks and picks the key, chooses a
  gate (A) and opens the next district's wave. `_try_open_gate` resolves the
  target district from the player's side of the gate, so approaching a gate
  from the far side opens toward `from_district` instead of spending a key
  and deadlocking the run.
- Hideout: `Neighborhood.pick_hideout_for_seed()` gives Snowball Mall 55%
  and the other 45% split equally across a0..a5 (no district can soft lock:
  clearing the hideout's own wave starts the boss there). Round 24 moved the
  mall hideout into the floor-2 (top floor) boss room of the seeded
  `MallComplex` (`MallComplex.boss_center()`, y = 12). The sliding entrance
  doors start the four mall shop waves; the boss room door opens only after the
  last shop is cleared. Story Mode calls `set_hideout("mall")` and only starts
  the confrontation once the kid is inside that unlocked boss room.
- `HuntDirector` (`scripts/hunt_director.gd` + `dialogues/hunt.dialogue`)
  plays solo Santa Hunt cutscenes as letterboxed `CinematicOverlay` + Dialogue
  Manager balloons (Start skips): `hunt_intro` (the felon Santa is hiding),
  `hunt_gate` (first gate), `hunt_trail` (cold trail if the mall is searched
  and is not the hideout, plus the trail board above the mall doors),
  `hunt_boss` (Santa reveal) and `hunt_ending`. Online co-op skips cutscenes
  and shows toasts so a local pause cannot desync; host snapshots carry keys,
  uncollected key pickups (clients show spinning key views), opened gates,
  cleared districts, mall doors, phase, district, trail and cops (`kind`),
  rendered by `CoopEnemyView` with the cop rig. A client leaves the pick
  phase (`_coop_waiting_picks` cleared, kid unfrozen) when the host's
  `explore` snapshot arrives.
- Boss: `SantaBoss` at the hideout stage (`arena_center` / `arena_half_x` /
  `arena_half_z` per district). `MallCop` (`scripts/mall_cop.gd`, extends
  `Enemy`, rigged from the Blender `models/mall_cop.glb`) guards Santa: 3
  cops (plus one per extra co-op player) orbit Santa with `guard_provider`
  and `guard_center_provider`. While any cop stands, `SantaBoss.take_hit`
  applies `ceil(damage * 0.5)` and emits `guarded_hit`; knocking out every
  cop restores full damage. Story Santa has 44 HP (`StoryDirector.SANTA_HP`).
- Story Mode uses the same gated run: witnesses moved to a0 (Milo), a2 (Rosa)
  and a5 (Sam); after the clues the stage is `search`, and Santa only spawns
  when `hunt_hideout_ready()` (hideout district cleared; for the mall, doors
  open) and the kid is within 14 m of the hideout center (for the mall, also
  inside the building past the doors). The confrontation now plays
  `santa_confront` + `cops_intro` before the fight and the ending
  `santa_defeat` after it. A single A press near a witness and a gate talks
  first (`_update_story` runs before the hunt host update and gate
  interaction is skipped while Story is busy); witnesses spawn at least 8 m
  from gates. A downed Story Mode kid now runs the respawn timer while
  inactive (`_update_playing` forwards to `_update_story`) so the save-house
  bed respawn works instead of freezing the run.

### Save houses

- Rare checkpoints (round 24): `Neighborhood.SAVE_HOUSE_COUNT = 2`. Each seed
  picks two different hunt districts (`Neighborhood.select_save_districts`) and
  only those get an enterable save house (`SaveHouse_<n>`); every other district
  has plain solid houses (`House_<n>`) plus smaller plain houses in leftover
  spots. Save houses have hollow walls, an open doorway, a bed and a `SAVE
  HOUSE` sign; only save houses have `ChimneySmoke` (`CPUParticles3D`) and a
  warm yellow `WarmDoorLight` (`Neighborhood.WARM_LIGHT_COLOR`); they also spill
  light inside.
- Walking inside (`Neighborhood.save_house_at`) sets `Main._checkpoint_house`
  and shows a toast. When the kid is knocked out in solo Santa Hunt, story or
  co-op, `_respawn_local_player()` puts them on that house's bed
  (`bed_spot(index)`) with `Player.revive()` keeping all cards/upgrades; with
  no checkpoint it falls back to the active district's center. No upgrade
  reset happens on a bed respawn.

### Day/night sky and lights

- `shaders/dynamic_pixel_sky.gdshader` is copied from the GunSword project;
  `DayNightSky` (`scripts/day_night_sky.gd`) builds the Environment shader sky,
  sun and moon in code (240 s day, starts at phase 0.16). Main calls
  `setup(_env_config)` before `add_child`, so the map's sky/ambient/fog config
  is applied on the first build. It emits
  `night_changed(is_night)` at the day/night crossing. Main connects that to
  `Neighborhood.set_night()`: street lamp OmniLights and lamp materials turn
  on at night and off in the day; save house warm lights stay on and get
  brighter at night.
- Light colours: rivals (and co-op enemy views) carry a red `RivalLight`
  (`Enemy.SIGNAL_LIGHT_COLOR` 1.0, 0.16, 0.12); Santa and Mall Cops carry the
  same red signal light; story allies (`StoryNpc`), remote players and the
  player carry a green `AllyLight` (`ALLY_LIGHT_COLOR` 0.2, 1.0, 0.35); save
  houses use warm yellow (1.0, 0.72, 0.28).

### New Blender assets and map picker fix

- Built with the existing Blender 5.3 pipeline (clean quad parts, real
  materials, baked diffuse/normal/roughness, 25-bone rig, stats JSONs):
  `models/mall_cop.glb` (13 clips incl. Idle/Run/Crouch/Jump/Aim/Throw/Hit/
  Knockout and 5 Victory clips), `models/key.glb` (Spin_loop), `models/gate.glb`
  (Open/Close, Gate_L/Gate_R leaves) and `models/mall_doors.glb` (Open/Close,
  Door_L/Door_R). Scripts: `mall_cop_model.gd`, `mall_cop.gd`, `key_pickup.gd`,
  `gate.gd`, `mall_doors.gd`, `baked_prop_model.gd`.
- `scripts/menus/map_picker.gd` stores the panel, turns `clip_contents` on
  for the card strip, and clamps the panel width to `viewport width - 48`
  (360..1180) on open, resize and every mode switch, so a mode with more
  cards reflows into the horizontal `ScrollContainer` instead of rendering
  some cards (or the panel) off screen. The mode description wraps to at
  most two lines and the mode row buttons/width (140/280/140 px) fit inside
  the 752 px panel at an 800 px viewport. `_reflow_cards()` waits two frames
  for the clamped panel to settle, then clamps again and scrolls the enabled
  card fully into the strip. `panel_rect()` and `card_scroll_node()` expose
  the clamp for tests.

### Checks

- `_test_round9` covers the four Blender props (GLBs, clips, textures),
  spinning key pickup, Mall Cop rig/group/red light, DayNightSky shader sky
  and sun/moon plus night_changed and neighborhood street lights, red rival,
  green ally and warm save house colours, save vs plain house markers,
  hunt/story cutscene cues, and the map picker clamp + horizontal scroll at
  800x600, mode switching and a 1600 px cap. `_test_round7` covers the
  neighborhood districts/gates/save houses/hideout distribution and the
  co-op gated run (key, gate, mall doors, 3 cops, half damage, guard break,
  win). `_test_round8` covers the solo Santa Hunt cutscenes (intro, first
  gate, boss reveal, ending), save house bed respawn keeping upgrades, the
  gated Story Mode path (clues, gates, keys, mall doors, hidden Santa until
  unlocked, cops) and the story restart.
- Round 19 results (Godot 4.8, headless): compile check `85 scripts, failed=0`;
  acceptance `ACCEPTANCE checks=1821 fails=1` where the only failure is the
  pre-existing `heart model RigidBody is frozen with physics off` (0 script
  errors); neighborhood save-vs-plain check sees 6 save houses and 24 plain
  houses; WebRTC versus test `MP TEST PASSED` (host 174, client 150, late 5
  checks, 0 failed). Not viewed: any rendering or windowed UI.

## 23. Round 20: UI scaling, merged Santa Hunt story, picker filter, solo respawn skip, sky and roofs

- Menus: Options, Credits and Pause -> Options are centered windows
  (1120x660; credits 1040x640) instead of full-rect stretched panels.
  `controller_options_menu.gd` gives the autowrap description, note and
  detected labels a fixed 760 px minimum width, so the Controller tab column
  reports a 398 px minimum height instead of 12083 px (no scroll blowout).
  The 3D menu backdrop renders at full desktop resolution
  (`MenuBackdrop.create(self, 1)` on desktop, still 2 on mobile) in the main
  menu and the multiplayer menu.
- Merged modes: Story Mode is gone from the mode lists; `GameModes.STORY` is
  a legacy alias that `normalize()` maps to `coop` solo (`ffa` in
  multiplayer), and `display_name`/`short_name` share "Santa Hunt"/"SANTA
  HUNT". Solo Santa Hunt (`coop`) now runs the complete StoryDirector: intro,
  three witnesses, clues, search, mall confrontation, 44 HP boss and the
  "CHARITY FUND RECOVERED!" ending, on the gated neighborhood with waves,
  keys and Mall Cops. Online co-op keeps the shared-seed co-op flow (no story
  director). `HuntDirector` is no longer used by Main (the file stays).
- Map picker: the card strip is rebuilt with only `GameMaps.maps_for_mode`
  cards when the mode changes (Infinite Run: street, park, plaza; Arena:
  built-in + arena-capable mods; Tutorial: Training Yard; Santa Hunt: every
  installed map). No disabled cards. Card width 260 px so four cards fit
  without scrolling; panel width follows the compatible card count with a
  650 px floor and the 360..1180 clamp.
- Solo respawn: in solo Santa Hunt the downed countdown shows
  "• A / ENTER: SKIP"; `skip_solo_respawn()` / A / Enter ends the timer and
  respawns at once (`_solo_respawn_skip_pressed`, HUD `set_down(...)`
  `skippable`). A, Enter/Start are intercepted in `Main._unhandled_input`
  before pause handling, so Enter skips the timer instead of opening the
  pause menu. The skipping A press is swallowed until release (`Main`
  `_a_swallowed_until_release`, `Player.swallow_a_press` and the
  `allow_talk` argument of `StoryDirector.update`), so it cannot also crouch,
  start a witness talk or use a gate on the first frame back. Multiplayer
  respawn rules are unchanged. The COOP mode
  description tells the truth for both modes: solo runs the full story, and
  online co-op shares the map seed and hunts Santa with the team.
- Sky: Sun and Moon are named DirectionalLight3D nodes, Sun first (shader
  LIGHT0 sun, LIGHT1 moon). Both are oriented with `Basis.looking_at(-dir)`
  so the shader's light direction (+Z) points up at noon and down at night.
  The moon follows its own orbit (lunar month = 2 days; default phase 0.5 =
  full moon), the sun and moon set `sky_mode` to SKY_ONLY when their light
  energy is 0 (below the horizon / daytime), and `set_lunar_phase`,
  `sun_direction`, `moon_direction`, `eclipse_strength` and `is_eclipse`
  expose the shader's eclipse alignment (lunar phase 0 at noon = full solar
  eclipse).
- Roofs: `Neighborhood.update_roofs(viewer_positions)` hides a save house's
  Roof, RoofSnow and Chimney while any viewer is inside its footprint, and
  hides `MallRoofBand` while any viewer is in the mall. Main calls it every
  frame for the local player and all `remote_players` while in Santa Hunt.
- Jump collider: the player's `BodyShape` capsule now rises with the kid
  model on the jump arc (`_body_shape.position.y = BODY_CENTER_Y + jump_h`,
  matching `_visual.position.y`) and returns to the feet on landing, spawn,
  revive or knockout. `set_spawn()` ends a jump in progress, and
  `_resolve_landing_overlap()` pushes the kid to the nearest free spot (or the
  jump start) when the grounded capsule would land inside low cover. The body
  root stays on the ground plane for movement, cover checks and the shadow.
- Checks: compile `85 scripts, failed=0`; acceptance `ACCEPTANCE checks=1835
  fails=1` where the only failure is the pre-existing `heart model RigidBody
  is frozen with physics off`; WebRTC match test `MP TEST PASSED` (host 174,
  client 150, late 5 checks, 0 failed). Not viewed: any rendering or windowed
  UI.

## 24. Round 21: multi-wave plots, plot twists, smooth blends, district look and culling

- Multi-wave plots and multiplied keys: every Santa Hunt district plot runs
  `Neighborhood.plot_wave_count_for()` rival waves (2 in South Gate and the
  Maple Row districts, 3 in Cedar Lane and Station Square). Host state
  `_coop_district_wave` / `_coop_district_wave_total` tracks the plot;
  `_coop_host_begin_plot_wave` spawns `_coop_wave_size_for()` rivals (the
  district wave size plus one per extra wave, capped at 9). Clearing an early
  wave opens the card picker and chains straight into the next wave
  (`_coop_host_advance`); the last wave clears the district and
  `_spawn_key_pickups` drops one `KeyPickup` per wave in a 2.8 m ring around
  the plaza. Keys are labelled `GIANT KEY 1/N` (`KeyPickup.setup` slot and
  total) and spare keys carry over. Gates still cost 1 key; the mall front
  gate is free. `coop_next` / `coop_clear` carry `plot_wave`, `plot_waves`,
  `twist` and `keys_dropped`; `coop_state` also carries the plot wave fields
  and `key_pickups` entries `{pos, slot, total}` so client key views show the
  same `GIANT KEY k/N` labels as the host. The HUD shows `WAVE k/n`. Toast texts still
  include `SEARCH <DISTRICT>`, `SOUTH GATE`, `KEYS n`, `MALL SANTA` and
  `COPS n GUARDING`.
- Plot twists: `Neighborhood.plot_twist_for_seed()` gives each district plot
  a deterministic twist for the run seed (calm, heavy or rapid). Heavy rivals
  get +1 HP and slower throws; rapid rivals lose 1 HP (never below 1) and
  throw faster (`Enemy.apply_plot_twist`). The wave toast names the twist.
- Cards: `second_wind` (heals one heart whenever a wave picker opens through
  `Main._apply_wave_clear_heal`) and `quick_dash` (dash cooldown x0.65,
  duration x1.25, only offered once Dash is owned). Both stay out of
  `VS_CARD_IDS`; Quick Dash is applied after the full card list in
  `Upgrades.compute` and copied to `Player.dash_cooldown_scale` /
  `dash_duration_scale`.
- Smooth animation blending: `KidModel.drive_anim_smooth(move, crouch, aim,
  delta, rate)` eases Locomotion, Ground and AimBlend with exponential damping
  (rates 12/16/16) so poses cross-fade; Player, Enemy, RemotePlayer,
  CoopEnemyView, SantaBoss (host and client view) and the menu diorama call
  it every frame.
  `PlayerPawn.drive_anim_smooth` wraps it. `drive_anim` and the setters stay
  immediate and sync the smoothed values; `reset_anim` zeroes them. One-shot
  fades are longer (Throw 0.07/0.20, Jump 0.06/0.16, Hit 0.05/0.18).
- Look and optimization: each hunt district has a shared-material plaza
  medallion and ring, two accent banner poles (with blockers) and a floating
  `DistrictSign` Label3D; some plain houses get warm lit windows; every solid
  house carries a `HouseOccluder` box occluder. `_apply_visual_ranges` gives
  scenery distance culling (houses 82 m, trees and named `Cover_<n>` covers
  58 m, lamps 62 m, markers/labels 68 m, rest 92 m, fade self; the covers
  check is part of the acceptance run) and street,
  door, inner and key
  lights use `distance_fade_*` so they stop lighting the whole neighborhood.
- Fix: `ent/heart.gd` checks `player.max_hearts` instead of
  `Player.MAX_HEARTS`, so hearts above the base 5 max (from +1 HEART cards)
  can still collect health pickups.
- Checks: compile `85 scripts, failed=0`; acceptance `ACCEPTANCE checks=1868
  fails=1` where the only failure is the pre-existing `heart model RigidBody
  is frozen with physics off`; WebRTC match test `MP TEST PASSED` (host 174,
  client 150, late 5 checks, 0 failed). Not viewed: any rendering or
  windowed UI.

## 24a. Round 22: compact bottom HUD

- `scripts/hud.gd`: all live player UI sits in a small strip at the bottom of
  the 1280x720 canvas (rects below measured at 1280x720). Bottom-left
  `StatusPanel` is 280x68 at x 12..292, y 642..710: a small heart bar plus
  `WAVE n` (11 px) on the top row, then `SCORE 00000` (16 px) with the KO /
  info line (10 px, word wrap, right aligned) on one row. Long mode or hunt
  info (TDM, CTF, KOTH, co-op lines) wraps inside the fixed 280 px width and
  grows upward (about 103 px tall, top y 607), so it never reaches the
  bottom-centre `MapChip` (360x31 at x 460..820, y 679..710, 12 px text).
  Bottom-right `HomingPanel` is 212x58 (x 1056..1268, y 652..710) with a
  44 px gauge, 12 px title and 10 px state; the 11 px sound/Select hint sits
  just above it (y 628..650). `CoverBadge` (108x30, 14 px) is centred above
  the map chip (y 646..676). Transient text also moved down: toast (15 px,
  y 594..626), `DOWN!` line (28 px, y 530..586) and wave banner (42 px, y
  430..514) stack above the bottom strip. The project theme line height is
  about 2x the font size, so the panels use few single-line rows.
- `TutorialPanel` (440 px wide, 11/18/13 px text, 98 px tall with text)
  anchors bottom-left where the status panel and map chip are hidden.
  `HelpPanel` (400x360, 18 px title, 11 px rows and tip, 24 px icons)
  anchors bottom-right at x 868..1268, y 262..622, above the sound hint.
  `show_playing` closes the help panel on restart. Game-over / match-result
  and scoreboard panels were scaled down (title 44/36 px, body 16-17 px,
  narrower minimum widths) and still pass the on-screen bounds checks.
- Touch controls: `MobileControls._layout` lifts the resting joystick home
  to `size.y - joy_radius - 140` (at 1280x720: centre (134, 490), radius 90,
  bottom 580) so the thumb pad stays above the bottom HUD strip even with
  the tallest wrapped status panel (top y 607).
- `scripts/heart_bar.gd`: minimum size 104x20; heart cells 7-18 px
  (5 hearts = 18 px cells; larger max-heart pools shrink to fit).
  `scripts/homing_gauge.gd`: minimum size 44x44; every shape scales from the
  radius so the ring, snowball icon and crosshair shrink together.
- Checks: `tests/acceptance_test.gd` `_test_round5_ui` adds 8 HUD checks:
  status, map chip, homing panel, sound hint, cover badge and tutorial panel
  sit in the bottom half; status panel, heart bar, homing panel and homing
  gauge keep their compact sizes; long TDM mode text wraps and keeps clear
  of the map chip; the virtual joystick home sits above the bottom strip;
  and the help panel clears the sound hint. Compile `85 scripts, failed=0`;
  acceptance `ACCEPTANCE checks=1876 fails=1` where the only failure is the
  pre-existing `heart model RigidBody is frozen with physics off`. Not
  viewed: any windowed HUD rendering; layout was checked from control
  rectangles at 1280x720.

## 24b. Round 23: result screen buttons (PLAY AGAIN / MAIN MENU)

- Every game end state uses the shared result overlay in `scripts/hud.gd`:
  solo GAME OVER (Infinite Run, Arena Survival, Santa Hunt), Tutorial
  complete, Story Mode ending, solo Santa Hunt win and the multiplayer match
  result. The overlay now has a centred row with two compact buttons under
  the prompt: `PlayAgainButton` ("PLAY AGAIN") and `MainMenuButton` ("MAIN
  MENU"). At 1280x720 each button is 190x46 px at x 442..632 and x 648..838
  (y 448..494), 19 px text, rounded flat style like the pause menu (sunny
  focus ring, hover and pressed states).
- `GameHUD` emits `play_again_requested` and `menu_requested`. A child
  `MenuInput` (`ResultNav`) moves focus between the two buttons with the
  D-pad / left stick and confirms with A (X / K, or a remapped pad A). It is
  silent while the overlay is hidden and blocked by `UiModal` while a recap
  (victory cinematic, Play of the Game) or the pause menu is in front. Enter /
  Esc and pad Start keep working through `Main`.
- `scripts/main.gd`: `_on_result_play_again` restarts a solo run through
  `_start_new_game` (same as the Start key). On a multiplayer result it
  returns everyone to the lobby right away: the host calls
  `return_to_lobby`, a client sends the new `Net.request_return_to_lobby` RPC
  (`host_request_return_to_lobby` on the host). With no live network session
  (local single-peer match) the match scene reloads. After the Play of the
  Game the host no longer leaves after 0.9-1.6 s: the result screen now
  shows the buttons with a 20 s countdown (`RESULT_LOBBY_RETURN_DELAY`, prompt
  `RETURNING TO LOBBY IN n s...`, host note says what PLAY AGAIN and MAIN
  MENU do) and still returns everyone to the lobby automatically when nobody
  chooses, so no one is left behind. Clients see `WAITING FOR HOST...` with a
  note that PLAY AGAIN asks the host to return now. `menu_requested` uses
  `_leave_to_main_menu` (renamed from `_on_pause_main_menu`, shared with the
  pause menu): it closes the pause menu, leaves a multiplayer session with
  `leave_game()` and goes to the main menu. Focus returns to PLAY AGAIN after
  the Play of the Game closes, after the victory cinematic when no recap
  opens, and after the pause menu closes on a result screen. `show_playing`
  releases the button focus on restart.
- Mobile: `MobileControls` keeps its START-only result mode; the result
  buttons are normal HUD tap targets (touches that miss START pass through)
  and do not overlap the START button.
- Tests: `tests/acceptance_test.gd` adds 21 checks: buttons, size and layout
  at 1280x720, PLAY AGAIN focus on open, request signals, buttons hidden on
  restart; buttons present on arena game over, tutorial complete, story
  result and the multiplayer result; focus restored after the victory
  cinematic and after closing the pause menu; real solo end states pressing
  PLAY AGAIN (restart with full hearts) and MAIN MENU (MainMenu scene, no
  network state changed); and on a local multiplayer result PLAY AGAIN
  reloads the match scene with the result overlay hidden. `tests/mp_test.gd`
  adds 5 checks (host 3: both buttons and the countdown prompt; client 2:
  both buttons and PLAY AGAIN focus after the recap) and now presses the
  client's PLAY AGAIN button to exercise `request_return_to_lobby` on the
  host: both peers return to the lobby from the result buttons.
- Checks: compile `85 scripts, failed=0`; acceptance `ACCEPTANCE checks=1897
  fails=1` where the only failure is the pre-existing `heart model RigidBody
  is frozen with physics off`; WebRTC match test `MP TEST PASSED` (host 177,
  client 152, late 5 checks, 0 failed). Not viewed: any windowed rendering;
  button rectangles, visibility and focus were checked headless at 1280x720.

## 24c. Round 24: compact UI scale everywhere, huge seeded multi-floor mall, upgrade shop, physics props and Do U Lift

- **Compact UI scale on all UI** (`scripts/ui_scale.gd`, `UiScale.FACTOR = 0.84`):
  every CanvasLayer content root is wrapped under a full-size `ScaleHost` and
  scaled down to 0.84 while its logical size grows to `viewport / 0.84`, so
  anchored controls still fill the screen and input maps through the scale.
  Scene-root menus scale themselves the same way (anchors at the top-left,
  grow direction END, size `viewport / 0.84`), and sub-menus opened inside an
  already-scaled menu skip the extra scale (`UiScale.is_scaled`). Template
  Options and Credits windows keep their size, are scaled to 0.84 and centered
  in the viewport after they reparent into their CanvasLayer
  (`SnowballMainMenu._fit_canvas_window`). Applied to
  the pause menu (options window included), upgrade picker, mall shop, dialogue
  balloons, cinematic letterbox, loading screen, replay viewer, Play of the
  Game, death replay, victory cinematic, main menu, map picker, mods menu,
  replays menu, multiplayer menu and on-screen keyboard. The HUD keeps its
  round 22 compact bottom strip. The visual layout was checked from control
  rectangles at 1280x720; no windowed rendering was viewed.
- **Huge seeded multi-floor Snowball Mall** (`scripts/mall_complex.gd`,
  `MallComplex`): built behind the sliding entrance facade from z -46.8 to
  -172 (94 x 125 m) with three floors at y = 0, 6 and 12:
  - four combat shop cells (two on floor 0, one on floor 1, one on floor 2),
    each with its own floor, wing side, position, size, shop name, wall colour,
    cover mix and rival spawn slots seeded by the run;
  - a floor 1 upgrade-shop cell with a kiosk counter, clerk and sign, and a
    floor 2 boss room (Santa's Grotto, 38-42 x 30-34 m) with candy pillars and
    gift cover;
  - a central atrium with stairs (floor 0 -> 1), an escalator (floor 1 -> 2)
    and an automatic glass elevator cycling all three floors; the
    `Neighborhood.surface_height_at` provider walks the kid up and down the
    ramps, floors and elevator;
  - `MallCellDoor` sliding glass doors (`scripts/mall_cell_door.gd`): only
    cell 0 starts unlocked. Clearing each shop's rival wave unlocks the next
    sliding door; clearing cell 0 also opens the upgrade shop and clearing the
    last cell opens the boss room. Unlocked doors disable their collider and
    slide open; `MallComplex.layout_signature()` changes with the run seed.
  - In Santa Hunt and Story the mall is now a 4-wave district. Opening the
    sliding entrance doors with a giant key starts mall wave 1 (`MALL_WAVES = 4`)
    instead of spawning the boss at the entrance. Clearing all four waves
    unlocks Santa's floor-2 boss room; in solo/online Santa Hunt the final wave
    starts the boss, and in Story the confrontation triggers only inside the
    unlocked boss room on the top floor.
- **Rare save spots**: `Neighborhood.SAVE_HOUSE_COUNT = 2`. Each run picks two
  different hunt districts with `Neighborhood.select_save_districts(seed)`
  (own RNG, deterministic for the seed); only those districts get a hollow
  save house with a bed, `SAVE HOUSE` sign, chimney smoke and warm door light.
  The other districts get plain solid houses. The save-house checkpoint
  respawn works as before.
- **Rival money and the mall shop** (`scripts/money_pickup.gd`,
  `scripts/shop_overlay.gd`): knocked-out rivals drop a spinning `MoneyPickup`
  worth $2-$5 (`Main._spawn_money`; host-authoritative in co-op, mirrored as
  coin views on clients). Walking over a coin adds it to the shared run money
  (`Main._money`, HUD `$n`). Rival money only drops in the co-op/Santa Hunt
  mode that has the mall shop; solo Infinite/Arena/tutorial rivals do not drop
  money. The floor 1 shop cell sells three upgrade cards rolled from a
  shop RNG seeded by the run seed (`_coop_seed`) for $18, $27 and $36; each
  card is bought once per run, spends money, applies the upgrade to the kid
  and shows `SOLD` / greys the button when unaffordable. One-time cards the
  kid already owns are refused. In online co-op the host owns the shared money
  and sold flags: snapshots carry the offers, prices and sold flags, a client
  purchase sends `coop_shop_buy` to the host, and the host validates it,
  deducts the money and broadcasts `coop_shop_bought` so the buyer's kid gets
  the card. Opening the shop pauses a solo run and freezes the local kid in
  co-op; leaving it resumes play. The shop cell only becomes available after
  mall shop 1 is cleared.
- **Healing past 5 hearts fixed**: `Player.heal()` and `HeartPickup` use
  `player.max_hearts`, so a kid with +1 HEART cards (max 6, 7, ...) can heal
  back up to the upgraded maximum instead of stopping at 5. Acceptance checks
  cover 7 max hearts healing via `heal()` and a real `HeartPickup` at 5/7, and
  capping at 7.
- **Jump onto cover**: a descending jump whose feet cross the top of a live
  cover footprint (car, snowbank, bench, gift stack, bin, fort or physics prop)
  lands the kid on top instead of pushing them out at ground level. Walking off
  the footprint drops the kid back to the floor/provider height. The old
  low-cover landing test now checks landing on the cover top.
- **Knock-over physics props** (`scripts/physics_prop.gd`, `PhysicsProp`):
  RigidBody3D trash cans (4 HP, 0.95 m tall) and cardboard boxes (2 HP,
  0.64 m tall) live in the neighborhood districts, streamed Infinite Run
  segments and the mall atrium/shop/combat cells. They join the `cover` group
  (blocking snowballs and giving cover), push when walked into, take a shove
  and damage from snowball hits (`Snowball` calls `take_snowball_hit`), tip
  and slide, and break apart into a puff after enough damage (leaving `cover`).
- **"Do U Lift" upgrade** (`Upgrades` id `do_u_lift`, one-time card): tap A
  near a liftable trash can or box to wear it as a shield (`Player` shield):
  - it blocks all damage while worn (temporary invincibility), then falls off
    when its durability reaches 0; the prop is consumed, so the kid must find
    another prop;
  - trash cans have 6 shield HP; boxes have 4 shield HP (weaker);
  - box shields soak up snow: +0.055 wetness/s ambient and +0.30 per absorbed
    hit; at wetness 1.0 the box breaks on its own; trash cans do not get wet;
  - the HUD shows `TRASHCAN SHIELD hp/max` or `BOX SHIELD hp/max • WET n%`;
    the kid wears the matching prop visual and a `Label3D` prompt (`A: LIFT
    TRASHCAN` / `A: LIFT BOX`) appears near a liftable prop when Do U Lift is
    owned. Rival KO drops, card rolls and purchase are covered in the Round 24
    acceptance checks.
- **Round 24 checks** (Godot 4.8, headless): `tools/compile_check.tscn` reports
  `compile_check: 91 scripts, failed=0`. `tests/acceptance_test.tscn` reports
  `ACCEPTANCE checks=1997 fails=1` with 0 script errors; the only failure is
  the pre-existing `heart model RigidBody is frozen with physics off` check.
  The Round 24 checks are in `_test_round24` in `tests/acceptance_test.gd`.
  `bash tests/run_mp_test.sh` reports `MP TEST PASSED` (host 177, client 152,
  late joiner 5 checks, 0 failed). No windowed run was made, so the scaled UI
  and the mall were not viewed visually; only headless control rectangles and
  runtime checks were verified.

## 24d. Round 24 fixes: SimpleDungeons area and mall generation, real traversal and deferred waves

- **SimpleDungeons addon** (`addons/SimpleDungeons/`, enabled in
  `project.godot`): copied from `https://github.com/majikayogames/SimpleDungeons`
  (CC0), with its sample assets removed. It now generates both the
  neighborhood area and the mall from project prefab rooms under
  `scenes/dungeon_rooms/` and `scripts/dungeon_rooms/`.
- **Generated area** (`scripts/neighborhood.gd`): `DungeonGenerator3D` uses a
  13 x 13 grid with 16 x 16 x 4 m voxels (208 x 208 m). Seven 3 x 3 room
  blocks (48 x 48 m) hold six districts and the mall forecourt lot; 1 x 1
  street corridor tiles connect them. The lot is placed on a random perimeter
  edge and slot (`[1, 5, 9]`) with a matching rotation; the six district
  rooms are shuffled across the remaining slots and rotated at random. Area
  rooms open in the middle of each face; 21 gates connect them (four per
  a1..a5 plus the `g_a5_mall_0` lot gate; a0 is the open spawn district).
  `Neighborhood.layout_signature()` fingerprints the rooms, rotations, gates
  and mall layout. The mall attaches outward behind the lot's back face, so
  its world position and yaw follow the lot. Ground, outer walls, world
  bounds, houses, cover, lights and spawn points all use the generated
  layout instead of fixed world coordinates.
- **Generated mall** (`scripts/mall_complex.gd`): `DungeonGenerator3D` uses an
  8 x 3 x 10 grid with 12 x 6 x 12.5 m voxels (96 x 125 m, floors at y = 0, 6
  and 12). Fixed logical rooms find a fit with retries over four seeds: lobby
  on floor 0, four shop combat cells cloned from one shop prefab (floors 0,
  0, 1, 2), upgrade shop on floor 1, boss room on floor 2, a stair room
  (floor 0 -> 1), an escalator room (floor 1 -> 2) and an elevator room
  serving all three floors. `MallComplex.layout_signature()` changes with the
  seed. The rooms are detached from the generator's demo scene and added
  under the mall interior root at y = 9.
- **Traversal fixed**:
  - `RoomGeometry.build_walls_with_openings` merged every wall cut into one
    piece, so every door and stair opening was filled by a solid wall. The
    merge is removed: door gaps are cut at the real door position, upper
    floors have slab holes at the stairwell, escalator and shaft, and the
    floor slabs collide correctly.
  - Stairs and escalator carry the kid along real ramp geometry through
    `surface_height_at` (bottom landing, linear ramp, top landing and the
    landing rectangles past both ends), so the kid walks up without jumping.
    The ramps are wider, landing pads reach the side walls, and sloped
    collision barriers run along both ramp edges, so the kid cannot step off
    the side into the open floor hole.
  - Shops are dressed prefab rooms with counters, shelves, signs, lights and
    seeded cover, not bare shells.
  - The elevator is an `AnimatableBody3D` named `ElevatorPlatform` with
    collision. It moves at 2.6 m/s in `_physics_process`; players can call it
    from a floor landing or wait on it. It cycles up and down with direction
    reversal at the top and bottom and a 2.0 s dwell. Safety rails are visible
    except at the stopped floor. The floor 0 rails start open (the car starts
    at floor 0), and the surface provider returns the platform height (or the
    walkable landing ring around the open shaft on the upper floors), so the
    kid can board at load and ride the moving platform between floors.
  - Failed SimpleDungeons attempts free their detached room container instead
    of leaking it, and `MallComplex.build()` clears every cached room, door,
    roof and elevator reference before a rebuild.
  - Known limit: the elevator simulation is local to each peer. Online co-op
    does not broadcast elevator position, so two peers can call it
    independently; local solo, Story and same-PC play ride one shared car.
- **Top-down mall cutout** (`shaders/mall_cutout.gdshader`,
  `MallComplex._install_cutout_materials`): while the local kid is inside the
  mall, all opaque mall meshes use a surface override with a small spatial
  shader. Its fragment step discards every fragment in a vertical cylinder
  above chest height (`CUTOUT_RADIUS = 10.0` m, `CUTOUT_HEIGHT = 1.2` m above
  the feet), so upper floor slabs, ceilings, walls and the roof no longer hide
  the kid from the top-down camera. The radius is sized for the camera offset
  (16.5 m up, 11 m back): the floor 2 slab crosses the view line about 8 m
  behind a kid on floor 0, so a smaller circle would leave the top floor in
  the way. The cutout turns off in the shoulder/aim view (`Main._update_roof_reveal`
  checks `FollowCamera.is_aiming_view()` and the aim blend), on the top floor
  (no floor slab is above the kid) and outside the mall. Meshes with a
  `material_override` get their override replaced, so door frames, lintels and
  car headlights are cut too. The shader keeps lighting simple (albedo,
  roughness, metallic, emission) and uses one world-space varying plus
  `discard`; it has no screen textures, depth textures, stencil or other
  advanced passes, so WebGL2 renders it safely. Transparent glass materials
  keep their normal materials.
- **Deferred rival waves** (`scripts/main.gd`): opening a plot or the mall
  doors no longer spawns rivals at once. `_hunt_wave_pending` holds the wave
  and the toast adds `ENTER TO START`. `_hunt_wave_entry_check()` scans living
  local and remote players (`_hunt_player_nodes`); a wave spawns only when a
  player enters the active district or the active mall shop cell. Clients see
  the same pending hint. The fallback respawn/fallback spawn points use the
  generated `player_spawn_points`, and `StoryDirector` checks the mall by
  `is_inside_mall` plus floor height instead of fixed coordinates.
- **Tests and docs**: acceptance checks cover the addon and enabled plugin,
  generated room counts, generation determinism and seed-varied mall/district
  placement, the mall lot gate, dynamic roof/interaction points, ramp surface
  heights, a real kid walking up the stairs with movement input, ramp
  colliders and side barriers, floor 0
  elevator rails and a clear boarding ray at load, elevator movement, rails,
  landing ring and a kid riding the platform to floor 2 and back, the
  WebGL-safe top-down cutout (shader, radius, full opaque-mesh coverage
  including overrides, aim/top-floor/outside on/off states), deferred waves
  in co-op, Story Mode and mall shops, and the Story
  end-to-end flow.
  `README.txt` and this section describe the new layout and controls. The
  full acceptance run passed 2044 checks with only the known heart-model
  check failing. Both the mall and the UI were checked headlessly (physics
  probes, surface heights and simulated player nodes); they were not viewed
  in a window.

## 24e. Round 24 fixes: seamless cells, walkable stairs and leg IK

- **Cell stitching** (`scripts/dungeon_rooms/street_corridor_room.gd`,
  `district_block_room.gd`, `mall_lot_room.gd`, `mall_dungeon_room.gd`):
  the visible "preview cell squares" came from per-cell inset floors. Street
  corridor cells now lay one full-cell `StreetTile` (16 x 16 m, no inset
  `StreetTileSnow`); district blocks and the mall forecourt lot lay paved
  floors over the whole cell under the walls (48 x 48 m, flush with the
  street top), so every gate and entrance threshold has continuous paving;
  mall lobby, shop, upgrade and boss floors span their full room cells under
  the walls (`_inner_floor`, top flush with the slab visual at 0.041 m); mall
  corridors add no `MallTile` over the continuous floor slab. Neighbouring
  cells now meet edge to edge with no snow trench at the 21 gates.
- **Stairs and escalator cells are walkable**:
  - `Main._ready` built the neighborhood before `Player.new()`, so the first
    run never got `player.surface_provider` (it only worked after a
    restart). The provider is now wired right after the player is created
    and kept for online co-op in `_setup_multiplayer`.
  - Stair and escalator rooms (`is_stair_room` prefabs) build a sloped
    `StaticBody3D` ramp collider (`StairRampCollision` /
    `EscalatorRampCollision`, BoxShape3D 0.3 m thick, layer 1) along the ramp
    run plus flat landing colliders at both doors (`StairLandingCollisionBottom`
    / `StairLandingCollisionTop`, 1.0 m deep, 0.3 m past the room boundary),
    so movement collision matches the steps and closes the upper-floor hole
    seam next to rotated stair cells.
  - Geometry and provider were aligned: the walkable ramp runs from 0.7 m
    inside each door (tread tops sit on the ramp line at each tread centre),
    0.7 m flat landing strips sit at both doors, the mall provider returns
    the exact ramp/landing height from xz (no feet-height gate), and the
    handrail/glass/barrier slope sign is fixed (`+slope`).
  - Acceptance replaces the old teleport probe with real D-pad input: a kid
    walks from floor 0 to floor 1 in under 260 physics frames, max height
    step 0.043 m per frame (smooth), and a ray check finds both ramp
    colliders.
- **Leg IK** (`scripts/kid_model.gd`, `scripts/player_pawn.gd`,
  `scripts/player.gd`): `KidModel` adds a `TwoBoneIK3D` (`SkeletonModifier3D`
  / `IKModifier3D`) named `LegIK` under the 25-bone skeleton with two leg
  settings: `UpperLeg_L -> LowerLeg_L -> Foot_L` and the right leg, knee pole
  direction `SECONDARY_DIRECTION_PLUS_Z` (knees bend forward). `LegTargetL/R`
  and `KneePoleL/R` `Marker3D` nodes are skeleton children; the targets sit
  on the animated foot pose each frame plus the ground height difference
  under that foot (`Player.leg_ground_at`: cover top, mall floor provider,
  else feet level), clamped to 0.42 m. IK `influence` blends from 0 on flat
  ground to 1 at 0.07 m difference with eased offsets and weights, so the
  walk/run/crouch/aim clips keep their stride and swing. The model's
  `process_priority` is 10 (after the child `AnimationTree` at 0), so the
  targets use the current frame's animated foot pose, not the previous
  frame's. The IK switches off while jumping, downed (ragdoll) and during
  victory clips; the model starts with it off until the Player sets its
  ground query. Acceptance checks the IK rig, weight 1.0 and 0.004 m foot
  target error on 0.24 m raised ground, fade-out on flat ground, off while
  jumping, and weight 0.97 during the real stair walk. The modified foot pose
  is read in `skeleton_updated`.
- **Checks and docs**: compile check 96 scripts, 0 failed; acceptance
  `ACCEPTANCE checks=2067 fails=1` (only the pre-existing heart-model check;
  0 `SCRIPT ERROR`); WebRTC match test host 177 / client 152 / late 5 checks,
  0 failed, `MP TEST PASSED`. `README.txt` and this section are updated. The
  new cell edges, stairs and IK were checked headlessly (physics probes,
  pose reads, simulated player input); not viewed in a window.

## 24f. Round 25: street and parking lot textures, mall z-fighting fix and street traffic

- **`.agents` ignore**: `.gitignore` ignores `.agents/`; the folder stays
  untracked and absent from `origin/main`.
- **Mall z-fighting fix** (`scripts/mall_complex.gd`,
  `scripts/dungeon_rooms/mall_dungeon_room.gd`): the room `_inner_floor` top
  (`floor_y + 0.041`) was exactly coplanar with the `MallFloorVisual` slab top
  (`fy + 0.041`) over every lobby, shop, upgrade and boss room cell, and the
  lower `StairLanding` visual box overlapped the stair slab top. `MallComplex`
  now keeps `_floor_visual_holes` (reset in `build()`, marked in
  `_bind_generated_layout` through `_mark_visual_hole()` for room cells with
  their own walkable floor); `_build_floor_slabs` skips those cells in the
  visual slab runs, while the collision slabs stay continuous. Room floors
  stay flush at 0.041 m with the corridor slabs. The duplicate lower
  `StairLanding` visual box is removed (the upper landing stays).
- **Street and parking lot textures** (new
  `shaders/street_texture.gdshader`, `shaders/parking_lot_texture.gdshader`;
  `GameVisuals.street_mat()` / `street_mat_for()` / `parking_lot_mat()` cached
  shader materials):
  - `StreetTile` (`scripts/dungeon_rooms/street_corridor_room.gd`) gets a
    per-tile street material from `Neighborhood._apply_street_textures()`
    (called after `_bind_area_layout`): `street_mat_for(center, use_v, use_h)`
    uses the real generated corridor neighbours (N/S -> `use_v`, E/W ->
    `use_h`, both -> crossing tile) and the tile centre (`tile_center`), so
    street lines on any grid row/column, including off-grid corridor blocks
    filled by the generator (for example seed 7's street at z=-48), get
    asphalt. The shader paints asphalt noise/speckle, darker wheel tracks,
    snow against the curb, dashed yellow centre lines along each arm, white
    edge lines, zebra crosswalks across crossing arms, pavers/seams, curbs and
    drifted snow sidewalks; world-space coordinates keep noise, dashes, seams
    and crosswalks continuous across neighbouring tiles.
  - `MallPlaza` (`scripts/dungeon_rooms/mall_lot_room.gd`, 48 x 48 m) uses the
    parking lot shader with lot-local coordinates from the mesh vertices
    (`lot_uv = VERTEX.xz / lot_size + 0.5`, `lot_size = 48.0`), not the BoxMesh
    atlas UVs: asphalt, two driving aisles with dashed yellow centre lines and
    tyre tracks, four rows of parking bays with white dividers, two blue
    accessible bays, zebra crossings at the gate and mall ends, a central
    snow-covered promenade from the gate to the mall doors and a snowy
    perimeter rim. Both shaders use simple per-fragment maths only (no screen
    or depth textures, no reversed `smoothstep` edges), so they work on
    WebGL.
- **Street traffic and riding**:
  - `TrafficCar` (`scripts/traffic_car.gd`, `AnimatableBody3D`, layer 1,
    group `traffic_cars`) is a moving box-collider car (roof top `1.56` m,
    `supports_xz` / `top_y` / `last_move_delta`) with a snow-topped car model
    and spinning wheels. `StreetTraffic` (`scripts/street_traffic.gd`)
    finds straight corridor runs of 3+ cells, picks the 3 longest runs and
    spawns up to 6 cars in both directions in the right-hand lane (`2.4` m
    from the centreline, 5.8 m edge margin), using a seeded RNG
    (`seed ^ 0x54524146`) so every run keeps its traffic. Cars loop at the
    route ends (teleport back with no carry delta) and skip kids with a zero
    `speed`. `TrafficCar._should_yield()` gives simple right-of-way: a car
    waits behind a parallel car ahead, and at perpendicular crossings the car
    nearest to (or already through) the crossing goes first, with the lower
    scene index breaking an exact tie. The rule is stateless, deterministic
    for co-op and cannot deadlock; a waiting car skips movement and run-over
    for that frame.
  - Run-over (`TrafficCar._check_run_over`, `Player.take_hit` third
    `knockdown` argument): a moving car that reaches a standing kid on the
    ground calls `take_hit(1, direction, true)`. A non-lethal knockdown costs
    one heart, sets `knocked_down` for `KNOCKDOWN_TIME = 1.4` s, spawns the
    `KidRagdoll` and sets collision layer and mask to 0 and gives
    `KNOCKDOWN_INVULN = 2.2` s of invulnerability. `_recover_from_knockdown()`
    stands the kid up at the ragdoll hip xz, restores `BODY_MASK` and ends the
    ragdoll; a lethal hit still uses the normal downed flow.
  - Riding (`Player.standing_car`, `_check_car_landing`,
    `_apply_ground_support`): a descending jump whose feet cross a car roof for
    the first time lands on the car, sets `standing_car`, disables leg IK and
    carries the kid by `car.last_move_delta()` each physics frame; the car
    skips riders in `_check_run_over`. Walking or jumping off clears
    `standing_car` and the kid drops back to the street. `leg_ground_at`
    returns the car roof under a rider. Kids on other covers or in the air are
    not hit, and cars are not in the `cover` group.
- **Neighborhood wiring** (`scripts/neighborhood.gd`): `_apply_street_textures()`
  runs after `_bind_area_layout()`; `_compute_traffic_runs()` runs after
  `_build_district_grounds()`; `_build_street_traffic()` runs after
  `_build_trees()` and builds `StreetTraffic`; lane rectangles are added to
  the keep-clear list before covers are placed. `traffic_cars()` and
  `traffic_runs()` read the result.
- **Checks and docs**: compile check 98 scripts, 0 failed; acceptance
  `ACCEPTANCE checks=2091 fails=1` (only the pre-existing heart-model check;
  0 `SCRIPT ERROR`); WebRTC match test host 177 / client 152 / late 5 checks,
  0 failed, `MP TEST PASSED`. `_test_round25` in `tests/acceptance_test.gd`
  covers the `.gitignore` rule, both shaders and WebGL safety, per-tile street
  materials with matching centres and road axes, the 48 m parking lot mesh and
  lot-local coordinates, seed 7's off-grid street tiles and cars driving on
  them, traffic runs, right-hand lanes and both directions, driving, cars
  yielding without box overlaps for 5 s, run-over (one heart, ragdoll,
  collision off, recovery), a real timed jump onto a moving car roof (no test
  teleport), riding it, leg IK on the roof, jumping off safely, and no coplanar
  floor overlaps in a seeded mall. `README.txt` and this section are updated.
  The textures, floor surfaces and cars were checked headlessly (shader load,
  probes, acceptance checks); not viewed in a window.

## 24g. Round 26: lived-in Snowball Street, Blender signs, mini-map, dynamic music and Infinite Dungeon

- **Full street grid** (`scripts/neighborhood.gd`): SimpleDungeons only routes
  the corridors its spanning tree needs, which left missing crossings and
  isolated corridor tiles painted as sidewalk. `_fill_street_grid()` runs after
  `_bind_area_layout()` and clones `street_corridor.tscn` into every empty
  street-line cell (rows and columns 0, 4, 8 and 12 of the 13 x 13 grid), adds
  every street cell to the keep-clear list and tags its real neighbour axes for
  the asphalt shader. All 88 street cells now have a corridor tile and all 16
  intersections exist. `_build_street_dressing()` places non-colliding street
  dressing (benches, hydrants, mailboxes, snowmen, planters, bins) at sidewalk
  corners.
- **Traffic inside the playable area** (`scripts/street_traffic.gd`,
  `scripts/traffic_car.gd`): traffic runs are ranked so the inner street lines
  (`INNER_LINES = [4, 8]`) nearest the player spawn come first, putting all
  six seeded cars on the streets around South Gate. A car that runs into a
  rival kid in the `enemies` group knocks them out (`take_hit(99, dir)`); hits
  on the kid or a rival emit `victim_hit(kind)` and Main plays the new `honk`
  sound.
- **Clues are optional** (`scripts/story_director.gd`): witness talks work in
  both the `explore` and `search` stages, `_update_search()` runs from the
  start of explore, and `_begin_confrontation()` accepts either stage. Santa
  still stays hidden until `hunt_hideout_ready()` (the hideout district is
  cleared / the mall doors are open and all mall shop cells are cleared), so
  the kid can fight Mall Santa with zero, one, two or all three clues.
  `clues_done` stays as the three-clue flavour beat.
- **Infinite Dungeon replaces solo Arena Survival** (`scripts/game_modes.gd`,
  `scripts/main.gd`, `scripts/leaderboard.gd`): `GameModes.DUNGEON =
  "dungeon"` is a solo mode on every installed map; `SOLO_MODES = [TUTORIAL,
  DUNGEON, INFINITE, COOP]` puts Tutorial first, and the map picker opens on
  Tutorial. `ARENA` stays a known mode for the Mods menu sandbox but is no
  longer offered in the picker. `GameMaps.modes_for_map()` lists `dungeon` on
  every map. In Dungeon, Main builds a fresh seeded Santa Hunt neighborhood,
  opens every gate, shows the mini-map and runs endless clear-based waves
  (`_setup_dungeon`, `_update_dungeon`, `_spawn_dungeon_enemy`, wave size
  `min(12, 2 + wave)`, 0.9 s break and an upgrade pick per cleared wave).
  One life: zero hearts ends the run at once; the result shows
  `WAVE n • KNOCKOUTS n • n s SURVIVED • 1 LIFE`, submits the score
  (`100 per KO + 2 per second + 25 per cleared wave`) to `Leaderboard`
  (top 10 JSON in `user://leaderboard.cfg`, `path_override` for tests) and
  shows the leaderboard table with the new rank highlighted.
- **Global wave counter** (`scripts/main.gd`): Santa Hunt and Dungeon use one
  `_hunt_global_wave` for the whole run. Clearing a district plot wave or
  starting the boss increments it; the wave is broadcast with `global_wave` in
  `coop_state` and `coop_next`, applied on clients and shown in toasts and the
  boss start. The old per-district wave resets are gone.
- **Mini-map** (new `scripts/minimap.gd`, HUD wiring in `scripts/hud.gd` and
  `scripts/main.gd`): a 13 x 13 draw widget in the top-right HUD corner shows
  grey undiscovered cells, blue-grey visited/revealed cells, green completed
  cells, a red danger cell where the kid died while rivals were within 32 m,
  and the kid's cell/arrow. Completed wins over danger: clearing a district or
  a fenced neighborhood removes its red mark; cleared districts (co-op district
  state) and cleared Infinite Dungeon neighborhoods are green. `Minimap.set_state(revealed, completed, danger, player_cell, yaw,
  labels)` / `cell_state` / `cell_color` / `legend_color` / `clear`.
  Main rebuilds the state every 0.08 s while walking, reveals the current cell
  and its neighbours, labels revealed districts, pings on a new district and
  shows the widget for Santa Hunt and Infinite Dungeon only.
- **Dynamic music and sound pass** (new `scripts/dynamic_music.gd`,
  `scripts/game_audio.gd`): `DynamicMusic` (`AudioStreamPlayer`) builds an
  `AudioStreamInteractive` with three generated `AudioStreamWAV` clips
  (`explore`, `combat`, `boss`) and crossfade transitions (immediate/next
  beat/next bar); `set_state`, `current_state` and `playing_clip_name` drive
  it. Main swaps states as waves, fights and Mall Santa start and stop.
  `GameAudio` now has 16 voices and 18 more procedural sounds: `honk`,
  `splat`, `shopper_gasp`, `shopper_grunt`, `shopper_scream`, `push`,
  `ui_move`, `ui_confirm`, `ui_back`, `minimap_ping`, `door_open`,
  `gate_open`, `bell`, `coin`, `highscore`, `dungeon_start`, `boss_roar` and
  `ambient_mall`. These are wired into play: UI move/confirm/back (including
  default Enter and pad A, Esc/Start and remapped A/B), coin pickup, gate and
  mall door opening, door bell, boss roar, shopper-hit splat and mall
  ambience, plus car honks, shopper gasps, grunts and screams, pushes,
  mini-map pings, high score, dungeon start and the dynamic music.
- **Blender environment signs** (`tools/blender_build_signs.py`,
  `scripts/env_sign.gd`, `models/signs/*.glb`): each sign is a real Blender
  `FONT` (text object) extruded, converted to a mesh and exported as GLB
  (54 meshes: `snowball_mall`, `mall_sub`, `directory`, `upgrade_shop`,
  `santas_grotto`, `stairs`, `escalator`, `elevator`, `floor_1..3`, 24
  `bay_*` signs that exactly name every storefront bay, the combat shop
  signs (`shop_toy`, `shop_bakery`, `shop_books`, `shop_gifts`,
  `shop_sports`, `shop_sweets`, `shop_coffee`, `shop_food_court`,
  `shop_arcade`, `shop_winter`), the generic fallback and the arena signs). `EnvSign.make()` instances the GLB,
  assigns a shared emissive `StandardMaterial3D` (emission map
  `models/signs/sign_emission.png`, energy 2.5) and adds an `OmniLight3D`
  named `SignGlow` that casts the sign colour onto nearby geometry;
  `EnvSign.make_text()` is a Label3D fallback. The street mall signs, the mall
  facade, lobby directory, every shop cell sign, the upgrade shop, Santa's
  Grotto, stair/escalator signs, floor signs, elevator sign and every
  storefront bay sign now use these meshes; the mall has no Label3D
  environment signs left.
- **Lived-in mall and shoppers** (`scripts/mall_complex.gd`,
  `scripts/dungeon_rooms/mall_dungeon_room.gd`, `scripts/mall_shopper.gd`):
  27 storefront bays (24 distinct bay names, each with its own Blender sign
  mesh) and ten combat store themes, carpeted clear walkways, benches,
  planters, fairy lights and 15 neutral shoppers (happy or stressed moods) in
  the `shoppers` group. Shoppers hold mall-local waypoints and convert them
  to world space through the shopper root, so they walk their loops, flee and
  push correctly with the mall at any position and yaw. Player snowballs hit shoppers through
  `MallShopper.on_snowball_hit()` (splat + reaction sound): they ragdoll with
  `KidRagdoll`, get up, then flee or shove the kid (`Player.apply_push`, a
  knockdown with no heart loss). Main wires shopper gasp, push, grunt and
  scream sounds.
- **Global wave and optional clue presentation**: the HUD status line, wave
  upgrade cards and HUD wave label show the global wave counter (the co-op
  status line keeps plot progress as `PLOT x/y`); mall shop doors show the
  store name only; Infinite Dungeon advances the global counter with each
  wave. The story objective switches to `CLUES OPTIONAL d / 3` once Santa's
  hideout is ready. The red mini-map death cell clears as soon as no rival
  is left near it, and the death mark is set once per lethal hit.
- **Lived-in static maps**: street, park and plaza arenas get non-colliding
  `LivedInDecor` corner benches, snowmen, planters and warm lamp posts.
- **Menu motion and ragdoll backdrop** (`scripts/menus/menu_style.gd`,
  `scripts/menus/snowball_main_menu.gd`, `scripts/menus/map_picker.gd`,
  `scripts/menu_battle.gd`, `scripts/ui_modal.gd`, `scripts/pause_menu.gd`):
  `MenuStyle.fresh_tween/cancel_tween/stagger_in/pop_in/add_focus_lift`;
  main menu buttons stagger in and lift on focus, picker cards pop in and
  lift, modals fade/pop, pause/help panels animate, and the menu battle
  backdrop kids knock each other into `KidRagdoll` ragdolls
  (`ragdoll_count()` / `total_ragdolls()`).
- **Checks and docs**: `_test_round26` in `tests/acceptance_test.gd` covers the
  street grid (88/88 street cells, all 16 crossings), inner-street traffic,
  `victim_hit` honk signals and rival run-over, optional clues, mini-map
  states/colours/precedence and Main's danger/green logic, the global wave
  counter, dynamic music clips and switching, all 18 new sounds, the Blender
  sign meshes with emissive material and `SignGlow`, mall mesh signs and
  shoppers (hit, ragdoll, get up, push without heart loss), menu motion
  helpers and source wiring, all 24 bay signs and the arcade/winter theme
  signs, shopper walking toward waypoints in a mall placed off the origin
  with a yaw, the red death cell set and then cleared in the dungeon, and
  the dungeon advancing the global wave. Existing picker, tutorial, story
  and dungeon checks were updated for the Tutorial-first picker, Infinite
  Dungeon and `modes_for_map` lists. Compile check: 103 scripts, 0 failed. Acceptance
  suite: `ACCEPTANCE checks=2145 fails=1`; the only failure is the
  pre-existing `heart model RigidBody is frozen with physics off`; 0
  `SCRIPT ERROR`. WebRTC match test: host 177, client 152, late joiner 5
  checks, 0 failed, `MP TEST PASSED`. `README.txt` and this section are
  updated. Not viewed in a window: there is no display, so the new shaders,
  Blender signs, mini-map, shoppers, menu motion and ragdolls were checked
  headlessly only.

## 24h. Round 27: Phantom Camera, mall culling + grid stores, mall mini-map, Blender models everywhere and LMMS music

The user asked for the last large polish pass: fix the z-fighting slab
at the mall entrance, cull the mall exterior and other floors while the kid
is inside, fill the mall with a real grid of stores that each have an
interior and colliders, make the mini-map work inside the mall, replace
primitive-shape visuals with Blender 3D models, add the Phantom Camera
plugin for dialogue/cutscene punch-ins, replays and Play of the Game, and
use the `/lmms-midi` skill to turn the saved LMMS project into better music.

- **Mall entrance** (`scripts/neighborhood.gd`,
  `src/mall_doors_parts.py`, `models/mall_doors.glb`,
  `scripts/dungeon_rooms/mall_dungeon_room.gd`,
  `scripts/dungeon_rooms/mall_lot_room.gd`): `_build_mall_from_lot` now
  computes the forecourt direction (`Basis(UP, mall_yaw) * (0, 0, 1)`), puts
  the sliding door model at the entrance facing the forecourt (`rotation.y
  = mall_yaw + PI`, because the model front is -Z) and places the flat
  `SNOWBALL MALL` sign and subtitle above the doors on the forecourt side
  (they used to spawn inside the lobby). The duplicate neighbourhood
  doorstep was removed; the door GLB no longer carries the `floor_mat`
  slab that overlapped the pavement. The lobby welcome mat moved fully
  inside (top 0.083, ending 0.7 m behind the mall front), the lobby runner
  ends 0.2 m before the mat, its gold trims sit 1 cm outside it with a 2 mm
  higher top, and the lot `MallPlazaWalk` and `MallStep` start 12 mm above
  the 48 x 48 m `MallPlaza` with distinct tops (0.102 and 0.122). No two
  floor-level boxes overlap with a shared top plane or interpenetrate.
- **Interior / exterior culling** (`scripts/mall_complex.gd`): the old
  cylinder cutout shader is no longer installed (`cutout_active()` stays
  false for compatibility). `update_view(viewer_positions)` uses the local
  player (`viewer_positions[0]`): outside, only the shell root (outer walls,
  facade, pillars, windows, sign) and roof render and the interior root is
  hidden; inside, the shell and roof are hidden and only `_floor_roots` for
  `floor_at(player)` renders. Rooms and corridor rooms render only when
  their floor range covers the current floor, so the two-floor stair room
  shows on floors 0 and 1 and the escalator room on floors 1 and 2. Doors
  and shoppers show only on their own floor; the elevator platform shows on
  every floor and only the current floor's rails show.
- **Grid of stores with real interiors** (`scripts/mall_complex.gd`):
  the open walkable cells on every floor are filled with a seeded grid of
  small stores on a 2.8 m module (`STORE_MODULE`, four modules per 12 m
  cell edge with 0.4 m piers). Seeded patterns such as `[2, 2]`, `[3, 1]`,
  `[1, 3]`, `[2, 1, 1]` and `[1, 1, 1, 1]` give stores 2.8 m, 5.6 m and
  8.4 m wide and 3.8 / 4.2 / 4.4 m deep, about 79-84 stores per mall. Each
  store has a `StoreFacade` StaticBody3D (panels left and right of the
  doorway plus a lintel, doorway gap 1.8-2.0 m free of colliders), solid
  `StoreWallLeft`, `StoreWallRight` and `StoreWallBack` colliders, a
  `StoreFloor` 2 mm above the slab, a `StoreInterior` with soffit, door mat
  and 1-3 `MallPropLibrary` fixtures, a `StorefrontPanel` (Blender
  `mall_facade_a..d` kits for 5.6 m stores, `mall_facade_kiosk` for 2.8 m
  kiosks and `mall_facade_wing` panels for 8.4 m stores, with the code-built
  facade only as a fallback when a GLB is missing) and its own flat 3D
  `MallStoreSign` Label3D.
  Store cells skip room-door exit cells and the front row so every room
  door, corridor, stair, escalator and elevator stays reachable; the four
  big combat shop cells keep hosting the rival fights.
- **Mini-map mall mode** (`scripts/minimap.gd`, `scripts/hud.gd`,
  `scripts/main.gd`): `MallComplex.minimap_data(floor_i)` returns `{floor,
  floor_count, bounds: Rect2(-48, -60, 96, 120), rects: [{kind, x0, z0, x1,
  z1, label, cleared}]}` in mall-local metres with kinds `walk`, `lobby`,
  `combat` (cleared flag), `upgrade`, `boss`, `stair`, `escalator`,
  `elevator`, `store`; `floor_at(pos)` returns the floor of a world point.
  `Minimap.set_mall_state(layout, player_local, player_yaw_local)` draws an
  aspect-preserving `MALL FLOOR n` floor plan with per-kind colours, green
  cleared combat stores, labels fitting in their rect, and a gold player
  arrow; `set_state()` returns to the 13 x 13 neighbourhood grid. `GameHUD`
  adds `update_mall_minimap` / `clear_mall_minimap` (pending state applies
  when the widget is shown); `main.gd._update_minimap` switches to the mall
  floor plan while `mall.is_inside_mall(player.global_position)` and feeds
  the player's mall-local XZ and yaw.
- **Phantom Camera** (`addons/phantom_camera` v0.12.1.1, autoload
  `PhantomCameraManager`): `scripts/camera_follow.gd` keeps every existing
  `FollowCamera` member but now builds a `PhantomCameraHost` and three
  `PhantomCamera3D` nodes at runtime: `ChasePhantomCamera` (priority 10,
  simple follow + look-at with damping), `AimPhantomCamera` (priority 20,
  posed per frame from the shoulder aim math, FOV 60) and
  `ShotPhantomCamera` (priority 50, cinematic tweened punch-in). New API:
  `begin_dialogue_shot(speaker, listener, options)`, `end_dialogue_shot()`,
  `begin_cinematic_shot(focus, second, style, options)`, `end_cinematic_shot()`,
  `punch_in`, `is_dialogue_shot_active`, `is_cinematic_shot_active`,
  `is_shot_active`, `shot_focus`, `shot_second`, `shot_style`, `shot_pose`,
  `host_node`, `chase_pcam`, `aim_pcam`, `shot_pcam`, `active_pcam`,
  `is_phantom_driven`. Styles: `two_shot` (keeps the speaker on the current
  screen side), `close_up`, `wide`. `StoryDirector` frames witnesses and
  the narrator on talk balloons and each letterboxed cinematic cue, 
  `StoryNpc` delegates `begin_talk_shot` / `end_talk_shot`, and
  `TutorialDirector` punches in on Coach Frost + kid for 1.6 s per line.
  `scripts/replay/replay_camera_rig.gd` gives the replay playback one
  `PhantomCameraHost` with FOLLOW / PLAYER / FLY manual `PhantomCamera3D`s
  plus `orbit`, `close`, `action` and `dolly` cinematic shots chosen
  deterministically from replay time (`set_cinematic_enabled`, 
  `current_shot_name`); `PotgOverlay` and the highlight renderer turn the
  cinematic direction on, and `ReplayViewer` falls back to the manual mode
  camera on scrub/step/mode change. `VictoryCinematic` uses a host with a
  tweened `PCam_VictoryOrbit` to `PCam_VictoryPushIn` shot.
- **Blender models** (`tools/blender_build_mall_kit.py`,
  `tools/blender_build_town_props.py`, `models/props/*.glb`,
  `scripts/mall_prop_library.gd`, `scripts/street_prop_library.gd`): 15 new
  mall kit models (four 5.6 x 4.2 m storefront facades with a real 1.71 x
  3.0 m empty doorway, a 2.8 x 4.2 m kiosk facade with a 2.0 x 2.6 m
  doorway, a 1.4 x 4.2 m wing panel for 8.4 m stores, welcome mat, directory
  board, lobby bench, checkout counter, shop clerk, display window frame,
  awning, boss candy pillar and candy cane) and 27 town models (six covers, car body + wheel, three
  houses, save house shell/roof/snow/chimney, bed, boss podium + candy pole,
  training dummy, market stall, district medallion/ring, banner pole/cloth,
  frozen pond, snow mound, snowy bush). `cover.gd`, `traffic_car.gd`,
  `neighborhood.gd`, `map_props.gd`, `world.gd` and `training_dummy.gd` now
  spawn these GLBs instead of box/cylinder/prism bodies while keeping their
  colliders, footprints and public APIs; the baked scenes in `maps/` were
  rebuilt with `tools/build_maps.tscn`. A final cleanup
  (`tools/blender_build_rem_props.py`) adds `rem_trashcan` and
  `rem_cardboard_box` for the knock-over physics props and worn shields
  (`scripts/physics_prop.gd`), and the mall combat/upgrade shop decor uses the
  `shop_checkout_counter`, `shop_window_frame` and `shop_awning` GLBs
  (`scripts/dungeon_rooms/mall_dungeon_room.gd`), with the old primitive
  builders kept only as fallbacks when a GLB is missing. The lobby directory
  board, planters, gift stacks and combat-shop wall shelves also spawn
  `mall_directory_board`, `mall_planter`, `mall_gift_stack` and `shop_shelf`.
- **Audit fixes**: culling and the mall mini-map use the stricter
  `MallComplex.is_inside_for_view(pos)` (inside the building volume and
  behind the front plane), so a kid on the doorstep outside the closed
  sliding doors keeps the exterior view instead of losing the shell, facade
  and roof; `is_inside_mall(pos)` keeps its old padded bounds for gameplay
  checks. The elevator shaft is built as three per-floor segment nodes
  (`ElevatorShaft0..2`, top cap on the top floor) and the elevator light and
  sign show only on floor 0 inside, so the culled view never renders shaft
  geometry from other floors. 2.8 m kiosks and 8.4 m store wings now use the
  new Blender `mall_facade_kiosk` and `mall_facade_wing` models.
- **Music** (`src/lmms_music/`, `scripts/dynamic_music.gd`,
  `audio/music/*.wav`): using the `/lmms-midi` skill, `build_music.js`
  composes three multi-track songs (explore "Snowfall Promenade" F major
  104 BPM 12 bars; combat "Snowball Rush" D minor 146 BPM 16 bars; boss
  "The Grotto Guard" D minor Phrygian 128 BPM 16 bars) and imports them
  into `src/lmms_music/work.mmpz` (22 instrument tracks, 2052 notes) and
  the single-clip `explore.mmpz`, `combat.mmpz`, `boss.mmpz`, plus
  `.mid` exports. `render_music.sh` renders them headless with the LMMS
  1.3 AppImage CLI into bar-exact looping 16-bit PCM WAVs (27.7 s / 26.3 s
  / 30.0 s), and `DynamicMusic` loads those as the `AudioStreamInteractive`
  clips with the old procedural synth kept only as a missing-file fallback.
- **Checks and docs**: new headless suites `tests/camera_check.tscn` (50
  checks), `tests/replay_cam_check.tscn` (40), `tests/music_check.tscn`
  (52), `tests/minimap_check.tscn` (35), `tests/mall_models_check.gd` (50)
  and `tests/town_models_check.gd` (187); `tests/mall_check.tscn` grew to
  497 checks with new `F_store_grid`, `G_culling`, `H_entrance` and
  `I_minimap` groups; `tests/acceptance_test.gd` replaces the old cutout
  shader checks with visibility-culling checks and adds `_test_round27`
  (Phantom Camera rig/punch-in/cinematic sources, mall grid stores + facade
  kit, real mall floor plan on the mini-map, Blender town sources and the
  rendered LMMS song lengths). `README.txt` and this section are updated.
  Not viewed in a window: there is no display, so the new storefronts,
  facade kits, town models, mall floor plan, Phantom Camera shots and
  entrance paving were checked headlessly only.

## 24i. Round 28: mall forecourt fix, clean Blender map scenes, Tutorial-only Training Yard, shopkeeper + reroll, mall mini-map arrows, endless dungeon looping and PSP-style XMB saves

The user asked for the last polish pass: fix the z-fighting strip
across the mall forecourt, fix the load errors from nested names in the
rebuilt town house GLB scenes, remove the Training Yard map from every
mode except Tutorial, make the music loops less repetitive, replace the
blockout shop keeper with a real NPC and add a shop reroll, add entrance
arrows to the mall mini-map, make Infinite Dungeon a true endless
neighborhood that loops and refreshes far cells with rivals that throw
snowballs, add a PSP-style XMB save UI with button prompts, save only in
Infinite Dungeon at save houses (world seed + saved place), and put all
game UI on its own layer so save previews leave it out.

- **Mall forecourt** (`scripts/neighborhood.gd`,
  `scripts/dungeon_rooms/mall_lot_room.gd`): `_fill_street_grid()` now
  marks every grid cell inside a room footprint (size in voxels times voxel
  scale, rotation-aware) as occupied instead of only the room's center
  cell. It no longer lays `StreetCorridor` tiles under the 3 x 3 mall lot,
  whose 0.05 m `StreetTile` top was coplanar with the 0.05 m lot plaza and
  caused the z-fighting strip across the forecourt; `_build_district_grounds`
  also no longer lays a `DistrictRoad` strip through the mall lot. The
  cells under the mall lot are no longer corridor cells, so the dungeon
  loop never wraps into the lot. `MallPlazaWalk` is now one solid 5.6 m
  wide slab from the street gate (local z `-size.z * 0.5 + 1.55`) to the
  doorstep (`size.z * 0.5 - 2.4`, 44.05 m long) with its bottom 2 mm
  inside the plaza (global y 0.048) and its top at 0.102. `MallStep`
  (5.5 x 1.4 m) sits on the plaza at the gate, top 0.122, 0.10 m in
  front of the walkway. The plaza top is 0.05, so the three surfaces
  stack without sharing a top plane or overlapping in XZ.
- **Clean Blender map scenes** (`tools/build_maps.gd`, `maps/*.tscn`):
  `_own_tree()` now owns the instanced scene roots (`scene_file_path !=
  ""`) and stops at instanced GLB subtrees, so the rebuilt maps store
  each town house, tree, lamp and prop as a clean `instance=ExtResource`
  node with no `parent=".../Model"` overrides and no `SubResource("ArrayMesh")`
  entries. The four maps load headless with no nested-name load errors.
- **Training Yard is Tutorial-only** (`scripts/game_maps.gd`,
  `scripts/game_session.gd`): `modes_for_map("tutorial")` returns only
  `["tutorial"]` before the co-op and dungeon modes are appended, so
  rivals that cannot throw snowballs on the yard never spawn there.
  `Game.start_solo()` falls back to a supported mode/map pair (Tutorial
  or Infinite Dungeon) when asked for an unsupported pair.
- **Music variety** (`src/lmms_music/build_music.js`,
  `src/lmms_music/render_music.sh`, `audio/music/*.wav`): the three songs
  are now 48 bars each with multi-section arrangements (explore
  "Snowfall Promenade" 110.8 s, combat "Snowball Rush" 78.9 s, boss
  "The Grotto Guard" 90.0 s; 31 instrument tracks/patterns in
  `work.mmpz`). The rendered WAVs are re-imported and `DynamicMusic`
  still crossfades them with the procedural fallback.
- **Shopkeeper and reroll** (`scripts/shopkeeper.gd`,
  `scripts/shop_overlay.gd`, `scripts/upgrades.gd`,
  `scripts/dungeon_rooms/mall_dungeon_room.gd`, `scripts/main.gd`): the
  blockout clerk is replaced by `Shopkeeper`, a rigged `PlayerPawn` NPC
  with an apron uniform, a greeting wave, a speech line and an auto
  prompt in the floor-1 upgrade shop. `Upgrades.shop_prices()` returns
  $18 / $27 / $36, and the shop overlay has a REROLL button that emits
  `reroll_requested`. The host charges `Upgrades.shop_reroll_cost(n)` =
  $10 + $5 per reroll already done, rolls three new cards that exclude
  the current stock (`roll_wave_upgrades`), and sends the new offers,
  prices and reroll count to co-op clients. `ShopOverlay` exposes
  `open_shop`, `refresh_shop`, `offers`, `prices`, `money`, `reroll_cost`
  and `reroll_button`.
- **Mall mini-map entrance arrows** (`scripts/mall_complex.gd`,
  `scripts/minimap.gd`): `MallComplex.minimap_data(floor)` now also
  returns an `entrances` array (`x`, `z`, `dx`, `dz`, `kind`, `label`)
  for storefront doorway gaps, room doors and the mall front entrance.
  The mini-map normalizes the list and draws a cyan swallow-tail arrow
  (`Minimap.mall_arrow_points`) at each building entrance in the mall
  floor plan.
- **Endless Infinite Dungeon** (`scripts/neighborhood.gd`,
  `scripts/main.gd`): the 13 x 13 neighborhood patch (208 m period) now
  loops. On a corridor cell in the outer street ring (|x| or |z| past
  `DUNGEON_LOOP_EDGE = 104.0`, destination cell a corridor outside any
  district), `_update_dungeon_loop()` moves the kid by
  `DUNGEON_LOOP_PERIOD = 208.0` to the opposite edge, snaps the camera and
  shows a "THE STREETS LOOP ON" toast with the loop count. When the
  mirrored spot is blocked on the far edge (the mall building sticks out
  past the ring, or the mall lot fills that outer street cell), the kid
  wraps to the nearest safe street cell on that side instead of refusing
  to loop. Rivals and coin pickups are never shifted blindly off the map:
  a rival or coin within `DUNGEON_LOOP_CARRY_RADIUS = 18.0` of the kid is
  carried by the loop delta only when its shifted spot stays inside the
  safe playable grid (`DUNGEON_LOOP_SAFE_LIMIT = 101.0` m); everything else
  stays where it is in the repeating patch, so all living rivals remain
  reachable and a wave cannot soft-lock. Every second
  `refresh_far_cells()` rebuilds smashed covers and broken physics props
  more than 72 m behind the kid in their old cells with fresh variants
  and queues the old nodes, and the new placements are wired to Main.
  Rivals spawn spread over corridor/district cells on rings 1 to 4 around
  the kid (minimum 5 m from the kid, not all in the kid's cell). Far-spawned
  rivals walk their anchor toward the kid at `DUNGEON_CHASE_SPEED = 2.4` m/s
  until they are within `DUNGEON_CHASE_RANGE = 26.0` m, and dungeon rivals
  connect `throw_requested` to the snowball thrower, so they lob snowballs
  at the kid.
- **PSP-style XMB saves** (`addons/godot_xmb/**`, `scripts/main.gd`,
  `scripts/menus/snowball_main_menu.gd`, `scripts/player.gd`): the
  addon was rebuilt as a self-contained PSP XMB save interface with a
  wave backdrop, clock, slot list, detail panel, action bar and
  custom-drawn D-pad / cross / circle / triangle / square prompts. The
  main menu has a new Load Save button that opens `XMBSave.open_load_menu()`.
  Main registers a save adapter and `capture_save_state()` returns `{}`
  unless the run is Infinite Dungeon. In the dungeon, reaching a save
  house opens the XMB save screen once, pauses the run and hides the
  player; closing it resumes the run and re-arms on leaving the house.
  A save stores `game_mode: "dungeon"`, `world_seed`, `save_house`,
  `save_district`, `saved_position`, `saved_facing`, `wave`, `money`,
  `cards`, `hearts`, `kos`, `run_time`, `loops` and `score` under
  `user://saves/<id>/` (`meta.json`, `data.save`, optional icon).
  `Main._ready` peeks a pending save and starts Infinite Dungeon with
  the saved seed and mode; `apply_save_state()` restores the run and
  puts the kid back at the saved save house (refusing non-dungeon saves).
  `Player.restore_cards()` restores owned upgrades.
- **UI on its own layer** (`scripts/hud.gd`, `scripts/npc.gd`,
  `scripts/shopkeeper.gd`, `addons/godot_xmb/scripts/api.gd`): the HUD is
  on CanvasLayer 16 and speech bubbles (story NPCs and the shopkeeper) on
  layer 16 too. XMB menus use layer 200. During a save
  preview capture the addon hides every CanvasLayer in the 16..199 game
  UI band and restores it afterwards, so the saved thumbnail only shows
  the game world. `XMBSave` exposes `has_pending_save`, `peek_pending_save`,
  `consume_pending_save`, `hide_game_ui_for_capture`,
  `restore_game_ui_after_capture`, `run_with_clean_capture` and
  `autosave_clean`.
- **Checks and docs**: new headless suites `tests/shop_check.tscn` (41
  checks) and `tests/xmb_check.gd` (85); `tests/mall_check.tscn` grew
  to 509 checks (new `I_minimap` entrance arrows and updated
  `H_entrance` walkway/step checks), `tests/minimap_check.tscn` to 43,
  `tests/music_check.tscn` to 52, `tests/town_models_check.gd` to 187.
  `tests/acceptance_test.gd` updates the tutorial/picker checks and adds
  `_test_round28` (clean map scenes, Tutorial-only map, long music,
  forecourt walkway and no lot road, mall entrance data + arrow
  polygons, dungeon rival throws, spread wave spawns, 208 m loop,
  far-cell cover refresh, shop reroll wiring, save house XMB menu,
  HUD layer hidden for previews, save write under `user://saves`,
  Load Save button and full save load restoring seed/state/place).
  `README.txt` and this section are updated. Not viewed in a window:
  there is no display, so the walkway fix, shopkeeper, mini-map arrows,
  XMB screens, music and save thumbnails were checked headlessly only.

## 24j. Round 29: credits roll after the final cutscene, complete credits, front-facing cutscenes and Santa's ragdoll

- **Complete credits list** (`menuExamples/ATTRIBUTION.md`,
  `menuExamples/scenes/credits/credits_label.tscn`): the credits now list
  everything the game uses: F1dg3t and Freebuff (game and programming),
  the hand-made heart model, Meta Muse.ai icon, Blender and the Python
  model scripts, LMMS and ffmpeg music, procedural sound effects, the
  GunSword sky shader, the opening logos, Dialogue Manager, Phantom
  Camera, Maaack's Godot Menus Template, Clean Copy Examples, Plugin
  Updater, SimpleDungeons, Tube, Godot WebRTC Native and its bundled
  libraries, Godot XMB with its bundled SCE-PS3 Rodin LATIN Regular font
  (OnlineWebFonts.com, CC BY 4.0) and save-menu cues, Kenney Input
  Prompts, Godot Editor MCP, and the engines/tools Godot, Git, Blender,
  LMMS, Freebuff and Meta Muse.ai.
  `credits_label.tscn` carries the same list baked in as a fallback, and
  the export presets now include `*.md` (`include_filter="*.md"`) so
  `ATTRIBUTION.md` is packed in every exported build.
- **Scrollable credits roll overlay** (`scripts/credits_roll.gd`,
  `CreditsRoll`): shown by `StoryDirector` right after the final
  `santa_defeat` cutscene and before the game end screen. Layer 60, dark
  scrim that fades in over the frozen boss room, HUD hidden, kid inactive.
  The credits auto-scroll upward; D-pad Up/Down, arrow keys or the mouse
  wheel scroll manually, touch drag scrolls one-to-one, and Start / A /
  Enter or a tap skips to the end (with a 0.35 s input grace so the Start
  press that skipped the last dialogue cue cannot also skip the credits).
  It is a `UiModal` root, so it blocks pause, game input and the mobile
  touch controls behind it. The roll skips input events in `_input` (one
  owner) and ends by itself if the list fits the screen. When the roll
  reaches the bottom or is skipped it frees itself and emits `finished`;
  `StoryDirector` then emits `story_finished` and
  `Main._trigger_story_complete()` opens the CHARITY FUND RECOVERED!
  result screen. Flow: boss end -> screen dims -> credits roll -> game
  end UI.
- **Cutscene characters face the viewer** (`scripts/story_director.gd`,
  `scripts/camera_follow.gd`, `scripts/player.gd`, `scripts/npc.gd`,
  `scripts/santa_boss.gd`): before every witness talk and story cinematic
  the cast turns to face each other (`Player.face_towards`, `StoryNpc.face_point`,
  `SantaBoss.face_point`), and the Phantom shot camera reads the actor's
  `forward_direction()`: close-ups stand in front of the speaker's face
  instead of behind the kid, and two-shots slide toward a front-quarter
  view inside the gap between the actors so both faces read toward the
  camera. Knocked-out Santa is framed and faced at his ragdoll hip
  (`SantaBoss.camera_focus_position()` / `ragdoll_hip_position()`), so the
  shot follows where the body actually lies.
- **Santa ragdoll** (`scripts/santa_boss.gd`): at 0 HP Santa disables his
  standing blocker and starts the same `KidRagdoll` physics used by the
  kids on his `SantaModel` skeleton, launched backward by the last snowball
  hit (`KNOCK_SPEED = 2.3`, `KNOCK_LIFT = 2.4`). The ground shadow and red
  Santa light follow the ragdoll hip. Clients start the ragdoll when the host's knocked
  snapshot arrives. No Knockout animation freeze on the floor any more:
  he tumbles and lies where he falls.
- **Checks**: `_test_round29` (attribution list and parser, credits
  overlay dim/auto-scroll/manual scroll/touch drag/tap skip/modal/skip/
  natural end including a short list, close-up and two-shot camera facing,
  Santa face_point and ragdoll fall), the
  main-menu credits window check now verifies the complete list scrolls,
  the story test now checks actors facing each other during witness talks,
  Santa's ragdoll at defeat, and the end flow (ending balloon -> credits
  roll with dim and modal -> Start skip -> result screen). `README.txt`
  and this section are updated. Not viewed in a window: there is no
  display, so the credits roll, cutscene framing and ragdoll were checked
  headlessly only. Final headless run after the audit fixes: compile check
  108 scripts failed=0, `camera_check` 50/0, acceptance
  `ACCEPTANCE checks=2254 fails=1` (only the pre-existing heart-model
  check), 0 `SCRIPT ERROR`.

## 24k. Round 30: borderless looping maps, 5x Infinite Dungeon with neighborhood-bound rivals, 3-10 floor mall with hidden shop pickups, device prompts in the save menu and the co-op death crash fix

The user asked to remove every world border wall and make maps loop like
Starfox 64 battle arenas (passing one edge wraps to the opposite edge at the
same relative position, as if tiled); make Infinite Dungeon 5 times bigger
with no walls, rivals that stay in their fenced neighborhood and one wave
set per fenced neighborhood that spawns only when entering an unvisited or
refreshed one; use real device
prompts (Xbox, Nintendo, keyboard) in the XMB save menu and lerp the music to
0 as the menu fades in; fix the multiplayer Santa Hunt player-death crash
(`_on_coop_state: Trying to cast a freed object`); test every multiplayer
state with 8 instances; drop small facade shop arrows from the mall mini-map;
hide upgrade cards and hearts in some small facade shops; and let the mall
roll 3 to 10 floors.

- **29 x 29 neighborhood (5x area)** (`scripts/neighborhood.gd`,
  `scripts/street_traffic.gd`, `scripts/minimap.gd`): `AREA_GRID = 29`,
  `AREA_CENTER = 14`, `AREA_PERIOD = 464.0`, `AREA_LOOP_EDGE = 232.0`.
  Block slots sit at origins `1 + 4k` (7 x 7 = 49 slots, 6 districts + mall
  lot); street lines are rows/columns 0, 4, 8 ... 28 (64 intersections, 400
  street-line cells). The 48 x 48 m rooms, gates, houses, save houses, cover,
  traffic and mall lot placement all work from the generated layout. The old
  static `WallWest/East/North/South` border walls are gone; world bounds and
  the mall lot stay seeded (`mall` on a random perimeter block slot, turned
  inward). `StreetTraffic.GRID_SIZE = 29`, `Minimap.grid_size` is dynamic and
  defaults to 29.
- **Borderless looping arenas** (`scripts/main.gd`, `maps/street.tscn`,
  `maps/park.tscn`, `maps/plaza.tscn`, `maps/tutorial.tscn`,
  `mods/example_arena/arena.tscn`): `Boundary` and `SnowWall*` nodes were
  removed from every map scene (and the orphaned shapes/meshes cleaned out).
  `_load_arena_scene()` reads the old Boundary collider positions into
  `_arena_bounds` (built-in maps +-21 m, example mod +-19 m) and then removes
  any remaining boundary nodes. In `_process`, `_update_arena_wrap()` wraps the
  player (camera snapped, velocity zeroed), enemies (anchor shifted with
  them), snowballs, heart/money/key pickups and remote player targets/positions
  across those bounds by the map period at the same relative position.
- **Infinite Dungeon neighborhood waves and staying rivals** (`scripts/main.gd`,
  `scripts/enemy.gd`, `scripts/neighborhood.gd`): the dungeon uses the 464 m
  patch. `_dungeon_loop_delta()` wraps the kid at +-232 m by -464 m on any
  axis unless the kid is inside the mall (or its view/interior volume); when
  the wrapped destination is not a safe street corridor cell outside rooms and
  the mall, the kid lands on the nearest safe street cell center. Thrown
  snowballs wrap across the tile too; rivals, coins and pickups stay where
  they are. The wave unit is one fenced neighborhood (district a0..a5, the
  48 x 48 m block between the streets), not a literal 16 m grid cell: the
  first implementation spawned a wave per grid cell, so walking out of a save
  house crossed several cells and spawned several gangs at once.
  `_dungeon_district_at()` / `_check_dungeon_district_entry()` map the kid to
  one district (streets, the mall lot and the mall building return "" and hold
  no waves) and `_trigger_dungeon_district(district_id)` spawns one wave set
  inside the district's fence (`Neighborhood.district_bounds()`,
  `_dungeon_district_rect()`, `_spawn_dungeon_enemy_in_district()` /
  `_dungeon_spot_in_district()` using the district cover slots, plaza rings
  and a free-ground fallback). Only one neighborhood wave stands at a time:
  triggering a new district despawns the old gang first. Rivals are bound to
  their home neighborhood (`Enemy.set_cell_bounds(rect, district_id)` /
  `cell_bounds` / `home_district` / `has_cell_bounds`, clamped to the fence
  rect; aggro and throwing are gated to targets inside that neighborhood, with
  a 0.5 m tolerance). The dungeon kid now spawns in district a0's plaza
  (`_spawn_for_peer` uses `neighborhood.player_spawn_points` for `is_dungeon`
  too, instead of the old world-origin arena spawn that could sit on a street
  or an empty block), and a loaded save still spawns at its save house.
  `_dungeon_visited`, `_dungeon_wave_district` and
  `_dungeon_triggered_count` drive the wave model; wave 1 keeps the starting
  wave number and each later neighborhood entry increments `wave` and
  `_hunt_global_wave`. Clearing every living rival marks the neighborhood's
  cells green (`_mark_dungeon_district_cleared`) and opens the upgrade pick
  (no auto-spawned next wave on a timer). Replacing a gang or refreshing a far
  neighborhood does not open the upgrade pick.
  `_refresh_far_dungeon_districts()` unvisits every neighborhood whose nearest
  fence is farther than `DUNGEON_REFRESH_DISTANCE = 72` m from the kid (and
  `_on_dungeon_cells_refreshed()` maps refreshed cover cells to neighborhoods
  and re-arms only those `_dungeon_district_out_of_range()` reports far
  behind, so a near cover refresh keeps its gang), erasing its completed
  cells and despawning its old rivals,
  so looping back spawns a fresh wave there. `_restore_dungeon_state()`
  restores the saved wave and clears the visited neighborhoods.
- **Mall 3 to 10 floors** (`scripts/mall_complex.gd`, `scripts/env_sign.gd`):
  `build(seed, floor_count = -1)` rolls `MIN_FLOORS = 3` to `MAX_FLOORS = 10`
  floors per seed (`floor_count()`, `floor_at()`, `floor_y()`), with the grid
  raised to `GRID_Y = 10` and containers at `CONTAINER_Y = 30`. Four combat
  cells, the floor-1 upgrade shop and the boss room on the top floor, stair /
  escalator / elevator connectors between every adjacent pair of floors,
  per-floor culling, elevator shaft segments/rails and the `MallSubSign`
  facade text ("N FLOORS OF SHOPS") all follow the rolled count. The legacy
  `FLOOR_COUNT = 3` constant stays as the minimum.
- **Hidden shop pickups** (`scripts/mall_complex.gd`, `scripts/shop_pickup.gd`,
  `scripts/main.gd`): `_ensure_hidden_pickups()` hides a heart or an unowned
  upgrade card in roughly a quarter of the small facade stores (at least one
  of each on every mall). `ShopPickup` handles the touch/collect animation;
  `MallComplex.request_shop_pickup()` calls `shop_pickup_handler` (wired by
  Main to `_try_collect_mall_pickup`) and emits `shop_pickup_collected` on
  success. Main heals one heart (only below max) or applies the card with HUD,
  audio, toast and a co-op state send. `hidden_pickups()` /
  `hidden_pickup_count()` expose the seeded list for tests.
- **Mall mini-map entrances** (`scripts/mall_complex.gd`): `minimap_data()`
  no longer adds small storefront doors. Only big room doorways and stairs
  (plus the mall front) are emitted as entrance arrows.
- **XMB save menu device prompts + music fade**
  (`addons/godot_xmb/scripts/save_menu.gd`, `tests/xmb_check.gd`): the save
  menu draws real prompts for the active device using `InputIcons` and keycaps
  (Xbox, Nintendo with `ControllerLayout.is_swapped`, keyboard) and refreshes
  on `icons_changed`. The menu fades in over `FADE_TIME = 0.3` s while the
  Music bus volume lerps to `MUSIC_SILENCE_DB = -80` dB; closing the menu or
  leaving the tree restores the previous Music bus volume. `xmb_check`:
  `checks=129 fails=0`.
- **Co-op player death crash fixed** (`scripts/main.gd`): the reported
  `_on_coop_state: Trying to cast a freed object` came from a `CoopEnemyView`
  despawned 1.85 s after going down while its dictionary entry stayed in
  `_coop_views`; the next state packet cast the freed node with `as`.
  `_on_coop_state()` now drops null/freed entries before casting and checks
  `raw != null and is_instance_valid(raw) and raw is CoopEnemyView` before
  `as`, and `_ensure_coop_santa_view()` guards with `is_instance_valid`.
- **Multiplayer 8-instance test** (`tests/mp8_test.gd` + `.tscn`,
  `tests/run_mp8_test.sh`): launches 1 host + 7 headless clients (plus two
  late-join probes) and covers 8/8 lobby, mode cycling FFA/TDM/KOTH/CTF/CO-OP,
  full best-of-3 matches in all four versus modes (round wins, 7 losers
  picking modifier cards, winner waiting panel, scoreboard, pause, match over,
  victory cinematic, Play of the Game, result overlay, return to the same
  lobby/session), mode-specific hill/flag/team checks, late-join rejection
  with a full lobby and during a match, Co-op Santa Hunt seed/wave/rival-view
  sync, host downed + 10 s respawn + freed-view regression, plot wave 2, mall
  boss phase with cops, Santa defeat/result/PotG/return, and a client
  disconnect + host leave. It scans every log for `SCRIPT ERROR`, `Parse Error`
  and `^FAIL`.
- **Other fixes from the 8-instance run**: `MultiplayerMenu._refresh_lobby()`
  removes old roster rows immediately before adding the new `PlayerRow<id>`
  nodes so quick joins do not leave auto-renamed duplicates; `ent/heart.gd`
  now finds the exported Heart.glb RigidBody3D child by type when the old
  `Heart_rigid` child lookup returns null (newer exports name that child
  `Heart`), so the heart is frozen with physics off again.
- **Final cutscene camera tracks Santa + shopkeeper faces the kid**
  (`scripts/camera_follow.gd`, `scripts/shopkeeper.gd`): story dialogue
  balloons pause the scene tree while the camera node is `PROCESS_MODE_PAUSABLE`,
  so the shot camera stopped updating after the shot began. A new
  `CameraShotUpdater` child (`PROCESS_MODE_ALWAYS`, priority -20 before
  `PhantomCameraHost`, the only per-frame shot-pose path) recomputes the
  active shot pose every frame, including while paused, so `santa_confront`,
  `cops_intro` and `santa_defeat` keep tracking Santa (standing or ragdoll
  hip via `camera_focus_position()`) and the kid. Two-shot camera distance
  scales modestly with actor separation (`sep * 0.5 + 1.5`, staying near the
  midpoint so it does not back through the boss-room wall) and the vertical
  FOV widens for the viewport aspect ratio until both actors plus a body
  margin fit the horizontal field of view. Santa's pre-fight frozen state in
  the confrontation (`active = false`) made `is_knocked_out()` true, which
  skipped his face-turn and framed him at ragdoll height; `SantaBoss.is_defeated()`
  now reports the real `_knocked` knock-out for `camera_focus_position()` and
  `StoryDirector._begin_cinematic_shot_for()`, so standing Santa faces the kid
  and frames at chest height during `santa_confront`/`cops_intro` while the
  defeated ragdoll still uses its hip in `santa_defeat`. The shopkeeper's facing yaw was a
  world yaw written to a local `rotation.y`, which looked sideways inside
  rotated mall rooms; `Shopkeeper.face_yaw_to()` converts the kid position
  into the parent room's space, and the keeper turns to that local yaw.
- **Tests**: acceptance checks were updated for the 29 x 29 grid, 464 m loop
  and fallback, neighborhood-bound rivals / neighborhood waves / refreshed
  neighborhoods (including checks that crossing grid cells inside one fenced
  neighborhood or walking a street does not spawn extra gangs, and that
  leaving a loaded save house starts one wave set for its neighborhood with no
  extra gangs across its cells or on the street), mall floors
  3..10 and dynamic elevator/floor-plan loops, entrance arrows without small
  shops, device prompts and the fade/music constants, no border walls and
  wrapping arenas, and the heart body fix. New acceptance checks cover the
  hidden mall pickups and handler, 8-player room roster and the menu row fix,
  paused cutscene shot tracking of Santa and the kid (including same-frame
  begin+pause, far-apart two-shot distance/FOV framing, and real story-flow
  confrontation and ending-ragdoll camera assertions, plus frozen pre-fight
  Santa not treated as knocked out / framing at chest height), and shopkeeper
  facing inside a rotated shop room.
  `mall_check` 587/0, `minimap_check` 43/0, `xmb_check` 129/0, `camera_check`
  50/0, compile check 109 scripts failed=0. No windowed run was made: the
  prompts, fade and hidden pickups are checked headlessly, not viewed.

## 24l. Round 31: modular city blocks, sidewalk life, 12 cars, procedural replays with saved map seeds, custom map seeds and the elevator warning fix

- **Modular building kit** (`tools/blender_build_city_kit.py`, `models/props/city_*.glb`, `scripts/street_prop_library.gd`): eight Blender pieces built as a modular city kit: `city_wall` (window wall, 4.06 x 3.00 x 0.73 m), `city_wall_plain` (4.06 x 3.00 x 0.50 m), `city_shopfront` (4.14 x 3.00 x 1.27 m), `city_door` (4.06 x 3.00 x 1.42 m), `city_roof_flat` (4.00 x 0.66 x 4.00 m), `city_roof_gable` (4.10 x 2.17 x 8.14 m), `city_chimney` (0.96 x 1.94 x 0.96 m) and `city_balcony` (2.75 x 1.12 x 0.97 m). All eight are in the street prop catalog with collision boxes.
- **City blocks** (`scripts/city_blocks.gd`): the neighborhood builder calls `CityBlocks.build(seed, occupied_centers)` after the district grounds. Block slots sit on grid cell centres `[2, 6, 10, 14, 18, 22, 26]` (48 m blocks every 64 m); 7 of the 49 slots hold district rooms (distance under 12 m to a district centre) and the other 42 are filled. Each block rolls one style: rowhouses (30%: two 12 m houses on each of the four street edges, 8 per block), shops (22%: two storefronts per edge, 8 per block), apartments (20%: one 16 m block per edge, 4 per block), townhouses (14%: an attached row of three 8 m houses per edge, 12 per block) or a small park (14%: frozen pond, pines, benches and a snowman, no buildings). Buildings sit 3 m inside the 48 m block edge on all four sides and face out to the streets; a 12.5 m corner gap keeps adjacent-edge buildings from overlapping, and the middle of each block is a shared courtyard with yard props. Each seed places about 300 buildings on the free blocks (308 on test seed 12345, 7,578 modular meshes), each assembled from wall, shopfront/door, roof, chimney and balcony pieces, recoloured with the `CityWall` / `CityTrim` / `CityAwning` / `CitySign` / `CityGlass` palette. Every building adds one box collider (`Body`) and one blocker rect. About 72% of buildings are marked lit; `Neighborhood.set_night()` swaps their `CityGlass` surface override to a warm emissive night material and back to dark day glass. The block layout is part of `Neighborhood.layout_signature()` (`city:...`), so it is deterministic for a seed and changes with the seed.
- **Sidewalk pedestrians** (`scripts/neighborhood.gd`, `scripts/mall_shopper.gd`, `scripts/main.gd`): each free block gets a 16-waypoint rounded sidewalk loop (0.72 m outside the block edge, 7.28 m from the nearest street centre line, arc points on the corners). `_build_street_pedestrians()` spawns 1-2 street shoppers per free block loop and guarantees at least 32 (about 37-40 on the test seeds), in the `StreetPedestrians` holder. They reuse `MallShopper` with a new `clamp_to_mall` flag: street shoppers pass `false` (from `setup(..., clamp_to_mall)`), so a ragdolled street shopper is not pulled back into a mall floor. Street shoppers join the `shoppers` group, get audio wired by Main's `_wire_one_shopper()` through `Neighborhood.pedestrians()`, and walk, pause, get hit, ragdoll, get up and flee or shove like mall shoppers. They stay off district plots.
- **Denser traffic** (`scripts/street_traffic.gd`): `MAX_CARS` is raised from 6 to 12 and `MAX_RUNS` from 4 to 6. Extra cars use a staggered start offset (`0.16 + 0.24 * (extra / 2)` wrapped to 0.92) so the new runs do not bunch up. The yielding / right-hand lane / no-overlap logic is unchanged.
- **Procedural replays** (`scripts/replay/replay_data.gd`, `replay_recorder.gd`, `replay_playback.gd`, `replay_viewer.gd`, `scripts/main.gd`): `ReplayData` has a new exported `map_seed` field. `ReplayRecorder.finalize()` and `build_clip()` copy it from the meta dictionary. Main writes `map_seed` (`_coop_seed` in co-op, else 0) into the replay meta for both `_finalize_replay()` and `_open_death_replay()`. Main stores the seed through `_replay_map_seed()`: `_coop_seed` for co-op / Infinite Dungeon and `_run_seed_override` for Infinite Run. `ReplayPlayback._build_environment()` now treats a replay as procedural when `GameModes.is_neighborhood_mode(replay.game_mode)` (co-op or Infinite Dungeon) or `map_id` is `coop`, and builds a full `Neighborhood` under the playback world root from `replay.map_seed` (fallback seed 1) instead of the static arena. Streamed Infinite Run replays call `_world.set_seed(replay.map_seed)` before `reset_stream()`, so they rebuild the same street too. This fixes the empty map in the multiplayer co-op death replay (and the replay viewer, Play of the Game and highlight renderer for the same modes). `ReplayPlayback.neighborhood()` exposes the built neighborhood; the fly camera clamp widens from 160 m to +-260 m so the whole 464 m neighborhood can be explored; `ReplayViewer` adds `SEED <n>` to the subtitle when the replay has a seed. Saves and loads keep `map_seed` as a normal Resource property.
- **Custom map seeds** (`scripts/game_modes.gd`, `scripts/game_session.gd`, `scripts/world.gd`, `scripts/main.gd`, `scripts/menus/map_picker.gd`, `onscreen_keyboard.gd`, `snowball_main_menu.gd`, `scripts/net/network_manager.gd`, `scripts/menus/multiplayer_menu.gd`): `GameModes.uses_map_seed(id)` is true for Infinite Dungeon, Infinite Run and Co-op (Santa Hunt); `is_neighborhood_mode(id)` marks the neighborhood modes. `Game.map_seed` carries the seed through `Game.start_solo(map_id, mode_id, map_seed)` and `Game.begin_multiplayer_match(...)`. Main computes `_run_seed_override` from `Game.map_seed`, builds the neighborhood with it and calls `world.set_seed(seed)` for streamed Infinite Run (new `StreetWorld.seed_override`, `set_seed()` and `stream_seed()`; `reset_stream()` uses the override). A custom seed (1-999999999) is used for the run and kept across PLAY AGAIN / restart; 0 or empty rolls a fresh random neighborhood seed on each run for Infinite Dungeon and Santa Hunt and uses the default street seed (20261227) on Infinite Run. A non-procedural mode ignores the seed. The map picker has a footer seed row (`SeedRow`, `SeedEdit`, `SeedTypeButton`, `SeedRandomButton`) shown only for modes that use a seed. The field filters to digits only (up to 9 digits), shows placeholder RANDOM for the neighborhood modes and DEFAULT for Infinite Run, its Random button (`_on_seed_random_pressed`) fills a random non-zero seed, clearing the field or typing 0 means random neighborhood / default street, and `map_chosen(map_id, mode_id, map_seed)` passes the seed through the main menu to `Game.start_solo`. The on-screen keyboard has a new `seed` layout (digits 0-9 plus DEL, CLEAR and DONE); the picker opens it from the Type button or A on the field. In multiplayer the lobby shows a host-only seed row (`LobbySeedRow`, `LobbySeedEdit`, `LobbySeedTypeButton`, `LobbySeedRandomButton`); clients see `Host seed: ...`. `Net.match_seed` is set by the host, synced with the new `set_match_seed` / `receive_seed` RPC and passed through the roster and match-start RPCs to every client, then reset by `_reset_local_state()`.
- **MallElevator warning fixed** (`addons/SimpleDungeons/DungeonRoom3D.gd`, `scripts/dungeon_rooms/mall_dungeon_room.gd`): `DungeonRoom3D` has a new virtual `allows_no_doors()` (false); `validate_room()` skips the "Room <name> has no doors defined. Room will be unreachable." warning when it is true. `MallDungeonRoom.allows_no_doors()` returns true when `room_kind == "elevator"`, because elevator rooms are reached through the mall's moving elevator platform, not door nodes. Ordinary rooms still warn.
- **Tests**: `_test_round31` in `tests/acceptance_test.gd` checks the 8 kit pieces load, the 42 filled block slots and 5 styles, building placement inside free slots and clear of districts, 200+ buildings (308 on the test seed), buildings around all four street edges of every non-park block (39/39), 4,000+ modular meshes (7,578), one collider per building, day/night window emission (and restoring day glass), deterministic layout signatures that change with the seed, 28+ sidewalk pedestrians with waypoints on the 5.6-8.0 m sidewalk strips, street pedestrians in the `shoppers` group, not clamped to the mall, and actually walking; 8-12 cars (`MAX_CARS` 12) in both directions; the `MallElevator` room validates without the no-doors warning while plain rooms still require doors; `ReplayData.map_seed` in `finalize()` and `build_clip()`, save/load round trip, procedural playback rebuilding a Santa Hunt neighborhood with the saved seed and populated city, fly camera clamp past 200 m, an Infinite Dungeon replay with fallback seed 1, and an Infinite Run replay rebuilding the streamed street from its saved seed; `GameModes.uses_map_seed`, `StreetWorld` stream seeds, host-only `Net.match_seed`, clients storing the host's shared seed via `receive_seed`, the map picker seed row hidden in Tutorial and shown for Dungeon / Infinite Run / Santa Hunt with RANDOM / DEFAULT placeholders, the Random button filling a non-zero seed, digits-only input and clearing, the 13-key seed on-screen keyboard, a typed seed starting a Santa Hunt run whose neighborhood uses that seed and is kept on restart, and an Infinite Run custom stream seed kept on restart. `_test_round31` passes all 66 checks. `_test_round29` now sets the 1280x720 landscape canvas explicitly before its two-shot framing check, because the headless window size follows the saved window config and a narrow window needs a slightly wider two-shot FOV (91 degrees at aspect 1.16, still inside the 95 degree clamp). No windowed run was made: the city blocks, pedestrians, traffic and seed UI were checked headlessly only.

## 24m. Round 32: multiplayer physics-object sync, contact-picked shop cards with feedback, busy streets and mall, and fitted facade shop signs

- **Physics object sync** (`scripts/main.gd`, `scripts/physics_prop.gd`, `scripts/cover.gd`, `scripts/player.gd`, `scripts/remote_player.gd`): the host-authoritative co-op snapshot (`coop_state`) now carries `props` (key, position, rotation, velocity, hp), `props_removed`, `covers_damaged`, `covers_removed` and `shop_pickups_taken`. Versus modes send the same physics fields in a host `physics_state` message at 12 Hz (the host sends it from `_refresh_mp_frame()`), and clients apply it with `_apply_coop_physics()`. Prop and cover keys are node paths relative to the neighborhood/world/arena; hidden-pickup keys are rounded world positions. Data messages: `prop_removed {key,pos,reason,peer}` (`held`/`broken`), `cover_removed {key,pos,peer}`, `prop_push {key,impulse}` and `shop_pickup_taken {pos,kind,id}`. `prop_push` applies on the host for a client shove and on clients for a host push or another client's relayed shove (the origin peer ignores its own echo, so each shove applies once). A client's predicted prop transform is kept while its push is pending or for 400 ms after flushing, so host snapshots do not rubber-band the pushed prop. `PhysicsProp` has a `taken` signal, `apply_remote_state()` and `apply_remote_removed()`; `Cover` has `apply_remote_hp()`, `apply_remote_destroy()` and `_destroy(emit_signal)` so remote damage/breaks never re-emit local sync events. `Player.prop_pushed` relays shoves; the multiplayer player state includes `shield` and `RemotePlayer` renders a worn trash can or box shield. Main hooks prop lift/break, cover break, player pushes, prop pushes and hidden-pickup takes, and applies the host snapshot on clients.
- **Pickable hidden shop cards + pickup banner** (`scripts/shop_pickup.gd`, `scripts/mall_complex.gd`, `scripts/hud.gd`, `scripts/main.gd`): `_pickup_spot()` now chooses a clear, reachable floor spot in the doorway area instead of inside back/side fixtures. `ShopPickup` adds a `PickupTrigger` `Area3D` (player mask 2, radius 0.72, y offset -0.18) in addition to the existing `player` group proximity fallback. `MallComplex` adds `signal shop_pickup_taken(kind, id, pos)` and `remove_shop_pickup_near(pos, radius=0.8)`; local collection calls the handler, emits the signal, and Main broadcasts it to peers and shows `GameHUD.show_pickup_card(kind, id)`. The top-centre banner shows the card or heart name and description for 2.6 s with `clear_pickup_card()`, `pickup_card_visible()` and `pickup_card_title()`; a toast or starting play clears it. Remote removal frees the matching pickup without granting a second reward.
- **Denser street traffic, sidewalk crowd and mall shoppers** (`scripts/street_traffic.gd`, `scripts/traffic_car.gd`, `scripts/neighborhood.gd`, `scripts/mall_complex.gd`): `MAX_CARS = 128`, `MAX_RUNS = 18`, `MAX_CARS_PER_LANE = 4`, `MIN_CAR_SPACING = 14.0`. Selected runs are limited to the main street grid lines (line % 4 == 0); 16 grid runs x 2 lanes x 4 cars gives 128 cars in both directions. `Neighborhood._build_street_traffic()` drops corridor cells inside district or mall interiors before selecting runs (the 96 x 125 m mall building can cover part of the outer ring street behind its lot) and grid runs shorter than 6 cells are skipped, so cars only drive open street stretches with room for spacing. Extra cars fill the less populated lane of each run, seeded stagger offsets and `_clear_progress()` avoid same-lane overlaps, and `TrafficCar._should_yield()` now uses real crossing distances (`CROSS_CLEAR = 3.1`). Street pedestrians spawn 3-5 per free block loop (target at least 126; seed 12345 gives 143 on 40 loops, seed 7 gives 141 on 41 loops), skipping district/mall plots. Mall shoppers use `LOBBY_SHOPPER_COUNT = 8`, `FLOOR_SHOPPER_COUNTS = [16, 14, 14]` and `EXTRA_FLOOR_SHOPPER_COUNT = 10` (52 on a 3-floor mall, 122 on a 10-floor mall).
- **Fitted 3D sign text** (`scripts/env_sign.gd`, `scripts/mall_complex.gd`, `scripts/dungeon_rooms/mall_dungeon_room.gd`): `EnvSign.make_text(..., max_width, max_height)` measures the uppercase text with the fallback/label font plus outline (`text_width_px()`, `measure_text()`, `text_height_px()`, `fitted_outline_size()`, `fit_font_size()`; `FIT_MARGIN = 0.95`, `MIN_FONT_SIZE = 8`) and reduces `label.font_size` while keeping `pixel_size`; the outline size shrinks proportionally with the font so both the full width and the full cap-plus-outline height fit the box. Calls without a box keep the old behavior. `estimate_width()` now uses measured text. `MallComplex.store_sign_box()` returns the fascia box and is shared by `_spawn_store()` and the tests: 5.0 x 0.62 m for 5.6/8.4 m kits, 2.0 x 0.62 m for kiosks, and fallback `min(width - 0.5, 5.5) - 0.2` x 0.58 m (2.0 x 0.48 m for kiosks). `MallDungeonRoom` `CellSign` passes `_cell_sign_max_width()` and `CELL_SIGN_MAX_HEIGHT = 0.62`.
- **Tests**: new focused headless checks `tests/physics_sync_check.tscn` (29 checks, 0 fails), `tests/sign_fit_check.tscn` (195 checks, 0 fails), `tests/street_crowd_check.tscn` (20 checks, 0 fails) and updated `tests/mall_check.tscn` (608 checks, 0 fails). `_test_round32` in `tests/acceptance_test.gd` adds 29 checks for remote prop/cover state without sync loops, remote shield visuals, co-op and versus sync hooks, measured sign fitting including the outline height, mall shoppers and fitted facade signs, hidden pickup contact triggers and sync signals, remote pickup removal, HUD pickup banners, dense traffic on grid lines and 3-5 pedestrians per block loop. Full acceptance: `ACCEPTANCE checks=2388 fails=0`, 0 `SCRIPT ERROR`; compile check: 110 scripts, 0 failed. No windowed run was made: the sync, pickups, crowds and sign fitting were checked headlessly only.

## 24n. Round 33: itch.io media remake and replay/victory camera look-at fix

The user said the game is done and asked to remake all itch.io media and
stuff. All page media was recaptured from the finished round 32 game, the
page copy and docs were rewritten, the builds were re-exported, and the
replay capture exposed a real camera bug that was fixed.

- **Media rebuilt** (`itch/cover.png`, `itch/screenshots/01…16_*.png`,
  `itch/trailer.mp4`, `itch/gameplay.gif`): `bash tools/make_itch_media.sh`
  ran end to end on Godot 4.8. Shots run: `ITCH MEDIA done fails=0`, 19 PNGs
  at 1920x1080, 16 copied to the page. Trailer run: `ITCH MEDIA done
  fails=0`, 13 chapters, 63.3 s, 48.8 MB, 1920x1080 60 fps H.264 High + AAC
  stereo 48 kHz, measured -16.1 LUFS integrated / -1.3 dBTP / 12.0 LU LRA.
  GIF: 640x360, 15 fps, 5.4 s, 2.9 MB, cut from the Festival Plaza Infinite
  Run chapter. Cover: 1260x1000, 531 KB, gameplay crop from
  `shots/dungeon_aim.png`.
- **Capture driver** (`tools/itch_media.gd`): the shots and trailer now stage
  the current game: opening, main menu, map picker switched to Infinite
  Dungeon with seed 12345 (`SeedEdit`), Training Yard tutorial, Infinite
  Dungeon on Snowball Street (staged sidewalk from `Neighborhood.traffic_runs()`,
  spawned rival kid, aimed throw shot, homing double-tap shot), Snowball Mall
  lobby and hidden shop pickup banner (`MallComplex.hidden_pickups()` card
  pickup, then stepping out to a shopper walkway on the same floor), solo
  Santa Hunt story intro (seed 12345, `cinematic_showing()` wait), a
  one-player FFA match on Snowball Street through the normal multiplayer
  match code   (best-of-3, two round wins, replay saved, Play of the Game),
  Replays menu with the saved replay, replay viewer Player camera, gentler
  Fly camera orbit, Render Clip dialog, multiplayer setup, real two-player
  WebRTC lobby with the headless guest, Festival Plaza Infinite Run and
  mobile touch controls. The mall seed is logged and seed 12345 gives 6
  floors and 37 hidden pickups deterministically in this build. New trailer
  markers: `menu_end`, `picker_start/end`, `dungeon_start/end`,
  `mall_start/end`, `story_start/end`.
- **Post-processing** (`tools/itch_post.py`): new 16-screenshot map (main
  menu, map picker, Infinite Dungeon, homing snowball, Snowball Mall, hidden
  shop pickup, Santa Hunt story, tutorial, Play of the Game, replay viewer,
  Fly camera, Render Clip, multiplayer setup, multiplayer lobby, Festival
  Plaza, mobile touch controls); trailer chapters cut at the new markers
  (title, menu, picker, dungeon, mall, story, play_of_the_game, replays,
  replay_viewer, multiplayer, tutorial, festival_plaza, end_card); GIF cut
  from `plaza_start + 120` to `plaza_end`; cover source switched to
  `dungeon_aim.png` with a HUD-free crop. `tools/make_itch_media.sh` comment
  updated to Godot 4.8.
- **Replay and victory camera look-at fix** (`scripts/replay/replay_camera_rig.gd`,
  `scripts/replay/victory_cinematic.gd`, `tests/replay_cam_check.gd`): the
  first remade replay shots showed the Play of the Game and replay viewer/fly
  views with houses and sky but no kid. A headless probe found the replay
  actor and camera anchors correct, but `cam.global_transform.basis` was
  identity: every replay PhantomCamera3D had `look_at_target == null`.
  `_make_pcam` (and VictoryCinematic's `_make_stage_pcam`) assigned
  `look_at_target` before `look_at_mode`; PhantomCamera3D's
  `set_look_at_target` ignores assignments while `look_at_mode` is still
  `NONE`, and GLUED follow kept the camera position on its anchor while the
  rotation never turned toward the look anchor. Both now set
  `look_at_mode = SIMPLE` before `look_at_target`. `tests/replay_cam_check.gd`
  now checks all 7 replay PhantomCamera3Ds have a live look target
  (`_should_look_at`), the close-up camera's forward vector aims within 0.95
  dot of its look anchor after its tween, and both victory PhantomCamera3Ds
  have live look targets. `replay_cam_check` 42 checks, 0 failed. The replay
  shots and trailer were captured again after the fix.
- **Page copy and docs** (`itch/page.md`, `itch/README.md`, `README.txt`):
  page copy rewritten for the finished game (Godot 4.8; Tutorial, Infinite
  Dungeon, Infinite Run, Santa Hunt, Snowball Mall and hidden shop pickups,
  dense traffic and crowds, online co-op and physics sync, Play of the Game,
  replay viewer/editor, mods, credits, limits); README lists the 16
  screenshots, trailer, GIF, cover, upload checklist and how the media was
  made; `README.txt` media line now says 16 screenshots. Audit follow-up:
  credits now list SimpleDungeons as CC0 1.0 and generation-only (the
  tutorial dummy is the project's own `TrainingDummy`), the page says Mall
  Floor 2 for the upgrade shop (matching the 1-based HUD floor numbers), the
  README's floor and caption descriptions were corrected, unused markers and
  debug prints were removed from the capture tool, and section 26 lists the
  Android and iOS export commands.
- **Fresh builds** (exported after round 32; `build/` is git-ignored):
  Windows `snowball_street_win64.zip` 97,535,850 bytes; Linux
  `snowball_street_linux_x86_64.zip` 90,527,864 bytes; macOS
  `snowball_street_macos.zip` 119,559,166 bytes; Web `build/web/` refreshed
  (`index.pck` 107,649,812 bytes, `index.wasm`, `index.side.wasm`, `index.js`
  2,223,763 bytes, shell files) and `build/web/index.zip` rebuilt
  (81,618,585 bytes, 17 files including `server.py`); Android
  `build/Android/Snowball_Street_Android.apk` debug-exported and signed
  (194,881,626 bytes, Godot debug certificate, `apksigner verify` passes;
  release export has no keystore in the project); iOS
  `build/iOS/` refreshed via `--export-release "iOS"
  build/iOS/Snowball_Street_ios.ipa` (Xcode project + `Snowball_Street_ios.pck`
  78,993,376 bytes; no `.ipa` is built on Linux).
- **Checks**: compile check 110 scripts, 0 failed; `replay_cam_check` 42/0;
  `make_itch_media.sh` exit 0. Inspected downscaled screenshots, cover,
  trailer chapter frames/contact sheets and GIF frames; played through the
  media pipeline logs for markers and missing files. Trailer audio was
  measured, not listened to. Not run: a live two-person WebRTC session, the
  exported builds themselves (only export exit status and file presence/
  sizes were checked), and the full acceptance suite this round.

## 25. How the game works today

### Controls

| NES control | Keyboard | Gamepad | In the game |
| :--- | :--- | :--- | :--- |
| D-pad | W A S D or Arrow keys | D-pad or left stick | Move in 8 directions. While aiming (solo and multiplayer): steer the over-the-shoulder look (speed ramps up over 0.8 s) and tilt the aim up/down. In strafe mode (A + B): left/right sidesteps the kid and up/down changes the lob's arc distance instead of the camera pitch. Menus: move focus. |
| A | X or K | A (south) | Tap: crouch / stand (crouched next to cover = IN COVER); with Do U Lift and a trash can or box nearby, tap lifts and wears it as a shield. Double-tap: jump (snowballs pass under; a jump can land on top of cars and other cover). Hold: run. While aiming (B held): hold A = strafe mode, D-pad left/right sidesteps at 4.2 m/s without turning the look, D-pad up/down changes the arc travel distance (where the lob lands, 4 m to 30 m) without tilting the camera. Menus: confirm (X / K and pad A; pad A still confirms after a remap; on mobile/web touch: A button). |
| B | Z or J | B (east) | Tap: throw (leaves the kid's hand). Double-tap: homing snowball (6 s cooldown). Hold: over-the-shoulder aim (left/right looks, up/down tilts), release: aimed throw along the 3D aim, arcs over cover; with A held, a lob to the chosen arc distance. Menus: back / cancel a dialog (Z / J and pad B: map picker, mods, replays, lobby, pause, options, replay viewer, on-screen keyboard). On mobile/web touch: B button. |
| Start | Enter or Esc | Start | In a match: open the pause menu (solo and multiplayer). On a solo GAME OVER / solo Santa Hunt / Story result (no recap): restart the run. Every result screen shows PLAY AGAIN and MAIN MENU buttons: D-pad moves focus, A / Enter presses the focused button (PLAY AGAIN by default; multiplayer PLAY AGAIN returns to the lobby now, MAIN MENU leaves to the main menu), or click / tap them. In a cinematic dialogue balloon: skip the cinematic. On a multiplayer result: skip the Play of the Game (if it is up), otherwise open the pause menu options. On mobile/web touch: START button (also drawn alone on the result screen). |
| Select | Shift | Back / Select | Solo: mute + help overlay. Multiplayer: scoreboard. Options: switch to the next tab. Replay viewer: switch the focused player; in the fly camera, rise (A falls). Dialogue balloons: A advances, B finishes the typing. On mobile/web touch: SELECT button. |

Menus work with the controller through `MenuInput` focus rings: D-pad or
left stick moves focus, A confirms, B goes back; a focused slider or option
row uses left/right, and Select (Shift) switches Options tabs. The keyboard
A / B keys (X / K and Z / J) do the same as pad A / B in every menu, except
while a text field is focused. `MenuInput` consumes the joypad events it
handles and synthesizes `ui_accept` when a remapped `button_a`, or a keyboard
A key, is not bound to `ui_accept`. In replay fly mode Select rises and A
falls. Dialogue balloons use the same set: A advances, B finishes the
typing, Start skips a cinematic, and every prompt shows the matching input
icon from `InputIcons` (Xbox, Switch or keyboard, following the device and
`ControllerLayout`).
`override.cfg` maps `ui_accept` (Enter, numpad Enter, Space, pad
A) and `ui_cancel` (Esc, pad Start) to the NES-style controls. The project
input map (committed by the user in `project.godot`, round 11) binds `start` to
Enter, Escape and pad Start; numpad Enter is no longer bound to Start. The
pause menu opens on Start (Enter, Esc or pad Start) and closes on keyboard Esc
or pad Start/B; its buttons take Enter, Space and pad A. Options -> Controller picks the Auto / Xbox / Nintendo face-button layout:
`ControllerLayout` swaps joypad buttons 0 and 1 (and `ui_accept`) for Nintendo
pads, so A stays the confirm button in menus and the game. In multiplayer
setup the name and session fields are typed with the on-screen keyboard opened
from their Type buttons (click-only text fields, so a controller cannot get
stuck in them). On mobile and touch web browsers the code-drawn touch controls
(joystick bottom-left, A and B above the homing gauge, Select and Start
top-right) appear while the map is live: never in menus, while paused or
during the Play of the Game. A finger that lands on B (or A) can slide onto
the other button without lifting, so one thumb can hold B + A (aim, then lob
or strafe); lifting the finger releases both. On a result screen without a
recap (solo game over, tutorial complete, end of a multiplayer match after
the recap) the overlay switches to result mode and draws only the START
button, so a touch player can always play again.

### Solo rules

- Four solo modes: **Tutorial** (the Training Yard map, seven guided steps
  against a training dummy that cannot die; the picker opens on this mode),
  **Infinite Dungeon** (one life on a fresh seeded Snowball Street
  neighborhood, endless clear-based rival waves, an upgrade pick per cleared
  wave, a local top-10 high-score leaderboard on the result screen; replaces
  solo Arena Survival, which now only runs from the Mods menu), **Infinite
  Run** (endless streamed street on a built-in map) and **Santa Hunt**
  (`coop`: the co-op roguelike neighborhood run played alone on its own seed,
  with the full Story: The Stolen Charity Fund story - three neighbors'
  optional clues, the Mall Santa confrontation and the charity fund ending).
  Pick the mode and the map in the map picker: Tutorial -> Infinite Dungeon
  -> Infinite Run -> Santa Hunt. The picker shows only the maps that can run
  the selected mode; Infinite Dungeon and COOP are offered on every installed
  map except the Training Yard (the tutorial-only map). A new game shows
  Tutorial first.
- 5 hearts. One heart is lost per snowball hit; a hit gives 1.7 s of blinking
  invulnerability and a camera shake (solo only; in multiplayer hits give no
  invulnerability frames).
- Crouching within 1.15 m of live cover gives full protection (IN COVER).
  Jumping lets snowballs pass under, and landing on a car or other low cover
  stands the kid on top of it until they step off. Both avoid damage.
- Cover: snowbanks and snow forts break after several hits. Cars, bins, benches
  and gift stacks are solid. Knock-over physics props (trash cans, boxes) also
  block snowballs, count as cover, tip when hit and break apart.
- Santa Hunt / Story save houses are rare: only two of the six hunt districts
  get a save-spot house per seed. The neighborhood and the Snowball Mall are
  generated with SimpleDungeons: the mall lot sits on a random edge of the
  district grid and turns with the lot, so the mall moves between seeds. A
  rival wave waits until a player enters its district (or mall shop cell).
  The mall entrance opens into a huge seeded 3 to 10 floor mall: clear four
  shop waves to open the sliding doors to the next shop, the floor 1 upgrade
  shop (buy cards with rival money drops of $2-$5) and the top-floor Santa
  boss room. Walkable stairs, a walkable escalator and a rideable moving
  elevator join every pair of floors, and some small facade shops hide a
  heart or an upgrade card. Up to two +1 HEART cards raise the maximum from 5 to 7 and healing
  now reaches that full upgraded maximum. In Infinite Dungeon walking into a
  save house opens the XMB save screen once (the run pauses while it is open;
  the screen fades in with device prompts for Xbox, Nintendo or keyboard while
  the Music bus volume lerps to silence). A save stores the world seed, the save house and the kid's saved
  place, plus wave, money, cards, hearts, KOs, run time and loop count. The
  main menu's Load Save button (after Play Solo) lists those saves and loads
  them straight into Infinite Dungeon with the saved seed at the saved save
  house. Saved thumbnails leave out all game UI (CanvasLayers 16-199) and XMB
  menus (layer 200). Saves are only made in Infinite Dungeon.
- Story ending flow: beat the Mall Santa, the final letterboxed
  `santa_defeat` cutscene plays (Start skips it), then the screen dims and
  the scrollable credits roll plays over the boss room. Scroll with
  Up/Down, the D-pad or the mouse wheel; Start / A / Enter skips.
  When the roll ends, the CHARITY FUND RECOVERED! game end screen opens.
- Santa drops into a physics ragdoll at 0 HP (he lies where he falls);
  story cutscenes turn the kid, witnesses and Santa to face each other,
  and the dialogue/cutscene camera frames their faces.
- Clues are optional in Santa Hunt / Story: talk to the three witnesses in
  any order during exploration, but Santa still stays hidden until the
  hideout district is cleared (or, for the mall, the sliding doors are open
  and every mall shop cell is cleared). Zero clues is enough to fight him.
  One global wave counter runs across all districts (clearing wave 3 in one
  district starts wave 4 in the next) and is synced in co-op.
- Mini-map (Santa Hunt and Infinite Dungeon): 29 x 29 cells on the HUD;
  grey undiscovered, blue-grey visited, green completed district (every cell
  of a cleared neighborhood), red death cell (the kid died there with rivals
  within 32 m) until cleared.
  Inside Snowball Mall the mini-map shows a floor plan of the current floor
  with a cyan arrow at big room and stair entrances (not at the small facade
  shops).
- Throws leave the kid's hand: normal (tap B, 0.30 s cooldown), aimed (hold B,
  tilt up/down, release; 0.35 s, 18 m/s gravity arc), homing (double-tap B, 6 s
  cooldown, turns toward the nearest target). B alone turns the look only; B +
  A sidesteps while aiming and D-pad up/down changes the lob's arc distance
  (4-30 m, default 14 m); releasing B then lobs the snowball to that spot.
- Rival kids throw gravity lobs from their hands that can arc over cover.
- Health hearts: knocked-out rival kids drop a heart (45% chance, always on the
  third KO in a row without a drop). The heart heals 1 heart when collected
  below the current maximum hearts (base 5, more with +1 HEART cards), blinks
  after 12.5 s and expires after 16 s.
- Speeds: walk 6.2 m/s, run 9.5 m/s, crouch 3.3 m/s, aim strafe 4.2 m/s. Jump:
  0.72 s, 2.25 m high.
- Waves are clear-based in Infinite Run, Infinite Dungeon and arena runs: a
  new wave starts only after every rival kid of the current wave is gone.
  Clearing a wave opens the upgrade picker (pick 1 of 3 cards); after the pick
  a 0.9 s break runs and the next wave starts. The Tutorial keeps its old
  short break with no cards.
- Santa Hunt plots: each untouched district plot runs 2 rival waves (Cedar
  Lane and Station Square run 3). Each wave brings one more rival (capped at
  9) and opens a card picker when cleared. Clearing the last wave marks the
  district cleared and drops one giant key per wave (2 or 3 keys, labelled
  1/N); spare keys carry over to later gates. A seed-picked plot twist makes
  rivals heavy (+1 HP, slower throws) or rapid (-1 HP, faster throws).
- Infinite Run: score = distance + 100 per knocked-out enemy; wave n has
  min(10, 3 + n) rival kids.
- Infinite Dungeon: one life (zero hearts ends the run at once); score =
  100 per KO + 2 per second survived + 25 per cleared wave; a wave set for a
  fenced neighborhood (district a0..a5, the 48 x 48 m block between the
  streets) has min(12, 2 + wave) rival kids. The 29 x 29 patch (464 m
  period, 5x the old area) loops on every side: past +-232 m the kid wraps
  to the opposite edge at the same relative position (or to the nearest safe
  street cell when the destination is inside a room or the mall) and sees
  "THE STREETS LOOP ON". The whole neighborhood has no border walls;
  snowballs wrap too, while rivals, coins and pickups stay in the patch.
  Waves are per fenced neighborhood, not per 16 m grid cell: districts a0..a5
  are the wave zones, while the streets, the mall lot and the mall building
  hold no waves. Rivals are bound to their home neighborhood's fence, stay
  inside it and only aggro or throw while the kid stands inside it. Only one
  neighborhood wave stands at a time: entering an unvisited neighborhood
  despawns the old gang and spawns its wave inside the fence (re-entering a
  visited neighborhood does not), so walking out of a save house starts one
  gang, never one per cell crossed. Clearing every living rival marks the
  neighborhood's cells green and opens the upgrade picker; replacing a gang
  does not. Neighborhoods more than 72 m behind the kid (nearest fence
  distance) refresh every second: smashed cover and broken props rebuild with
  fresh variants and the neighborhood turns unvisited again so walking back
  spawns a fresh wave (no upgrade reward). Starting a new Infinite Dungeon
  run spawns the kid in the a0 neighborhood plaza; a loaded save still spawns
  at its save house. Saving happens only in
  Infinite Dungeon at save houses (XMB save screen; see the save house
  paragraph above). The top 10 runs are saved in `user://leaderboard.cfg` and
  shown on the result screen. Legacy solo arena runs (mods menu) still score
  100 per KO + seconds alive with wave n size min(12, 3 + 2n).
- Game over at 0 hearts shows the result overlay and stops there: solo runs
  record no replay and have no Play of the Game recap (both are multiplayer
  only). Start immediately plays again / restarts. The game remembers the last
  chosen map (in the map picker the solo mode always starts on Tutorial).
- Tutorial: the Training Yard has no waves and no timer. Coach Frost stands
  by the dummy and teaches each step in a Dialogue Manager speech bubble with
  the input icons (`dialogues/tutorial.dialogue`). The HUD step chip at the
  top centre names the step: MOVE (walk 2.5 m), JUMP (double-tap A), COVER
  (crouch by the snowbank on the left), THROW (tap B at the training dummy),
  AIM (hold B, release), HOMING SHOT (double-tap B) and LOB (hold B, hold A
  or slide the thumb from B to A, release B). The training dummy is a solid
  snowman-style target on a post with a red bullseye: the kid cannot walk
  through it, it takes any damage (hits flash and wobble it) and it never
  goes down. THROW places it about 5 m ahead; HOMING SHOT moves the same
  dummy about 8 m ahead so the homing snowball has room to chase. Finishing
  shows "TUTORIAL COMPLETE!" with no FINAL SCORE row (the tutorial is not
  scored) and a last Coach Frost line; Start plays the tutorial again. To
  reach it: Play Solo opens on MODE: TUTORIAL -> press the Training Yard card
  (the only card shown in Tutorial mode). The Training Yard map is never
  offered in Infinite Dungeon, Infinite Run or Santa Hunt, because rivals on
  that yard cannot throw snowballs.
- Built-in maps: Snowball Street, Frozen Park, Festival Plaza and Training
  Yard (`scripts/game_maps.gd`, scenes in `maps/`). Mod maps from the project
  `mods/` folder and from the user mods folder (`~/.local/share/snowball_street/mods`,
  folders or `.pck` files) join the picker when their scene has the entities a
  mode needs. Mod cards show the mod's preview image when it has one.

### Multiplayer rules

- 2 to 8 human players on a finite arena scene from `maps/` (or a mod map).
  No AI enemies, player vs player. The camera follows the kid as before, and
  holding B uses the same over-the-shoulder aim camera as solo.
- Each player gets a unique colour from 8 palettes. The palette index is the
  player's place in the sorted peer list, so every screen shows the same
  colours (the colour index travels in the state packets). In team modes the
  coat and sleeves take the team colour while the hat and scarf keep the
  player's own colour.
- Modes (lobby mode row, host picks): `ffa` (free for all, best of 3 rounds,
  3 KOs per round), `tdm` (Red vs Blue, best of 3 rounds, 8 team KOs per
  round), `koth` (stand alone on the hill zone, best of 3 rounds, 10 s per
  round), `ctf` (grab the enemy flag, bring it to your own flag base while your
  own flag is home, best of 3 rounds, 1 capture per round) and   `coop` (Co-op
  Santa Hunt: 3 waves of rival kids in a seeded neighborhood, an upgrade card
  after each wave, then the mall Santa boss, an end score and an MVP. The
  same mode is also in the solo list; the host shares the map seed with the
  clients, and that is the only difference between solo and multiplayer
  Santa Hunt). Teams
  come from the sorted peer list (index 0, 2, 4, 6 Red; 1, 3, 5, 7 Blue).
- After each versus round the losing players pick one of 3 modifier cards
  (`Upgrades.VS_CARD_IDS`); winners see a waiting panel and get no card. Every
  round starts with full hearts and no leftover snowballs.
- At the end of a full match the winner gets the victory cinematic (name +
  "VICTORY" + one of 5 Blender victory clips), then the Play of the Game, then
  everyone returns to the same lobby.
- One player creates a session and shares the 5-character ID. Friends join with
  that ID. Everyone needs the same build (same `app_id`).
- The host picks the mode and the map (only maps that can run the mode are
  offered) and starts the match. Late joins are refused.
- Each peer simulates its own kid and sends state at 20 Hz through the host.
  A hit removes one heart; cover, crouching and jumps protect the kid as in
  solo. A hit gives no invulnerability frames in multiplayer: only a respawn
  gives spawn protection (2.6 s, blinking). At 0 hearts the kid goes limp and
  stays a ragdoll until respawn. The respawn timer is 10 s and a skippable
  HOW YOU DIED replay (last 4.5 s) plays while it runs. With 2 players or fewer
  skipping the replay also skips the timer and respawns at once; with more than
  2 players the timer keeps running. The kid comes back at a team spawn (or a
  free-for-all spawn) with full hearts and spawn protection, and the thrower
  gets 100 score and one KO. In CTF a downed carrier drops the flag. A downed
  player whose round ends still gets the card picker or waiting panel: the
  death replay closes, and the kid stays frozen after respawning until the next
  round starts.
- Throws: tap = normal, hold B and release = aimed arc with the same
  over-the-shoulder aim as solo (left/right looks and turns the kid, up/down
  tilts the throw), double-tap = homing. A + B sidesteps with left/right and
  up/down changes the lob's arc distance (not the camera pitch). Homing balls
  turn toward the nearest kid to the throw that is not the thrower.
- Select opens the scoreboard (PLAYER, TEAM, KOs, DOWNS, HEARTS, SCORE). The
  lobby roster shows a colour dot for every player and team tags in team
  modes, and scrolls when all 8 players are in.
- When a mode target is reached the match ends with a result overlay on every
  peer (the winner's peer sends a reliable `match_over` event), every peer
  saves its own replay, and the Play of the Game recap plays (the host shares
  the small recap choice over the match relay; no server holds replay data).
  When the recap ends, the host returns everyone to the same lobby
  (`Net.return_to_lobby()` -> `returned_to_lobby`), keeping the session ID,
  host role and roster, so the host can pick the next map/mode and start the
  next round directly. Start opens the pause menu. The match keeps running
  while the menu is open; the local kid stops, leaves the hill and drops a
  carried flag. Leave Match (client) / Main Menu (host) leaves the session and
  goes back to the main menu. If the host leaves, the other players get a
  message and return to the main menu.
- Host mod maps: when the host starts a round on a mod map, the host gets the
  pack bytes (`GameMaps.mod_pack_bytes`, exporting a folder mod to
  `<user mods>/<id>.pck` first) and sends the `.pck` to every client in 8192-
  byte chunks over the host relay (`client_mod_begin`, `client_mod_request`,
  `client_mod_chunk`, `client_mod_ready`, `client_mod_abort`) together with a
  SHA-256 mod fingerprint (`mod_content_fingerprint`). Clients install it with
  `GameMaps.install_received_pck` into their own user mods folder, check the
  installed mod against the host's fingerprint, reload the mods, and report
  ready; a client that already has a same-id mod with different files reports
  a failure instead of using its own copy. The host starts the match when all
  are ready. The lobby shows transfer progress and disables Start while busy. A
  web player cannot install mods, so a host cannot start a mod map while a web
  player is in the lobby, and a web client cannot join a lobby with a mod map
  selected.
- Internet is needed for the tracker (`wss://tracker.androodev.com`). The relay
  switch adds TURN servers for strict networks.

### Screen flow

```text
Opening (3 logos)  ->  Main Menu
Main Menu  ->  Play Solo      ->  Map Picker  ->  Loading screen  ->  Main (solo)
Main Menu  ->  Load Save      ->  XMB load menu  ->  Main (Infinite Dungeon from the saved seed + save house)
Main Menu  ->  Mods          ->  Mods Menu   ->  Loading screen  ->  Main (legacy arena sandbox on the mod map)
Main Menu  ->  Replays        ->  Replays Menu  ->  Watch Replay  ->  Replay Viewer (Back returns to Main Menu)
Main Menu  ->  Multiplayer    ->  Setup (Create / Join session)  ->  Lobby  ->  Loading screen  ->  Main (multiplayer)
Main Menu  ->  Options / Credits  (Maaack windows; Options has the Controller tab)
Main (solo)   ->  Start  ->  Pause Menu  ->  Resume / Restart / Options / Main Menu / Quit Game
Main (multi)  ->  Start  ->  Pause Menu  ->  Resume / Options / Leave Match / Quit Game
Main (solo)   -> 0 hearts / tutorial complete -> result overlay (no replay, no recap) -> Start plays again
Main (Story)  -> Mall Santa defeated -> final cutscene -> screen dims + scrollable credits roll -> CHARITY FUND RECOVERED! result overlay
Main (multi)  -> target reached -> replay saved + result overlay + Play of the Game recap
Main (multi)  -> after recap: everyone returns to the same Lobby (same session and roster)
On mobile / touch web: joystick + A / B / Select / Start drawn over Main while playing; START only on the result screen
```

The map picker has a solo mode row (Tutorial -> Infinite Dungeon -> Infinite
Run -> Santa Hunt, opening on Tutorial) and the lobby has a multiplayer mode
row (FFA, TDM, KOTH, CTF). Only maps that can run the chosen mode are shown. The Mods menu lists the loaded mods
with their preview image and has Play, Export .pck, Open Mods Folder and Back
buttons. The Replays menu lists saved replays (replays older than 30 days are
deleted when the main menu starts and when the Replays menu opens) with the
selected replay's details and highlights, and
has Watch Replay, Save Replay Copy, Delete, Open Replays Folder (desktop) and
Back buttons. The replay viewer has Player / Follow / Fly cameras, player
switching, timeline scrub, speeds 0.25x-4x, highlights, Mark In / Mark Out,
Render Clip (up to 1080p 60 fps, at most 30 s) and Save Replay. The lobby lists
mod maps for the host; when the host starts on a mod map, the `.pck` is sent
to every client before the match loads. After a multiplayer round every peer
saves its own replay and returns to the same lobby; no dedicated server is
needed.

### Files in the project

| Path | What it is |
| :--- | :--- |
| `README.txt`, `LICENSE` | Short readme ("my first, and probably last, fully AI generated game") and the MIT licence. |
| `project.godot` | Project settings: main scene (opening), autoloads `Game` and `Net`, input actions, Maaack theme, enabled plugins. Round 9 enabled `rendering/textures/vram_compression/import_etc2_astc` for the universal macOS export. Round 13: the user's Godot 4.8 update added `textures/streaming/enabled=true` and `occlusion_culling/use_occlusion_culling=true`; the project adds the 128 MB streamed-texture memory budget, `renderer/rendering_method.mobile="gl_compatibility"` for Android/mobile, and keeps MSAA 4x on desktop. |
| `.gitignore` | Keeps generated folders out of git, including `build/` (export output), `/itch/` (the itch.io page copy and generated media, round 9) and `/src/` (the Blender source of the kid, round 13). |
| `export_presets.cfg` | Export presets: Windows Desktop, macOS (Universal, ad-hoc signed), Linux and Web (round 9 added macOS; round 12 points the Web preset's `html/custom_html_shell` at `res://html/shell.html`). |
| `html/shell.html` | Custom HTML shell for the Web export (round 12): loading overlay in the menu style with the title and subtitle, a 2D canvas scene of one kid running down a snowy street while snowballs fly past him, the snowball-tipped progress bar and the error notice. Keeps the Godot placeholders, feature check, service-worker reload and `engine.startGame()` boot logic of the default Godot 4.7.2 shell. |
| `override.cfg` | Remaps `ui_accept`, `ui_cancel`, `ui_page_up`, `ui_page_down` for the NES-style controls. |
| `main.tscn` | Match scene: `Main` (controller), `MainCamera`, `World`, `Actors`, `HUD`. |
| `scenes/menus/main_menu.tscn` | Custom main menu with the live 3D AI-vs-AI battle backdrop and the "Malicious Compliance Covered in Snow" subtitle (the text is set in `scripts/menus/snowball_main_menu.gd`). |
| `scenes/menus/map_picker.tscn` | Solo map picker overlay. |
| `scenes/menus/multiplayer_menu.tscn` | Multiplayer setup + lobby (lobby roster scrolls, 8 players, colour dots). |
| `scenes/menus/mods_menu.tscn`, `scripts/menus/mods_menu.gd` | Mods menu: mod list, preview image, details, Play, Export .pck, Open Mods Folder, Back. |
| `scenes/menus/replays_menu.tscn`, `scripts/menus/replays_menu.gd` (`ReplaysMenu`) | Replays library: saved replays, details, auto-generated highlights, Watch Replay, Save Replay Copy (writes to `Documents/SnowballStreet/Replays` directly on desktop, downloads on web), Delete, Open Replays Folder, 30-day cleanup on open. |
| `scenes/dialogue_balloon.tscn`, `scripts/dialogue/dialogue_balloon.gd` (`SnowballDialogueBalloon`) | Dialogue Manager balloon: modal, pauses the tree, A advances / finishes typing, B finishes typing, Start skips cinematic balloons. |
| `scripts/dialogue/dialogue_icon_label.gd` (`DialogueIconLabel`), `scripts/dialogue/input_icon_text.gd` (`InputIconText`) | Replace `[input_*]` tokens with Kenney input icon images in dialogue lines and plain labels. |
| `scripts/input_icons.gd` (`InputIcons` autoload) | Picks Xbox, Switch or keyboard prompt icons from `ControllerLayout` and the last input device. |
| `scripts/npc.gd` (`StoryNpc`) | Kid pawn with a name label, a persistent speech bubble and a screen-space prompt bubble with an input icon. |
| `scripts/story_director.gd` (`StoryDirector`) | Story Mode state machine: intro cinematic, three neighbors and clues, mall trigger, Mall Santa confrontation and boss, ending cutscene, credits roll and result. Faces the cast toward each other for every shot. |
| `scripts/credits_roll.gd` (`CreditsRoll`) | Scrollable end credits overlay after the final cutscene: dark scrim, auto-scroll, manual scroll (D-pad / arrows / mouse wheel), Start / A / Enter skip, modal, reads `menuExamples/ATTRIBUTION.md`. |
| `dialogues/tutorial.dialogue`, `dialogues/story.dialogue` | Dialogue Manager scripts: Coach Frost tutorial steps and The Stolen Charity Fund story. |
| `scenes/replay_viewer.tscn`, `scripts/replay/replay_viewer.gd` (`ReplayViewer`) | Overwatch-style replay viewer/editor with the Player / Follow / Fly cameras, scrub, highlights, clip marks, render dialog and Save Replay. |
| `scripts/replay/replay_data.gd` (`ReplayData`) | Replay Resource metadata, events, highlights and the `"SSRP"` binary tick payload (20 Hz, input masks). |
| `scripts/replay/replay_recorder.gd` (`ReplayRecorder`), `scripts/replay/replay_store.gd` (`ReplayStore`) | Per-peer match recorder and the `user://replays` store (save, load, list, copy, bytes export, 30-day expiry purge). |
| `scripts/replay/replay_highlights.gd` (`ReplayHighlights`) | Auto-generates the Play of the Game and the other 10-30 s highlight windows. |
| `scripts/replay/replay_playback.gd` (`ReplayPlayback`) | Replay world: map loading, remote kid/enemy pawns, tick sampling for scrubbing, camera modes and fly camera, replayed effects. Round 16: its actors set `ragdoll_enabled = false` so downed replay kids keep the deterministic `Knockout` clip. |
| `scripts/replay/potg_overlay.gd` (`PotgOverlay`) | Full-screen Play of the Game recap over the result screen (SubViewport playback, skip, runs while paused). |
| `scripts/replay/avi_writer.gd` (`AviWriter`), `scripts/replay/highlight_renderer.gd` (`HighlightRenderer`) | MJPEG AVI container writer and the highlight clip renderer (only clips up to 30 s, up to 1080p 60 fps, desktop only). |
| `scripts/menu_input.gd` (`MenuInput`) | Controller focus-ring helper for every menu: D-pad/stick move, A confirm on pad A and keyboard X / K (with synthesized `ui_accept`), B back on pad B and keyboard Z / J, keys left to focused text fields, slider/option left-right, enable/disable. |
| `scripts/controller_layout.gd` (`ControllerLayout`) | Xbox / Nintendo face-button layout: auto-detect Nintendo pads, swap joypad buttons 0/1 (and `ui_accept`), saved in `CustomSettings/GamepadLayout`. |
| `scripts/menus/onscreen_keyboard.gd` (`OnscreenKeyboard`) | Controller-friendly 8-column on-screen keyboard for the multiplayer name and session ID fields. |
| `scripts/menus/dialog_back.gd` (`DialogBack`) | Shared pad B / Esc close handler for the embedded FileDialogs in the replay viewer and the Replays menu. |
| `scripts/mobile_controls.gd` (`MobileControls`) | Code-drawn mobile / touch-web controls (joystick, A, B, Select, Start) shown while playing on a mobile device; slide-to-A between the A and B buttons (hold B, slide onto A, both stay down); START-only result mode on a result screen without a recap. |
| `menuExamples/scenes/menus/options_menu/controller/` | Options "Controller" tab (Auto / Xbox / Nintendo layout, detected pads), added to the options tabs. |
| `scenes/player_pawn.tscn`, `scripts/player_pawn.gd` (`PlayerPawn`) | Reusable rigged kid pawn used by the player and every remote kid: builds `KidVisual` / `KidModel`, paints palette and team colours (`part_color`), exposes the blend-tree calls (`drive_anim`, `play_throw`, `play_jump`, `play_hit`, `set_knockout`, `reset_anim`) and forwards the ragdoll calls (`start_ragdoll`, `stop_ragdoll`, `is_ragdolled`, `ragdoll_hip_position`, round 16). |
| `models/kid.glb` (+ `.import`) | Rigged mid-poly kid (round 15 remake from 91 clean quad parts): 26,858 triangles in `Kid_Body` (15,580) and `Kid_Head` (11,278, with `Blink`, `Smile`, `Angry` blend shapes), 25-bone skeleton, 8 actions (the GLB clips `Idle_loop`, `Run_loop`, `Crouch_loop`, `Aim_loop` import as linear loops named `Idle`, `Run`, `Crouch`, `Aim`; `Jump`, `Throw`, `Hit`, `Knockout` do not loop), six tinted materials (`KidCoat`, `KidHat`, `KidScarf`, `KidTrim`, `KidSkin`, `KidDark`) with embedded 1024 baked diffuse, normal and roughness maps. Exported from Blender 5.3.0 with the user's `Godot_GLTF` preset. |
| `models/kid_textures/` (`kid_diffuse.png`, `kid_normal.png`, `kid_roughness.png`) | 1024² baked maps (round 14 remake; diffuse atlas shared by body and head, neutral luminance for the tinted parts and full colours for `KidDark`), imported as Godot 4.8 streamed textures (`streamed_texture_2d`, `StreamedTexture2D`, S3TC/BPTC and ETC2 outputs) and used by all runtime kid materials. `models/kid_kid_*.png` are the copies Godot extracts from the GLB for the scene's own materials. |
| `src/` (git-ignored) | Blender source of the kid (round 15 remake): `kid.blend` (baked rigged kid in `COL_Geo`, 91 separate clean-quad parts with real `Src_*` materials in `COL_Source`, lookdev, and the hidden `Travis TouchdownExample` reference collection), `travis_reference.blend` (snapshot of that reference collection, appended on each build), `PRODUCTION_BRIEF.md` and the Python generator (`kid_quads.py`, `kid_parts.py`, `kid_core.py`, `kid_finish.py`, `kid_anim.py`, `build_kid.py`, `kid_review.py`), plus `kid_stats.json` and an empty `.gdignore` so Godot does not import or export the folder. Not in git. |
| `scripts/kid_model.gd` (`KidModel`) | Instances `models/kid.glb` (two skinned meshes, 8 surfaces), paints the six atlas materials tinted per palette with the streamed diffuse, normal and roughness maps, attaches the held snowball to the `Hand_R` bone and builds the `AnimationTree` blend tree with the imported loop modes (rounds 13-14). Round 16 adds `start_ragdoll`, `stop_ragdoll`, `is_ragdolled`, `set_ragdoll_solid` and `ragdoll_hip_position`. |
| `scripts/kid_ragdoll.gd` (`KidRagdoll`) | Physics ragdoll child of `KidModel` (round 16): 22 `RigidBody3D` bodies with colliders fitted to the per-bone vertex bounds of `models/kid.glb`, 21 `Generic6DOFJoint3D` ball joints with per-joint angular limits in the kid's upright frame, drives the skeleton bones from the bodies while the `AnimationTree` is off, and `static knock_launch()` builds the launch velocity and tumble for every caller. Round 16 fix: layer 16, mask 1 | 2 | 4 | 16 (ground, player, rivals, other ragdolls) and `set_solid(false)` to stop collision once a body has fully faded. |
| `scenes/loading_screen.tscn` | Custom loading screen. |
| `menuExamples/scenes/opening/opening.tscn` | Opening logo intro (main scene): F1dg3t logo, Godot logo, WebRTC logo → main menu. |
| `F1dg3t.png` (`.import`) | F1dg3t logo, the first logo in the opening scene (added in round 7). |
| `scripts/main.gd` | Match controller: states, clear-based solo waves, synced player colours, solo and multiplayer flow (including the tutorial mode and its completion screen), pause wiring, multiplayer-only replay recording/finalize, Play of the Game flow, lobby return, mobile controls wiring (playing and result mode). Round 13: two-split sun shadow (55 m, 38 m on phones), mobile MSAA off and fewer snow particles (`_apply_low_end_defaults`), house occluders for saved map houses. |
| `scripts/tutorial_director.gd` (`TutorialDirector`) | Seven-step tutorial flow (move, jump, cover, throw, aim, homing shot, lob), HUD step prompts, moves the single training dummy for the throw and homing lessons, and the completion signal. |
| `scripts/training_dummy.gd` (`TrainingDummy`) | Tutorial training dummy: a snowman-style target on a post with a red bullseye, no health pool, takes any damage (`hits_taken`, `damage_taken`), flashes and wobbles, never knocked out; in the `training_dummies` group (`TrainingDummy.GROUP`) so snowballs hit it and the homing shot chases it, with a solid `StaticBody3D` (`DummyBody`) on layer 4 so the kid cannot walk through it. |
| `scripts/player.gd`, `scripts/input_state_machine.gd` | Player kid (built from `PlayerPawn`), A + B lob arc and aim distance, palette/team paint, and the tap / double-tap / hold detectors. Round 16: a lethal `take_hit(1, from_dir)` normalises the visual, sets collision layer 0 and mask 0 and starts the ragdoll launched away from the snowball; the downed shadow follows the ragdoll hips and `revive()` / `reset_state()` stop it, restore layer 2 and mask 1 | 4 | 16 and keep the facing yaw. Round 16 fix: `BODY_MASK` is 1 | 4 | 16 so the player scans the ragdoll layer, `_push_ragdolls(delta, intended_velocity)` nudges a body the kid walks into (using the pre-slide walk vector), and `global_position.y` is reset to 0 after `move_and_slide()`. |
| `scripts/snowball.gd`, `scripts/enemy.gd`, `scripts/cover.gd` | Projectile modes (homing chases rival kids or the tutorial training dummy), enemy AI, cover objects and fitted colliders. Round 16: snowballs pass their direction into `take_hit`; a knocked-out rival kid is normalised (emerge scale) and ragdolls away from the hit, fades 0.80-1.35 s and is freed at 1.45 s. Round 16 fix: `BODY_MASK` is 1 | 2 | 4 | 16 so the rival scans the ragdoll layer, it stays at y = 0 after `move_and_slide()`, and it calls `set_ragdoll_solid(false)` when the fade completes and the ragdoll is still solid. |
| `scripts/world.gd` | Endless streamed map lane for solo Infinite Run. Round 13: scenery fades out past 80 m (gone by 95 m) with visibility ranges; houses are named `House_L` / `House_R`. Round 16 fix: `Ground` `StaticBody3D` on layer 1 (`GroundShape` `BoxShape3D` 160 x 1 x 20000, top at y = 0) gives the streamed lane a solid snow surface for ragdolls and snowballs. |
| `scripts/game_maps.gd` | Built-in map registry, mod loader (`reload_mods`) for project `mods/` and the user mods folder (folders + `.pck` files), `map.gd` parser, preview textures, `.pck` export (`export_mod_pck`), pack bytes for multiplayer (`mod_pack_bytes`), install of received packs (`install_received_pck`), mod content fingerprint for the same-id version check (`mod_content_fingerprint`), `ModHelp.txt` writer, scene analysis (entity counts), `modes_for_map`, `maps_for_mode`, `supports_mode`, web flag. |
| `scripts/game_modes.gd` | The six arena modes (`ALL`) plus the solo-only Tutorial (`KNOWN`; `SOLO_MODES = [infinite, arena, tutorial]`): names, descriptions, targets, required scene features, team helpers, team colors, and the 8 player palettes (`MAX_PLAYERS = 8`). |
| `scripts/map_props.gd` | Map scene props (houses, trees, lamp posts, pond, fence, ...) built from primitives by the map builder. Round 13: every house gets a `BoxOccluder3D` occluder (`HouseOccluder`) for occlusion culling. |
| `maps/street.tscn`, `maps/park.tscn`, `maps/plaza.tscn`, `maps/tutorial.tscn` | Built-in arena map scenes (ground, walls, covers, entities, scenery). Training Yard is the tutorial-only yard with one fixed snowbank cover by the lane. |
| `ent/ffa_spawn.tscn`, `ent/team_spawn.tscn`, `ent/flag.tscn`, `ent/hill.tscn` | Area3D key-point entities for maps (`@tool` scripts in `ent/*.gd`). Their pads, rings, flags and labels are editor-only debug shapes that follow the exported team/radius in the editor and are hidden at runtime (round 9). |
| `ent/heart.tscn`, `ent/heart.gd` (`HeartPickup`) | Health heart pickup built on the user's `Heart` model (`ent/Heart.glb`, `Heart.blend`). |
| `mods/ModHelp.txt` | User's mod map format notes. The game writes the same text into the user mods folder. Mod map folders go in `mods/`. |
| `mods/example_arena/` | Example mod "Snow Fort Arena" (`map.gd`, `arena.tscn`, `preview.png`): 5 modes, preview picture. |
| `tools/build_maps.gd` + `.tscn` | Rebuilds the four arena scenes in `maps/` (including `tutorial.tscn`) from the definitions. |
| `scripts/camera_follow.gd` | Follow camera + over-the-shoulder aim view (solo and multiplayer) with the look ramp and the strafe pitch lock. |
| `scripts/hud.gd`, `scripts/heart_bar.gd`, `scripts/homing_gauge.gd` | HUD, hearts, homing cooldown gauge, scoreboard, help, tutorial step panel at the top centre, game over / match over (sized to fit 1280x720); the result note is used by multiplayer results only (solo game over has no replay or recap note); the Tutorial result hides the FINAL SCORE row (`show_match_over(..., show_score = false)`). |
| `scripts/game_audio.gd` | Runtime sound synthesizer (no audio files). |
| `scripts/game_visuals.gd`, `scripts/kid_visual.gd` (`KidVisual`) | Primitive helpers and colors; KidVisual builds the rigged kid (KidModel) with its flat shadow and held snowball (round 13; before that it built the kid from primitives). |
| `scripts/game_session.gd` (autoload `Game`) | Mode, map, username, saved settings, scene changes through the loading screen. |
| `scripts/loading_screen.gd`, `scripts/loading_art.gd` | Loading screen logic and drawn art. |
| `scripts/menu_battle.gd`, `scripts/menus/menu_backdrop.gd` | AI-vs-AI snowball fight behind the menus. Round 13: the diorama kids are `KidModel`s driven by the blend tree (Aim wind-up, Throw one-shot, Hit and Knockout when staggered); mobile drops MSAA and snow particles. |
| `scripts/menus/snowball_main_menu.gd` | Main menu buttons (7: Play Solo, Multiplayer, Mods, Replays, Options, Credits, Exit), controller ring, the "Malicious Compliance Covered in Snow" subtitle and the 3D backdrop hookup; opens the map picker, Mods menu, Replays menu and template windows. |
| `scripts/menus/map_picker.gd` | Solo map picker: solo mode row, map and mod cards (preview image, thin scrollbar, padding), disabled cards. |
| `scripts/menus/menu_style.gd` | Shared code-built menu look (colors, buttons, panels). |
| `scripts/pause_menu.gd` | Pause menu CanvasLayer, controller ring and the options window (with its own MenuInput ring). |
| `scripts/ui_scale.gd` | Shared compact UI scale helper (`Factor 0.84`): `wrap_layer`, `wrap_layer_children`, `scale_screen_root`, `is_scaled`. |
| `scripts/mall_complex.gd`, `scripts/mall_cell_door.gd` | Seeded 3-floor Snowball Mall generator (4 combat shop cells, floor-1 upgrade shop, floor-2 boss room, stairs/escalator/elevator, roof reveal, surface provider) and sliding unlockable shop doors. |
| `scripts/shop_overlay.gd`, `scripts/money_pickup.gd`, `scripts/physics_prop.gd` | Mall upgrade-card shop UI, rival KO money coin pickup, and knock-over RigidBody trash can / box cover props with shield visuals. |
| `scripts/net/network_manager.gd` (autoload `Net`) | WebRTC/Tube sessions, lobby, roster, map, start, TURN switch, host mod `.pck` transfer RPCs with mod fingerprint passing and checks, return-to-lobby, map title/author metadata, web-player mod guard. |
| `scripts/net/tube_context.tres` | Tube settings: app id, character set, tracker, STUN. |
| `scripts/match_sync.gd`, `scripts/remote_player.gd` | Host-relayed match RPCs (state, throws, hits, events, and `broadcast_data` for the Play of the Game choice) and the smoothed remote kid (uses `PlayerPawn`, palette colours, team paint). Round 16: a downed remote kid ragdolls backward locally, shadow and name tag follow the hips, and the ragdoll stops on revive unless `ragdoll_enabled` is false (replay actors). |
| `addons/` | `maaacks_menus_template`, `clean_copy_examples`, `plugin_updater`, `godot_mcp`, `tube`, `webrtc_native`. |
| `menuExamples/` | Copied Maaack template examples and resources (theme, windows, opening, credits, Kenney input prompts). |
| `tools/setup_project.gd` | Rebuilds the NES InputMap and `main.tscn`; sets the main scene. |
| `tools/compile_check.tscn` / `.gd` | Loads every script (in `scripts/`, `ent/`, `tools/` and `tests/`) and main scene to catch compile errors: 59 scripts in round 11, 60 in round 13 with `scripts/kid_model.gd`, 61 in round 16 with `scripts/kid_ragdoll.gd`. |
| `tools/itch_media.tscn` / `.gd` | In-engine capture driver for the itch.io media (`--mode=shots` and `--mode=trailer`, `--out` default `user://itch_media_shots`); drives the real menus, the solo arena, the Tutorial, the replay viewer, the online lobby and a one-player FFA match for the replay and Play of the Game chapters, and prints `ITCH MEDIA MARK` lines for the trailer cut. |
| `tools/itch_guest.tscn` / `.gd` | Headless second game process ("Snow Kid") that joins the host's WebRTC session through the public tracker (no TURN relay) for the two-player lobby parts of the media. |
| `tools/itch_post.py`, `tools/make_itch_media.sh` | Itch.io post-processing (screenshots copy, trailer cut and upscale, GIF, cover) and the one-command rebuild script. |
| `itch/` | Generated itch.io media: `cover.png`, `screenshots/` (16 PNGs at 1920x1080), `trailer.mp4`, `gameplay.gif`, `page.md` (page copy) and `README.md` (upload checklist + how to regenerate). |
| `tests/acceptance_test.*` | Headless acceptance suite. Round 18: 1688 checks, 1 failed (the same pre-existing heart-model check; headless, 0 script errors; new checks cover input icons, token replacement, Dialogue Manager balloon A/B/Start rules, the Options tab Select cycle, replay fly look/speed, StoryNpc bubble restore, solo Santa Hunt knockout/respawn without a death recap, Story Mode from intro to restart, Coach Frost's tutorial bubble and the default D-pad actions using their physical D-pad buttons with no face buttons). The suite resets the in-memory InputMap to project defaults at the start and after Options screens, and points `PlayerConfig.use_config_path()` at a temp file, so tests never change the player's real `player_config.cfg`. Round 13 (Godot 4.8): 1327 checks, 1 failed (the pre-existing heart-model check "heart model RigidBody is frozen with physics off", already failing on 4.8 before round 13); 41 new checks for the kid model, baked maps, streamed textures, blend tree, palette/team/rival painting, streaming budget, mobile renderer, house occluders and distance culling; the old `Pawn/Visual/Body` / `Hat` checks now read `PlayerPawn.part_color()` / `KidModel.surface_material()`; the arcing-cover throw uses a 0.10 aim pitch. Round 12 (Godot 4.7.2): 1286 checks, 0 failed (22 checks for the custom Web loading shell plus the Escape-to-Start pause check; see section 15); round 11 added 25 Tutorial dummy checks and 22 keyboard A / B menu checks. |
| `tests/mp_test.*`, `tests/run_mp_test.sh` | Two-process + late-joiner WebRTC match test (lobby return, same-id mod mismatch rejection, host mod map transfer with fingerprint check, second round on the mod map). Round 13: runs on Godot 4.8, 0 failed; the remote-kid colour check reads `KidModel.surface_material("KidCoat")`. Round 18: re-run passed (`MP TEST PASSED`, host/client/late exit 0). |
| `tests/visual_tour.*` | Windowed screenshot tour (saves PNGs and a rendered highlight AVI to /tmp/snowball_shots or `$SNOWBALL_SHOT_DIR`). |

## 26. How to run and test it

Set `GODOT` to your Godot 4.8 binary (the user upgraded the project to 4.8
in round 13; older pulls still run on 4.7.2) and run from the project folder:

```bash
cd /home/f1dg3t/source/snowball-street
GODOT=/home/f1dg3t/.apps/Godot/Godot_v4.8-stable_linux.x86_64

# Play the game
"$GODOT" --path .

# Import assets after a fresh checkout (creates .godot)
"$GODOT" --headless --path . --import

# Compile check: every script, entity and map scene
"$GODOT" --headless --path . res://tools/compile_check.tscn

# Rebuild the arena map scenes in maps/ from the map definitions
"$GODOT" --headless --path . res://tools/build_maps.tscn

# Headless acceptance suite (needs internet: tracker + TURN API)
"$GODOT" --headless --path . res://tests/acceptance_test.tscn

# Two-process WebRTC match test: host, client, late joiner (needs internet)
bash tests/run_mp_test.sh

# Eight-instance WebRTC test: host + 7 clients, all modes, coop Santa Hunt, late join, disconnect
bash tests/run_mp8_test.sh

# Same test, windowed client that also saves match screenshots
bash tests/run_mp_test.sh /tmp/snowball_shots_mp

# Windowed visual tour (needs a display; saves 31 PNGs + a rendered highlight AVI; add SNOWBALL_SHOT_DIR=/some/folder to choose the folder)
DISPLAY=:0 "$GODOT" --path . res://tests/visual_tour.tscn

# Build the itch.io media in itch/ (needs ffmpeg, ffprobe, python3 + Pillow; gamescope recommended on Linux; about 5 minutes)
GODOT_BIN="$GODOT" bash tools/make_itch_media.sh

# Export builds: the presets in export_presets.cfg are Windows Desktop, macOS, Linux, Web, Android and iOS
"$GODOT" --headless --path . --export-release "macOS" build/snowball_street_macos.zip
"$GODOT" --headless --path . --export-release "Windows Desktop" build/snowball_street_win64.zip
"$GODOT" --headless --path . --export-release "Linux" build/snowball_street_linux_x86_64.zip
"$GODOT" --headless --path . --export-release "Web" build/web/index.html
# Android has no release keystore in the project; the debug export is signed
# with Godot's debug certificate. iOS on Linux writes an Xcode project + .pck
# (no .ipa); build and sign it on macOS.
"$GODOT" --headless --path . --export-debug "Android" build/Android/Snowball_Street_Android.apk
"$GODOT" --headless --path . --export-release "iOS" build/iOS/Snowball_Street_ios.ipa

# Restore the default input bindings and main.tscn
"$GODOT" --headless --path . -s res://tools/setup_project.gd
```

Results of the last full run (round 17 ran the compile check, the acceptance
suite and the WebRTC match test headless on Godot 4.8; round 13 ran the
windowed kid render probes on Forward+ and Compatibility and the windowed
visual tour; round 12 ran a Web test export on 4.7.2; round 10 ran the
itch.io media build; round 9 ran the visual tour and a macOS test export; the
map builder row is from round 8, and the 1080p60 render probe row is from
round 6 and was not run again in later rounds):

| Check | Result |
| :--- | :--- |
| Compile check | Round 33: 110 scripts, 0 failed (Godot 4.8). Round 32: 110 scripts, 0 failed (Godot 4.8). Round 31: 110 scripts, 0 failed (Godot 4.8). Round 28: 107 scripts, 0 failed (Godot 4.8). Round 27: 106 scripts, 0 failed (Godot 4.8). Round 26: 103 scripts, 0 failed (Godot 4.8). Round 25: 98 scripts, 0 failed (Godot 4.8). Round 24: 96 scripts, 0 failed (Godot 4.8). Round 16: 61 scripts, 0 failed; round 17: 70 scripts, 0 failed (adds `upgrades.gd`, `upgrade_overlay.gd`, `ui_modal.gd`, `neighborhood.gd`, `santa_boss.gd`, `santa_model.gd`, `coop_enemy_view.gd`, `death_replay_overlay.gd`, `victory_cinematic.gd`; also loads all entity, map, menu, viewer, options and tools scripts) |
| Round 24 (Godot 4.8, headless) | Compile check: 91 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=1997 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`; `_test_round24` checks compact UI scale wiring and rectangles, seeded 3-floor mall cells, sliding doors and vertical connectors, two save houses per seed, healing above 5 hearts, landing on cars, rival money drops and the mall shop, physics props and the Do U Lift trash can / box shields. WebRTC match test: host 177, client 152, late 5 checks, 0 failed, `MP TEST PASSED`. Windowed visual UI and mall tour: not run. |
| Round 24 fixes (Godot 4.8, headless) | Compile check: 96 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2067 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`. New checks cover full-cell street tiles, full-cell district/mall-lot paving and full-cell mall room floors (no inset preview squares or gate trenches), sloped `StairRampCollision` / `EscalatorRampCollision` colliders, top landing colliders closing the floor seam past the boundary, a kid walking up the stairs with real movement input (max 0.043 m height step per frame), Main's first-load surface provider, the `TwoBoneIK3D` leg IK rig, IK weight 1.0 with 0.004 m foot error on raised ground, fade-out on flat ground, off while jumping, and weight 0.97 during the stair walk. WebRTC match test: host 177, client 152, late 5 checks, 0 failed, `MP TEST PASSED`. Not viewed in a window. |
| Round 25 (Godot 4.8, headless) | Compile check: 98 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2091 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`. New checks cover the `.gitignore` `.agents/` rule, the WebGL-safe street and parking lot shaders (no screen/depth textures, no reversed `smoothstep`), all 42 street tiles carrying their own centre and road axes (41 road tiles), the 48 x 48 m forecourt using lot-local coordinates instead of BoxMesh UVs, seed 7's off-grid street line (5/5 horizontal tiles at z=-48) and its 6 cars on asphalt, seeded traffic runs (9 runs, 6 cars) in right-hand lanes in both directions, driving, traffic yielding with 0 box-overlap frames in 5 s, a run-over costing one heart with a ragdoll and collision off, recovery with collisions restored, a real timed jump onto a moving car roof without damage, riding a moving roof (3.54 m carried), leg IK on the roof, jumping off safely, and no coplanar overlapping floor tops in a seeded mall (14 floor meshes, 0 overlaps, 33 room-floor visual holes). WebRTC match test: host 177, client 152, late 5 checks, 0 failed, `MP TEST PASSED`. Textures, floor surfaces and cars were not viewed in a window. |
| Round 26 (Godot 4.8, headless) | Compile check: 103 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2145 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`. New checks cover the full 88-cell street grid and 16 crossings, inner-street traffic around the start, traffic `victim_hit` honk signals and rival run-over, optional Santa clues and the `CLUES OPTIONAL` objective, mini-map state colours/precedence, Main's danger/green logic and the red death cell set then cleared in Infinite Dungeon, the global wave counter (including the dungeon increment and `PLOT x/y` HUD line), `DynamicMusic` `AudioStreamInteractive` clips/transitions/switching, all 18 new sounds and their wiring (UI move/confirm/back, coin, gate, door, bell, boss roar, splat, mall ambience), Blender GLB sign meshes with emissive material and `SignGlow` lights, all 24 storefront bay signs plus arcade/winter theme signs, 15 happy/stressed shoppers in a mall placed off the origin with a yaw (waypoint walking direction, snowball hit ragdoll, get up, flee or push; `apply_push` ragdoll with no heart loss), menu motion helpers and Infinite Dungeon (one life, waves, upgrade picks, leaderboard rank/view, restart on a fresh seed). Updated picker, tutorial, story and dungeon checks cover the Tutorial-first picker, Infinite Dungeon replacing solo Arena Survival and the `modes_for_map` lists. WebRTC match test: host 177, client 152, late joiner 5 checks, 0 failed, `MP TEST PASSED`. No display: signs, mini-map, shoppers, menu motion and ragdolls were not viewed in a window. |
| Round 27 (Godot 4.8, headless) | Compile check: 106 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2171 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`. `_test_round27` passes all 18 checks: PhantomCameraHost + Chase/Aim/Shot PhantomCamera3D rig, aim and dialogue punch-in transitions, StoryDirector/tutorial/replay/POTG/victory camera wiring, a seeded mall grid (78 stores, 3 widths, every storefront a Blender facade model: 5.6 m kits, 43 kiosks, 7 wings), doorstep culling stays exterior, floor-1 elevator shaft-only view, the mall mini-map floor plan on all 3 floors (98 rects on floor 0, kinds lobby/stair/elevator/combat/walk/store/upgrade/escalator/boss), mall-local player arrow state, neighborhood restore, Main's mall mini-map wiring, Blender GLB sources for covers/cars/houses/props/scenery and rendered LMMS song lengths (27.7 s / 26.3 s / 30.0 s). Round 24 cutout checks replaced by visibility-culling checks (shell/roof hidden inside, only current floor rendered, stair/escalator visible on both floors, boss floor culls lower floors, exterior-only outside). Standalone suites, all 0 failed: `mall_check` 497 (adds F_store_grid 24, G_culling 22, H_entrance 3, I_minimap 28), `camera_check` 50, `replay_cam_check` 40, `music_check` 52, `minimap_check` 35, `mall_models_check` 50, `town_models_check` 187, `rem_models_check` 26. `maps/` rebuilt with `tools/build_maps.tscn` (4 maps, 0 failed). Not viewed in a window (no display): entrance paving, culling, storefronts, facade/town/prop models, mall mini-map and Phantom Camera shots. WebRTC match test and a visual tour were not run this round. |
| Round 28 (Godot 4.8, headless) | Compile check: 107 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2219 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`. `_test_round28` passes all checks: rebuilt map scenes are clean GLB instances (no `ArrayMesh` overrides or nested `Model` parents), Training Yard is listed only for Tutorial, LMMS songs are long multi-section loops (explore 110.8 s, combat 78.9 s, boss 90.0 s), the mall forecourt walkway sits on the plaza with no road strip on the lot, 32 mall mini-map entrances + arrow polygons, the shopkeeper speech bubble sits on game UI layer 16, dungeon rivals throw snowballs, rival spawns spread across 4 cells, the 208 m street loop moves the kid while all rivals and a coin stay inside the playable grid, a mall-blocked opposite edge wraps to a safe street cell, far-cell cover refresh rebuilds smashed street cover, shop reroll costs $10 then $15 and swaps the stock, the save house opens the XMB save menu with PSP prompts on layer 200, the HUD layer 16 is hidden from previews, saving writes `meta.json` + `data.save` under `user://saves`, Load Save opens the XMB load menu, and loading restores the saved seed, money, wave, KOs and save house (non-dungeon saves are refused/ignored). Updated the round 26 street-grid check so the 3 street cells under the mall lot have no corridor tile while every other street cell still does. Standalone suites, all 0 failed: `mall_check` 509, `xmb_check` 85, `shop_check` 41, `minimap_check` 43, `music_check` 52, `town_models_check` 187. Not viewed in a window (no display): forecourt paving, shopkeeper, mall mini-map arrows, XMB screens, music and save previews. WebRTC match test was not run this round. |
| Round 29 (Godot 4.8, headless) | Compile check: 108 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2254 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`. `camera_check`: 50 checks, 0 failed. `_test_round29` passes all 23 checks: the complete `menuExamples/ATTRIBUTION.md` list including the SCE-PS3 Rodin font by OnlineWebFonts (all present, 10111 chars formatted) and markdown parser, StoryDirector credits-after-ending wiring, face-turning helpers and `_actor_forward` camera framing, CreditsRoll layer/modal/dim fade/auto-scroll/manual scroll/touch drag/Start skip/tap skip/natural end (including a list shorter than the screen), close-up and two-shot camera front-side checks, Santa `face_point` and KidRagdoll knock-out (22 bodies, lying on the floor, standing blocker off). The main-menu credits window checks the complete list; the story test checks witness talk facing, Santa's ragdoll at 0 HP, and the end flow (ending cinematic -> credits roll with dim/modal/auto-scroll/complete list -> Start skip -> CHARITY FUND RECOVERED result screen -> Start restart with a fresh seed). Not viewed in a window: no display, so the credits roll, cutscene framing and ragdoll were checked headlessly only. |
| Round 31 (Godot 4.8, headless) | Compile check: 110 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2359 fails=0`; 0 `SCRIPT ERROR`. `_test_round31` passes all 66 checks: 8-piece modular city kit loads, 42 free block slots filled with rowhouses/shops/apartments/townhouses/parks (308 buildings and 7,578 modular meshes on the test seed, one collider each, all inside free slots and clear of districts), buildings around all four street edges of every non-park block (39/39), day/night window emission and restore, deterministic seed-dependent layout; 28+ sidewalk pedestrians on 5.6-8.0 m sidewalk loops (in `shoppers`, not clamped to mall, walking); 8-12 cars in both directions; `MallElevator` validates with no no-doors warning while plain rooms still require doors; replay `map_seed` in finalize/build_clip and save/load, Santa Hunt replay rebuilds the populated neighborhood at seed 314159, fly camera reaches beyond 200 m, Infinite Dungeon replay falls back to seed 1, Infinite Run replay rebuilds the streamed street from its saved seed; custom seeds for Dungeon/Infinite Run/Santa Hunt, streamed seed override, host-only lobby seed and clients storing the host seed, picker seed row hidden in Tutorial and shown for the three procedural modes with RANDOM/DEFAULT placeholders, Random button filling a non-zero seed, digits-only input and clearing, 13-key seed keyboard, a typed seed 424242 starting Santa Hunt and surviving PLAY AGAIN, and Infinite Run seed 555123 surviving restart. Updated `_test_round29` to set a 1280x720 landscape canvas explicitly before the two-shot framing check (the headless window size follows the saved window config). Not viewed in a window: no display, so the city blocks, pedestrians, traffic and seed UI were checked headlessly only. WebRTC match test was not run this round. |
| Round 32 (Godot 4.8, headless) | Compile check: 110 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=2388 fails=0`; 0 `SCRIPT ERROR`. `_test_round32` passes 29 checks: remote prop state/removal without re-emitting local signals, remote cover damage/destroy without a destroyed loop, remote player worn trashcan/box/empty shield visuals, co-op and versus snapshot/message sync hooks including shield state and physics state, fitted long/short sign font sizes with proportional outlines and full outlined height, a 3-floor mall with 52 shoppers and fitted facade signs, hidden pickup contact triggers and `shop_pickup_taken` kind/id/position, remote pickup removal without double rewards, the HUD card/heart pickup banner and toast clearing, 128 cars on main grid lines in both directions and 143 pedestrians spread 3-5 across 40 block loops. Focused checks: `physics_sync_check` 29/0, `sign_fit_check` 195/0, `street_crowd_check` 20/0, `mall_check` 608/0. No windowed run was made. |
| Round 33 (Godot 4.8, windowed media + headless checks) | Compile check: 110 scripts, 0 failed. `replay_cam_check` 42/0 (adds live look_at_target checks for all 7 replay PhantomCamera3Ds, close-up camera aims at its look anchor with > 0.95 dot after its tween, both victory PhantomCamera3Ds have live look targets). `tools/make_itch_media.sh` exit 0: 16/16 screenshots copied; trailer 63.3 s, 48.8 MB, 13 chapters, H.264 High/AAC stereo 48 kHz 1920x1080 60 fps, loudness -16.1 LUFS / -1.3 dBTP / LRA 12.0 LU; GIF 640x360 15 fps 5.4 s 2.9 MB; cover 1260x1000. Builds refreshed: Windows zip 97,535,850 bytes, Linux zip 90,527,864 bytes, macOS zip 119,559,166 bytes, Web `index.pck` 107,649,812 bytes + `index.zip` 81,618,585 bytes (17 files), Android debug APK 194,881,626 bytes (Godot debug signature verified with `apksigner`), iOS Xcode project + `.pck` 78,993,376 bytes. Inspected screenshots, cover, trailer chapter frames and GIF frames. Trailer audio measured, not listened to. Not run: full acceptance suite, live two-person WebRTC session, exported builds. |
| Round 17 (Godot 4.8, headless) | Compile check: 70 scripts, 0 failed. Acceptance suite: `ACCEPTANCE checks=1517 fails=1`; the only failure is the pre-existing `heart model RigidBody is frozen with physics off`; 0 `SCRIPT ERROR`; the new `_test_round7` checks and the best-of-3 / modifier-card / death-replay / victory-cinematic checks in `_test_single_peer_modes` all pass. WebRTC match test: host 174, client 150, late 5 checks, 0 failed, `MP TEST PASSED` (3 FFA rounds with loser cards and winner waiting panel, 1v1 death replay with skippable respawn, persistent ragdolls, victory cinematic before PotG, return to lobby). Blender 5.3.0 builds: `models/santa.glb` (73 parts, 11,728 quads, 0 warnings) + baked maps, 5 victory clips on Santa and kid. Not run this round: windowed visual tour, windowed screenshots of the new UI, export builds |
| Ragdolls (round 16) | Headless probes: 22 bodies + 21 joints, settles on the floor (min body y 0.046, max joint drift 3 mm, skeleton matches bodies), enemy KO ragdolls 1.46 m and frees by frame 150, player lethal hit ragdolls 2.57 m and `revive()` restores standing, remote downed ragdolls 1.03 m, replay actors keep `Knockout`; emerge KO normalised to unit scale (hips-head 0.61 m); revive keeps the facing yaw; downed player layer and mask 0, layer 2 and mask 1\|4\|16 after revive. Lane ground probe: `StreetWorld` `Ground` layer 1 box 160 x 1 x 20000, ragdoll lands and rests (hips y 0.255). Walk probe (6 runs, after fix): collides every time, deflected 0.43-0.69 m, shoves 0.003-1.45 m (five runs 0.2-1.45 m), y = 0. Rival fade: solid at 1.18 s, layer and mask 0 at 1.38 s (fade 1.0), freed by 1.5 s; a probe walk into a rival body at about 1 s collides. Joint probes: elbow +2.35/-0.12, knee -2.35/+0.10, hip +1.9/-0.9, neck ±0.45 for yaw 0 and 1.1. Windowed captures: collider overlay fit (front, side, 3/4, top), in-flight and settled poses. Acceptance 1370 checks / 1 pre-existing failure (37 ragdoll checks, incl. walking into a fading rival and frame-by-frame fade-off); compile check 61 scripts, 0 failed; MP test 149 + 134 + 5 checks, 0 failed. |
| Kid model asset | Blender 5.3.0 build exit 0: `models/kid.glb` 1,568,820 bytes (7,728 triangles, 3,930 vertices, 25 bones, 8 actions, 6 materials, 3 embedded 512² maps); baked maps `models/kid_textures/kid_{diffuse,normal,roughness}.png` (270,109 / 347,032 / 261,554 bytes); `src/kid.blend` saved and opened in the live Blender window (objects `Kid`, `KidRig`, studio lights and camera; 8 actions). Poses were inspected on Cycles contact sheets and stills (front, three-quarter, side, back, face; Run, Jump, Crouch, Aim, Throw, Hit, Knockout) |
| Kid in Godot 4.8 | Windowed Forward+ probe rendered on this computer's RTX 5070 Ti: three recoloured kids (player palette 0, rivals palette 2 and 3 with their own skin tones), Aim pose, Run and Throw one-shot; caught screenshots look right (palette coats, hats and scarves, baked fur normal map on trim and hem, faces, mittens, shadow). Headless runtime probe: 6 surfaces with material overrides, 25 bones, 8 clips, 16 blend-tree nodes, blend params read back, held snowball at the hand in Idle (0.49, 0.51, -0.02), in Aim by the ear (0.47, 1.23, 0.39) and forward in Throw (0.08, 0.51, -0.87). The same probe with `--rendering-method gl_compatibility` (OpenGL, the mobile/web renderer) rendered the same three kids; Godot 4.8 printed "Texture streaming is not supported with the Compatibility renderer" and the streamed maps displayed as ordinary textures |
| Visual tour (round 13, Godot 4.8) | Windowed at 1280x720 on this computer's display: 71 `TOUR ok`, 1 `TOUR FAIL` ("lobby mode switches to Team Deathmatch", the multiplayer lobby mode row; unrelated to the round 13 files), 30 PNGs and `tour_highlight_clip.avi` (45 frames, 1,133,706 bytes) saved to `/tmp/snowball_shots13`, no script errors. The new kid is visible in the real game screenshots: the main-menu diorama kids, park top-down gameplay (player and a peeking rival), the street throw with the held snowball in hand, and the over-the-shoulder aim view (hand raised by the ear, yellow aim dots). Round 9 on 4.7.2 had 72 checks, 0 failed |
| Map builder | 4 arena scenes saved (`street`, `park`, `plaza`, `tutorial`), 0 failed (round 8; `tutorial.tscn` is new; `street`, `park` and `plaza` were then restored to their committed versions because the rebuild only changed scenery variants and `unique_id`s, and the committed scenes load fine) |
| Acceptance | **Round 32 (Godot 4.8): 2388 checks, 0 failed** (headless, 0 script errors; round 32 adds `_test_round32` for multiplayer physics sync, contact shop pickups with banners, denser street/mall crowds and fitted facade signs; round 31 adds `_test_round31` for the modular city blocks, sidewalk pedestrians, 12 cars, procedural replay maps with saved map seeds, custom map seeds in the picker/lobby/streamed street, and the elevator warning fix; `_test_round29` sets its 1280x720 canvas explicitly); **Round 28 (Godot 4.8): 2219 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 28 adds `_test_round28` for the mall forecourt corridor tiles, clean map scenes, Tutorial-only Training Yard, long LMMS music, mall mini-map entrance arrows, dungeon rival throws, spread wave spawns, the 208 m loop keeping rivals/coins on the map with mall fallback, far-cell refresh, shop reroll, XMB save menu/prompts, UI layer exclusion, save write + Load Save + XMB load restoring seed/state/house; standalone suites pass: `mall_check` 509, `xmb_check` 85, `shop_check` 41, `minimap_check` 43, `music_check` 52, `town_models_check` 187); **Round 27 (Godot 4.8): 2171 checks, 1 failed** (round 27 replaces the old cutout checks with visibility-culling checks and adds `_test_round27`; the standalone suites pass: `mall_check` 497, `camera_check` 50, `replay_cam_check` 40, `music_check` 52, `minimap_check` 35, `mall_models_check` 50, `town_models_check` 187, `rem_models_check` 26); Round 26 (Godot 4.8): 2145 checks, 1 failed (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 26 adds `_test_round26` for the full street grid, inner traffic, honks, optional clues, mini-map, global wave, dynamic music and new sounds, Blender signs, mall shoppers and menu motion, plus Infinite Dungeon one-life waves/leaderboard in `_test_infinite_dungeon`). **Round 25 (Godot 4.8): 2091 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 25 adds `_test_round25` for the `.agents/` ignore rule, the WebGL-safe per-tile street shader (including seed 7's off-grid street line) and lot-local-coordinate parking lot shader, seeded street traffic in right-hand lanes in both directions that yields at crossings without box overlaps, a car running a kid over (one heart, ragdoll, collision off, recovery), a timed jump onto a moving car roof and riding it, and no coplanar overlapping mall floor tops). **Round 24 (Godot 4.8): 2067 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 24 adds `_test_round24` for compact UI scaling, the seeded three-floor Snowball Mall with wave-unlocked sliding doors and stairs/escalator/elevator, two save houses per run, healing past 5 hearts, jumping onto cars and cover, rival money drops, the floor-1 upgrade-card shop, knock-over physics props and the Do U Lift trash can/box shields, plus full-cell street, district, mall-lot and mall room floors, sloped stair/escalator ramp and landing colliders, a kid walking up the stairs with movement input, and `TwoBoneIK3D` leg IK blending on stairs, raised ground, flat ground and jumps). **Round 23 (Godot 4.8): 1897 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 23 adds PLAY AGAIN and MAIN MENU buttons to every result screen (game over, arena game over, tutorial complete, story ending, solo Santa Hunt win, multiplayer result) with D-pad / A focus, adds the MP Play Again return-to-lobby RPC and MAIN MENU leaving to the main menu, and adds checks for button size/layout, focus, request signals, focus restore after recaps and the pause menu, and real solo button restarts / menu return, plus local multiplayer PLAY AGAIN reloading the match; WebRTC match test `MP TEST PASSED` host 177 / client 152 / late 5 checks, 0 failed, with the client PLAY AGAIN request returning both peers to the lobby). **Round 22 (Godot 4.8): 1876 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 22 moves all live player HUD to a compact bottom strip and adds checks that the status panel, map chip, homing panel, sound hint, cover badge and tutorial panel sit in the bottom half with compact sizes, long mode text wraps clear of the map chip, the mobile joystick stays above the strip, the help panel clears the sound hint, and game-over, result and scoreboard panels stay on screen). **Round 21 (Godot 4.8): 1868 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 21 adds checks for multi-wave plots, keys per wave and labels, plot twists, second_wind/quick_dash cards, smooth blend easing, district signs/banners/medallions, house occluders, visibility ranges and light distance fade, and rewrites the co-op and story runs to clear full plots). **Round 19 (Godot 4.8): 1821 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 19 adds checks for the gated neighborhood districts/gates/mall, giant keys, branching hideout distribution, Mall Cops rig/guard/red light, Blender props/clips/textures, solo and story cutscenes, save house smoke/door light/bed respawn with upgrades kept, day/night sky and night lights, red/green/warm light colours, clamp + horizontal scroll map picker, Santa inside the mall, closed gate blocker span, and Santa waiting inside the doors; WebRTC match test `MP TEST PASSED` host 174 / client 150 / late 5 checks, 0 failed). **Round 18 (Godot 4.8): 1688 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check; round 18 adds checks for input icons and tokens, Dialogue Manager balloons, Options tab Select, replay fly look/speed, solo Santa Hunt knockout without a death recap, StoryNpc bubble restore, Story Mode, Coach Frost's bubble and the physical D-pad default bindings). **Round 13 (Godot 4.8): 1327 checks, 1 failed** (headless, 0 script errors; the only failure is the pre-existing "heart model RigidBody is frozen with physics off" check, which already failed on 4.8 before round 13; 41 new checks: kid.glb exists and loads; baked diffuse, normal and roughness maps exist and import as `StreamedTexture2D`; 25-bone skeleton; all 8 actions; 6 colour materials with embedded baked maps; streaming enabled with the 128 MB budget; occlusion culling on; mobile renderer `gl_compatibility`; houses carry a `BoxOccluder3D`; streamed segments set visibility range 95 m with `FADE_SELF`; `PlayerPawn` builds the rigged `KidModel`; the `AnimationTree` blend tree is active with the 7 blend and one-shot nodes; `drive_anim` sets the Locomotion, Ground and Aim blends; `set_knockout` and `reset_anim`; the coat is a plain palette colour material; palette materials use the streamed normal and roughness maps; trim keeps the baked (streamed) diffuse plus normal and roughness; every surface gets a runtime material; `apply_palette` and `apply_team`; a rival uses the same rig, its own palette coat and skin tone material, the shared mesh resource and a different coat material. The arcing-throw-over-cover check now uses a 0.10 aim pitch because the Aim pose raises the throwing hand to about 1.23 m). **Round 12 (Godot 4.7.2): 1286 checks, 0 failed** (headless, 0 script errors; round 12 added 22 checks for the custom Web loading shell: `html/shell.html` exists and is a full page; the Web preset in `export_presets.cfg` uses it; the shell keeps the five Godot placeholders, the `$GODOT_URL` script tag, the game canvas, `new Engine(GODOT_CONFIG)`, `engine.startGame()`, `getMissingFeatures()` and `installServiceWorker()`; the loading overlay has the progress bar, notice, title and subtitle; the 2D scene canvas draws `drawScene`, `drawKid`, `drawSnowball` and the `BALLS` list; the frame loop uses `requestAnimationFrame` and `prefers-reduced-motion`; `onProgress` drives the bar; the overlay fades and is removed after start; errors show the notice; and the shell has no external URLs. The pause test follows the committed `project.godot` Start action (Escape): the old "Escape alone does not open the pause menu" check is replaced by "Escape opens the pause menu (Start includes Escape)" and "Escape closes the pause menu again" (+1 net check). Round 11 added 25 checks for the Tutorial training dummy: THROW places it in `training_dummies` with no rival kids and a solid `DummyBody` on layer 4; a real normal snowball hits it (no KO, no score); the dummy is still in the yard 1.2 s after the hit and the director still points at it; `take_hit(999999, ...)` adds the damage and never knocks it out; HOMING moves the same dummy 8 m ahead, the homing snowball locks onto it and hits it while it stays standing; LOB completes with the dummy still in the yard and the result hides the FINAL SCORE row; after Start the old dummy is cleared and a second full throwing run with a fresh dummy completes at LOB), plus 22 checks for keyboard A / B in menus: keyboard A (X) opens the map picker from Play Solo without leaving `ui_accept` held; keyboard A (K) confirms Next Mode in the picker; keyboard B (J) cancels the picker and restores focus to Play Solo; keyboard A (K) opens the Options window and keyboard B (Z) closes it; keyboard B (Z) cancels the exit confirmation; X and Z still type in the focused multiplayer name field and keep focus; keyboard K types the focused on-screen keyboard key (A) and keyboard Z closes the keyboard and returns focus to the Type button. Round 10 ran it with the subtitle check expecting "Malicious Compliance Covered in Snow", after the restore from the rebase stash, with the user's exported `example_arena.pck` in the real mods folder; the tutorial test starts through the real picker (Play Solo at 1280x720, Next Mode twice, the strip scrolls the Training Yard card fully into view, the card press starts Main on map `tutorial` in mode `tutorial`; net +8 checks for the picker scroll fix). Round 9 added 21 checks: debug shapes visible in the stored map scene and in each entity scene before `_ready()`, hidden once each entity runs, hidden in running TDM, KOTH and CTF matches (team pads, hill ring/rim/label, flag cloth/pole/label), Blue team spawn label and colour, Blue flag label and "(TAKEN)" text, and a radius-6 hill scaling both Ring and Rim; the CTF cloth assertions now check `flag.carried`. A run after the `@tool` rewrite caught `ent/hill.gd` not hiding its markers at runtime (2 failures); fixed and re-run |
| itch.io media | Round 33 rebuild from the finished game (see the Round 33 test row): 16 screenshots at 1920x1080, `trailer.mp4` (H.264 High 1920x1080 60 fps `yuv420p` limited BT.709 + AAC LC 48 kHz stereo, 63.3 s, 48.8 MB, 13 chapters, -16.1 LUFS integrated, true peak -1.3 dBTP, LRA 12.0 LU), `gameplay.gif` (640x360, 15 fps, 5.4 s, 2.9 MB, Festival Plaza), `cover.png` (1260x1000, 531,097 bytes); `ITCH MEDIA done fails=0` for the shots and the trailer run. Round 10 (older media, superseded): 13 screenshots, trailer 60.7 s / 32.8 MB / 11 chapters / -16.5 LUFS, GIF 5.4 s / 2.3 MB, cover 249,421 bytes |
| macOS export | `godot --headless --path . --export-release "macOS" /tmp/mac_test.zip` exit 0 (round 9, after the export exclusions): 70,198,114-byte zip holding `Snowball Street.app` (universal binary, ad-hoc `_CodeSignature`), `Snowball Street.pck` 11,137,960 bytes, `icon.icns` and the universal `libwebrtc_native` framework; no `res://itch/` or `res://build/` files in the pack. Export works from Linux with the installed 4.7.2 templates; the build was not run on a Mac and is not uploaded |
| Web export | `godot --headless --path . --export-release "Web" /tmp/sb-web/index.html` exit 0 (round 12): 16 files in the output folder; `index.html` (34,361 bytes) is the custom `html/shell.html` with the title, all placeholders and the head filled in (0 leftover `$GODOT_` placeholders; icon, apple-touch icon and manifest links injected); `index.pck` 11,151,588 bytes, `index.js` 2,958,897 bytes, `index.wasm` 1,601,069 bytes, `index.side.wasm` 43,275,872 bytes; the only export warning is the known missing `webrtc_native` wasm32 GDExtension library. The build was served with COOP/COEP headers and loaded in Chromium on this computer: `crossOriginIsolated == true`, the loading overlay was removed after start and the main menu rendered (the console only showed the known web `webrtc_native` GDExtension load errors). The loading overlay was also rendered from the exported HTML with a stub engine and inspected on screenshots at 1280x720, 1920x1080, 740x360 and 390x844: indeterminate bar, 42% bar, error notice, kid run cycle and snowball passes with trails |
| WebRTC match test | Round 26 (Godot 4.8, `bash tests/run_mp_test.sh`): host 177, client 152, late joiner 5 checks (334 total), 0 failed, `MP TEST PASSED`. Round 25 (Godot 4.8, `bash tests/run_mp_test.sh`): host 177, client 152, late joiner 5 checks (334 total), 0 failed, `MP TEST PASSED`. Round 24 (Godot 4.8, `bash tests/run_mp_test.sh`): host 177, client 152, late joiner 5 checks (334 total), 0 failed, `MP TEST PASSED`. Round 23 (Godot 4.8, `bash tests/run_mp_test.sh`): host 177, client 152, late joiner 5 checks (334 total), 0 failed, `MP TEST PASSED` (result overlay offers PLAY AGAIN and MAIN MENU buttons with the 20 s lobby countdown; client PLAY AGAIN asks the host and both return to the lobby). Round 13 (Godot 4.8, `bash tests/run_mp_test.sh`): host 149, client 134, late joiner 5 checks (288 total), 0 failed, `MP TEST PASSED` (remote kids are the rigged `PlayerPawn` with per-peer palette colours; the remote colour check reads `KidModel.surface_material`). Round 6 (4.7.2): host 149, client 134, late joiner 5 checks (288 total), 0 failed (replays, Play of the Game, lobby return, same-id mod mismatch rejection, host mod map transfer with fingerprint check, second round on the mod map) |
| Visual tour | 72 checks, 0 failed (round 9, run with gamescope at 1280x720 and a throwaway user folder), 30 PNGs at 1280x720 + `tour_highlight_clip.avi` (640x360, 30 fps, 45 frames, 1,098,282 bytes, MJPEG). Round 8 changed the solo game over block: it now expects no Play of the Game overlay, no replay recorder/data/saved replay, and saves `29_solo_game_over_result.png` instead of `solo_game_over_replay_saved.png` |
| 1080p60 render probe | Windowed 0.5 s clip from the tour replay: 30 frames, 1920x1080, 60 fps, 3,307,732 bytes; `ffprobe` / `ffmpeg` exit 0 |
| Android / low-end targets (round 13) | Not run: no Godot 4.8 export templates are installed (only 4.6.1 and 4.7.2), `export_presets.cfg` has no Android preset and no emulator AVD exists, so no Android build was exported or run in an emulator. No Raspberry Pi 400 or Chromebook was available, so frame rate and memory were not measured |
| UI screenshots | Round 10 inspected the rebuilt `01_main_menu.png`, the trailer title and end cards and `cover.png`: all show "Malicious Compliance Covered in Snow" inside the frame (the subtitle check passed in the acceptance run too). Round 8 inspected the rebuilt `itch/screenshots/05_tutorial.png` and the trailer's tutorial chapter (the step panel overlapped the map chip and status panel; fixed in `GameHUD.set_tutorial_step()` and rebuilt), the rebuilt trailer chapters on a contact sheet, and the tour's `29_solo_game_over_result.png` (GAME OVER, PRESS START TO PLAY AGAIN, no replay or recap note). Round 9 re-inspected the new capture set: the media driver's arena, Play of the Game and replay viewer shots show no spawn pads, flags, hill ring or entity labels. Round 6 inspected 31 tour PNGs: it added main menu (7 buttons), Replays menu (unselected, selected), replay viewer (Player, playing a highlight, Fly camera), mobile touch controls over park gameplay, solo game over with "Replay saved", and the Play of the Game overlay. First inspection found the Replays footer cut off at 720 px, the replay viewer subtitle/hint overlapping the top bar, and the mobile B button under the homing gauge; all three were fixed (plus the viewer subtitle now shows the full map/mode line) and the tour was run again with 71 checks, 0 failed. Round 12 inspected the custom Web loading shell rendered from the exported HTML at 1280x720, 1920x1080, 740x360 and 390x844 (stub engine, frozen animation times): title and subtitle, scene card, the snowball-tipped progress bar at 42% and in its sliding indeterminate state, and the error notice all fit; the first pass showed the snowballs were small against the white houses, so they were made larger with speed lines and bigger trail puffs and inspected again. The real Web build was loaded in Chromium through the shell to the main menu, and the live loading animation was viewed in the browser |

Saved settings (options, username, last map) live in
`~/.local/share/snowball_street/player_config.cfg`. The user mods folder is
`~/.local/share/snowball_street/mods` (on Windows
`%APPDATA%\snowball_street\mods`, on macOS
`~/Library/Application Support/snowball_street/mods`; the Mods menu has an
Open Mods Folder button).
The replays folder is `~/.local/share/snowball_street/replays` (user://replays;
on Windows `%APPDATA%\snowball_street\replays`, on macOS
`~/Library/Application Support/snowball_street/replays`, on the web the
browser's IndexedDB storage). Replays older than 30 days are deleted when the main menu
starts and when the Replays menu opens. Rendered highlight clips go to `~/.local/share/snowball_street/highlights`
by default; Save Replay / Save Replay Copy writes a copy wherever the player
chooses (downloaded on the web), and that copy never expires.

The acceptance test and the match test put the username and last map back when
they finish. Tests never touch the real user folders: the acceptance test uses
a temporary mods folder through `GameMaps.user_mods_dir_override`. The `Game`
autoload already scans the real user mods folder when it starts (before the
test can set the override, so a user `.pck` gets mounted for that process),
so the test cleans the temp folder, scans again and checks that the run
ignores the real folder; `_scan_project_mods()` also lists the project mods
folder on disk so a mounted `.pck` cannot hide the loose project mods. It also
uses
temporary replays/highlights folders through `ReplayStore.dir_override` and
`ReplayStore.highlights_dir_override`; it creates temporary mod folders
(`mods/zz_selftest*`) in the project and removes them again at the end of the
run. The match test runs the two processes with its own temp mods, replays and
highlights folders passed on the command line. The visual tour keeps its
sample replay inside its shot folder (`<out_dir>/tour_replays`). The tests also
set the window to 1280x720 for the UI bounds checks. The visual tour does not
restore saved settings: it leaves the last map it played in the saved settings.

Round 5 audit: one independent audit ran after the second commit. It found
three real problems in the mods code and a few wrong statements in the docs;
all were fixed and the checks were run again before the repo was pushed:
- Export could overwrite a received `.pck`: `can_export` only checked that a
  project folder with the same name existed, so a user pack named like the
  example mod showed Export enabled, and exporting replaced the user's pack
  with the project copy. Fixed: `export_block_reason` / `can_export` only
  allow project mods, user folder mods and packs this session exported itself;
  an existing `.pck` that this session did not write is never overwritten (the
  export returns an error and the Mods menu disables the button and shows the
  reason). Acceptance checks cover the blocked export and the untouched file.
- A project folder with a space in its name (for example `My Map`) came back
  after export as a second mod `mod_my_map`, because the pack uses the
  underscore id `my_map`. Fixed with `GameMaps.canonical_mod_id`: folder names
  are lower-cased with spaces turned into underscores for the dedupe key and
  the mod id, so `My Map` and `my_map.pck` are one mod. Checked with a probe
  export of a spaced folder (one id before and after export, re-export works).
- Docs said the Windows mods folder was `%APPDATA%\Godot\app_userdata\...`; it
  is `%APPDATA%\snowball_street\mods`. Also fixed: `ModHelp.txt` and
  `MOD_HELP_TEXT` said "camera menu" instead of "Mods menu"; the lobby count
  text and the aim-dots wording; the `map.gd` key names (`MapDescription`,
  `MapPreview`); and a note that a `.pck` removed while the game runs needs a
  restart because Godot cannot unload a pack.
- The audit also named the dead top-down aim path, which was removed (see
  above). The Mods menu no longer keeps a stale Export tooltip.
Not changed: the audit noted that `scripts/main.gd` and `scripts/game_maps.gd`
are large single files and suggested splitting them into smaller rule and mod
store objects. That refactor was not done; it is listed here as a known
maintainability cost.

Round 6 audit: independent audits ran after the round 6 code commit. The
first found the issues listed under "How it was checked" above (AVI container
sizes, yaw wrapping, Play Clip stop, keyboard focus in the multiplayer
fields, dialog back handling, Play of the Game sender, replay purge at
launch) and all were fixed. The second audit confirmed those fixes and named
the remaining gaps below, which were also fixed before the follow-up commit:
- The Replays menu Save Replay Copy dialog could not be closed with controller
  B or Esc: `_unhandled_input` returned while the dialog was open and the
  dialog had no handler of its own, so a controller player was stuck in it.
  Fixed with a shared `DialogBack` helper (`scripts/menus/dialog_back.gd`)
  that listens for pad B and Esc on an embedded FileDialog window and calls
  the screen's close function. The replay viewer and the Replays menu both
  use it; the screen stays open and `MenuInput` is re-enabled when the dialog
  closes. Acceptance checks open the Replays menu dialog, close it with pad B
  and again with Esc, and check that the menu stays open, navigation resumes
  and focus returns to the Save button.
- A client with a mod that had the same id as the host's mod map (for example
  a different version of `example_arena.pck`, or a local user folder copy)
  was accepted without a check and silently loaded its own files, which could
  desync the round. Fixed: `GameMaps.mod_content_fingerprint(id)` returns a
  SHA-256 over the sorted file names and bytes of the mod folder (works for
  project, user folder and mounted `.pck` mods). The host sends it as the new
  `client_mod_begin(..., total_bytes, pack_hash)` argument and fails the
  start if the fingerprint cannot be read; a client that already has the mod
  compares its own fingerprint and answers `client_mod_ready(false, ...)`
  with a "different version ... update or remove your local copy and
  restart" message on a mismatch; after installing a received `.pck` the
  client checks the installed mod again against the host's fingerprint and
  removes a pack that does not match. Acceptance checks cover equal
  fingerprints for a copied mod folder, a different fingerprint after an
  edit, a mount round-trip through `export_mod_pck`, cleanup, and the
  mismatch check used by `client_mod_begin`; the match test covers the
  transfer path, where the exported `.pck` mounted on the client matches the
  host's folder, and a real same-id mismatch between the two processes (the
  client refuses its own copy, the host start fails with the "different
  version" message, and both stay in the lobby).
- `ReplayStore.load_replay_from_bytes` was only used by a test and was not
  wired to any player action; it was removed with its acceptance check and
  doc entry. Also cleaned up: the duplicate LineEdit wiring in
  `MultiplayerMenu` is one `_wire_line_edit(edit, opener)` helper, the viewer
  and the Replays menu share `DialogBack` instead of two dialog input
  handlers (their `_unhandled_input` no longer repeats the dialog close), and
  the `AviWriter` comment no longer claims the clips were tried in every
  video player (they were checked with `ffprobe` / `ffmpeg`).
Not changed: the audit again noted the large single files
(`scripts/main.gd` 2271 lines, `scripts/replay/replay_viewer.gd` 1132,
`scripts/game_maps.gd` 984, `scripts/net/network_manager.gd` 971,
`scripts/menus/multiplayer_menu.gd` 913). They were not split into smaller
objects in this round; that is a known maintainability cost.

The acceptance suite and the match test use the public tracker
(`wss://tracker.androodev.com`) and the TURN API
(`https://api.androodev.com/turn_complete`), so they need a working internet
connection.

## 25. Where the parts came from

| Part | Source | License / note |
| :--- | :--- | :--- |
| Engine | Godot 4.7.2-stable, upgraded by the user to Godot 4.8-stable (round 13 ran on 4.8) | MIT. |
| Kid character `models/kid.glb`, `models/kid_textures/`, `src/` (Blender source) | Generated for this project in this chat (round 13; rebuilt in rounds 14-15; five victory clips added in round 17) with Blender 5.3.0 Python scripts | Mid-poly kid, skeleton, 8 gameplay actions + 5 victory actions and baked diffuse, normal and roughness maps made from scratch; no external assets. `src/` is git-ignored. |
| Mall Santa `models/santa.glb`, `models/santa_textures/` (Blender source `src/santa_parts.py`, `src/build_santa.py`) | Generated for this project in this chat (round 17) with the same Blender Python part/bake pipeline as the kid | 73 clean quad parts, 11,728 quads, skeleton, 13 actions and baked diffuse, normal and roughness maps; no external assets. `src/` is git-ignored. |
| Idea, HTML prototype, Godot build prompt | Meta's Muse AI, from my two prompts (section 1 and 2) | The HTML prototype is not in this folder. |
| Menus, options windows, opening scene, theme, credits | Maaack's Godot Menus Template 1.8.1 (`addons/maaacks_menus_template`, copies in `menuExamples/`) | MIT. See `addons/maaacks_menus_template/ATTRIBUTION.md` and `menuExamples/ATTRIBUTION.md`. |
| Input prompt images | Kenney Input Prompts (`menuExamples/assets/kenney_input-prompts/`) | CC0. |
| Dialogue system | Dialogue Manager 4.3.0 by Nathan Hoad (`addons/dialogue_manager/`) | MIT. |
| Area and mall dungeon generation | SimpleDungeons by majikayogames (`addons/SimpleDungeons/`, `https://github.com/majikayogames/SimpleDungeons`) | CC0. Sample assets removed; project room prefabs live in `scripts/dungeon_rooms/` and `scenes/dungeon_rooms/`. |
| Godot logo | Andrea Calabró, godotengine.org press kit | CC BY 4.0. |
| `godot-webrtc-logo.png` | WebRTC logo with the Godot robot; used only in the opening intro | — |
| Game icon `icon.svg` | Meta Muse.ai | Listed in `menuExamples/ATTRIBUTION.md` as "Game Icon by Meta Muse.ai". |
| Example mod preview picture `mods/example_arena/preview.png` | AI-generated picture (Freebuff image tool), cropped to 960x518 | Sample preview image for the example mod. |
| Health heart 3D model: `ent/Heart.blend`, `ent/Heart.blend1`, `ent/Heart.glb`, `ent/heart.gd`, `ent/heart.tscn` | Made by hand by F1dg3t (https://linktr.ee/F1dg3t) in Blender | The only human-made 3D model in the project. Other 3D content is built from code or generated (the round 13 kid is generated in Blender by the Python scripts in `src/`). Listed in `menuExamples/ATTRIBUTION.md`. |
| `mods/ModHelp.txt` (mod map format notes), `README.txt`, `LICENSE`, `menuExamples/ATTRIBUTION.md`, the two prompts kept in sections 1 and 2, and the request messages | Written by the user (programming listed as "F1dg3t with Freebuff") | Kept in this document and the repo as project history. |
| WebRTC multiplayer setup | AndrooDev, "Godot Multiplayer Friendslop Co-Op Tutorial Series" (YouTube playlist linked in section 6) | The tutorial project and Part 3 fork were used as a reference for the setup. |
| Mobile touch control device check and layout reference | F1dg3t's GunSword project, `https://github.com/F1dg3tXD/GunSword` (`UI/mobile_controls.gd`) | Written by the same author (F1dg3t). Used as the reference for the `OS.has_feature("mobile") or web_ios or web_android` device check and the on-screen joystick/button layout; Snowball Street's `scripts/mobile_controls.gd` is a new code-drawn implementation with no copied assets. |
| WebRTC session addon | Tube (`godot-tube/tube`, `addons/tube`) | MIT. See `addons/tube/LICENCE.md`. |
| WebRTC native library | webrtc_native GDExtension (`addons/webrtc_native`) | Its own licenses are in `addons/webrtc_native/` (libdatachannel, libjuice, libsrtp, mbedtls, plog, usrsctp). |
| Editor bridge for the AI agent | Godot Editor MCP addon 2026.12.11 (`addons/godot_mcp`) | Development tool, not used by the game at runtime. |
| Web loading shell `html/shell.html` | Built for this project in this chat (round 12) | Hand-written HTML, CSS and canvas JavaScript; no images, fonts or libraries. The Godot placeholders and the engine boot logic follow the default Godot 4.7.2 web shell (`godot.html` from the export templates). |
| Phantom Camera | Marcus Skov (`addons/phantom_camera` 0.12.1.1) | MIT. Chase/aim/shot PhantomCamera3D rigs, replays and Play of the Game. |
| Clean Copy Examples, Plugin Updater | Marek Belski (`addons/clean_copy_examples`, `addons/plugin_updater`) | MIT. Editor tools used while building the menus. |
| Godot XMB | F1dg3t (`addons/godot_xmb`) | MIT. PSP-style save/load interface for Infinite Dungeon saves. |
| Music and 3D tools | LMMS, ffmpeg, Blender 5.3.0 | Music rendered from `src/lmms_music/` with LMMS and trimmed with ffmpeg; all models built in Blender with `src/` Python scripts. |
| Everything else | Built for this project in this chat (programming by F1dg3t with Freebuff) | Scripts, maps, HUD, models, sounds, tests, tools, the example mod and its preview handling, the round 6 replay/PotG/viewer/highlight/controller/touch systems (including the MJPEG AVI writer; no ffmpeg or external video tool), the round 12 Web loading shell and the round 13 kid generator, Godot blend tree and low-end rendering work, and the round 29 credits roll and Santa ragdoll. |

**Human-made content, stated plainly**

My only goal was to avoid providing anything human-made: I wanted the whole
game built by AI. I could not do that. The hand-made heart model in `ent/`
(`Heart.blend`, `Heart.blend1`, `Heart.glb`, `heart.gd`, `heart.tscn`) is the
one 3D model I made myself, and it is in the game as the health pickup (heart
model by F1dg3t, https://linktr.ee/F1dg3t). The project also holds assets I
added from other people or AI tools (table above: the game icon by Meta
Muse.ai, the example mod preview picture from an AI image tool, the Maaack
menus template, Kenney input prompts, logos and libraries) and text I wrote
(`mods/ModHelp.txt`, `README.txt`, `LICENSE`, `menuExamples/ATTRIBUTION.md`,
the two prompts and the request messages). Programming is listed as F1dg3t
with Freebuff. All other content was generated by the AI in this chat.
