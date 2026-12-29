# Snowball Street — How the Game Was Made

Snowball Street is a top-down 3D snowball survival game made in Godot 4.7.2.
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
16. How the game works today.
17. How to run and test it.
18. Where the parts came from.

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

The final results table is in section 17.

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
assets I added (section 18) and text I wrote: `mods/ModHelp.txt`, the two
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

`scripts/game_modes.gd` holds the six modes:

| Mode | Where | How it plays | Target |
| :--- | :--- | :--- | :--- |
| `infinite` | Solo | Endless streamed street on a built-in map. Score = distance + 100 per KO. | Survive as long as possible. |
| `arena` | Solo | Arena scene. Rival kids come from the map's spawn entities or a free ring around the kid and can throw from any side within 26 m. Wave n has min(12, 3 + 2n) rival kids; the next wave starts only after all of them are gone (round 5). Score = 100 per KO + seconds alive. | Survive as long as possible. Game over at 0 hearts. |
| `ffa` | Multiplayer | Free for all: every kid for themselves. | First to 10 KOs. |
| `tdm` | Multiplayer | Red team vs Blue team. | First team to 20 KOs. |
| `koth` | Multiplayer | King of the Hill: stand inside the hill zone while no other player is inside to score 1 point per second. | First to 20 s on the hill. |
| `ctf` | Multiplayer | Capture the Flag: step into the enemy flag base to take the flag, carry it to your own flag base while your own flag is home. A downed carrier drops the flag. | First team to 3 captures. |

- Solo offers `infinite` and `arena`; multiplayer offers `ffa`, `tdm`, `koth`
  and `ctf`.
- Teams in TDM and CTF come from the sorted list of peer IDs: index 0, 2, 4 are
  Red, index 1, 3, 5 are Blue (`GameModes.team_for_index`). The Red kid keeps
  the default red coat; the Blue kid's coat, sleeves and trim are repainted
  blue (`Player.apply_team_color`). The lobby roster shows `TEAM RED` /
  `TEAM BLUE` tags.
- When a target is reached, `Main._finish_match` sets `match_over`, stops the
  kid, and shows a result overlay: `YOU WIN!`, `<NAME> WINS`, `RED TEAM WINS!`
  or `BLUE TEAM WINS!`, with a detail line (for example `VICTORY  •  3 — 0
  captures`, `DEFEAT`, or `First to 10 knockouts`). The title is sunny yellow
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
  table in section 17.
- `tests/visual_tour.gd` (windowed): see the table in section 17.
- One independent audit of this round ran after the second commit; its
  findings and fixes are listed in section 17.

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
  snowball cam) and **Fly** (free camera). In Fly, left stick or WASD moves,
  right stick or right-drag mouse looks, E/Q or LB/RB go down/up, the mouse
  wheel changes fly speed, and the fly camera can leave the map area.
- Spectating: prev/next player buttons cycle through every recorded player
  (LB/RB on a pad, Tab/F on the keyboard); the playback follows that player
  and switches the camera to their kid.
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
  same share/keep action as described below. Back (or B / Esc) returns to the
  main menu. While the Save Replay file dialog is open, pad B or Esc close
  the dialog (handled on the dialog window itself, `window_input`) and keep
  the viewer open, with the viewer's controller ring re-enabled.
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

- Desktop: Save Replay (viewer) and Save Replay Copy (Replays menu) open a
  save-file dialog (default folder Documents, default name
  `replay_<id>.res`) and call `ReplayStore.copy_replay(src, chosen_path)` to
  write a byte-identical copy outside `user://replays`. That copy is never
  touched by the 30-day cleanup, and it can be shared with other players (they
  put it in their `replays` folder and it shows up in their Replays menu).
  The menu shows the copy path; no delete or expiry applies to the copy.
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
- Save Replay (Copy) dialogs (`DialogBack`, `scripts/menus/dialog_back.gd`):
  the replay viewer and the Replays menu share one helper that catches pad B
  and Esc on the embedded FileDialog window and closes only the dialog, so
  the screen stays open, `MenuInput` is re-enabled and focus returns to the
  Save button. Z and J stay typing keys in the file name field.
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
  second after its fixes (see section 17).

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
  cover in `itch/` (numbers in section 17). The new captures show no spawn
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
  13 screenshots, trailer, GIF and cover (numbers in section 17). The main
  menu screenshot (`01_main_menu.png`), the trailer title and end cards and
  the cover were inspected.
- Copy and docs: `itch/page.md` (short description, description opening and
  the "How it was made" heading; the short description is 116 characters,
  under the 120-character itch.io limit), `itch/README.md`, `README.txt` and
  the file table in section 16 name the new subtitle. The other "99% Slop"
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

## 16. How the game works today

### Controls

| NES control | Keyboard | Gamepad | In the game |
| :--- | :--- | :--- | :--- |
| D-pad | W A S D or Arrow keys | D-pad or left stick | Move in 8 directions. While aiming (solo and multiplayer): steer the over-the-shoulder look (speed ramps up over 0.8 s) and tilt the aim up/down. In strafe mode (A + B): left/right sidesteps the kid and up/down changes the lob's arc distance instead of the camera pitch. Menus: move focus. |
| A | X or K | A (south) | Tap: crouch / stand (crouched next to cover = IN COVER). Double-tap: jump (snowballs pass under). Hold: run. While aiming (B held): hold A = strafe mode, D-pad left/right sidesteps at 4.2 m/s without turning the look, D-pad up/down changes the arc travel distance (where the lob lands, 4 m to 30 m) without tilting the camera. Menus: confirm (X / K and pad A; pad A still confirms after a remap; on mobile/web touch: A button). |
| B | Z or J | B (east) | Tap: throw (leaves the kid's hand). Double-tap: homing snowball (6 s cooldown). Hold: over-the-shoulder aim (left/right looks, up/down tilts), release: aimed throw along the 3D aim, arcs over cover; with A held, a lob to the chosen arc distance. Menus: back / cancel a dialog (Z / J and pad B: map picker, mods, replays, lobby, pause, options, replay viewer, on-screen keyboard). On mobile/web touch: B button. |
| Start | Enter or Esc | Start | In a match: open the pause menu (solo and multiplayer). On a solo GAME OVER (no recap): restart the run. On a multiplayer result: skip the Play of the Game (if it is up), otherwise open the pause menu options. On mobile/web touch: START button (also drawn alone on the result screen). |
| Select | Shift | Back / Select | Solo: mute + help overlay. Multiplayer: scoreboard. On mobile/web touch: SELECT button. |

Menus work with the controller through `MenuInput` focus rings: D-pad or
left stick moves focus, A confirms, B goes back; a focused slider or option
row uses left/right. The keyboard A / B keys (X / K and Z / J) do the same as
pad A / B in every menu, except while a text field is focused. `MenuInput`
consumes the joypad events it handles and synthesizes `ui_accept` when a
remapped `button_a`, or a keyboard A key, is not bound to `ui_accept`.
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

- Three solo modes: **Infinite Run** (endless streamed street on a built-in
  map), **Arena Survival** (finite arena scene from `maps/` or a mod map,
  rival kids come from all sides) and **Tutorial** (the Training Yard map,
  seven guided steps against a training dummy that cannot die). Pick the mode
  and the map in the map picker: Infinite Run -> Arena Survival -> Tutorial.
- 5 hearts. One heart is lost per snowball hit; a hit gives 1.7 s of blinking
  invulnerability and a camera shake (solo only; in multiplayer hits give no
  invulnerability frames).
- Crouching within 1.15 m of live cover gives full protection (IN COVER).
  Jumping lets snowballs pass under. Both avoid damage.
- Cover: snowbanks and snow forts break after several hits. Cars, bins, benches
  and gift stacks are solid.
- Throws leave the kid's hand: normal (tap B, 0.30 s cooldown), aimed (hold B,
  tilt up/down, release; 0.35 s, 18 m/s gravity arc), homing (double-tap B, 6 s
  cooldown, turns toward the nearest target). B alone turns the look only; B +
  A sidesteps while aiming and D-pad up/down changes the lob's arc distance
  (4-30 m, default 14 m); releasing B then lobs the snowball to that spot.
- Rival kids throw gravity lobs from their hands that can arc over cover.
- Health hearts: knocked-out rival kids drop a heart (45% chance, always on the
  third KO in a row without a drop). The heart heals 1 heart when collected
  below 5 hearts, blinks after 12.5 s and expires after 16 s.
- Speeds: walk 6.2 m/s, run 9.5 m/s, crouch 3.3 m/s, aim strafe 4.2 m/s. Jump:
  0.72 s, 2.25 m high.
- Waves are clear-based in both solo modes: a new wave starts only after
  every rival kid of the current wave is gone, then a short break.
- Infinite Run: score = distance + 100 per knocked-out enemy; wave n has
  min(10, 3 + n) rival kids; the next wave starts after a 1.2 s break.
- Arena Survival: score = 100 per KO + seconds alive; wave n has
  min(12, 3 + 2n) rival kids; the next wave starts after a 2.0 s break.
- Game over at 0 hearts shows the result overlay and stops there: solo runs
  record no replay and have no Play of the Game recap (both are multiplayer
  only). Start immediately plays again / restarts. The game remembers the last
  chosen map (in the map picker the solo mode always starts on Infinite Run).
- Tutorial: the Training Yard has no waves and no timer. The HUD shows the
  current step at the top centre: MOVE (walk 2.5 m), JUMP (double-tap A),
  COVER (crouch by the snowbank on the left), THROW (tap B at the training
  dummy), AIM (hold B, release), HOMING SHOT (double-tap B) and LOB (hold B,
  hold A or slide the thumb from B to A, release B). The training dummy is a
  solid snowman-style target on a post with a red bullseye: the kid cannot
  walk through it, it takes any damage (hits flash and wobble it) and it
  never goes down. THROW places it about 5 m ahead; HOMING SHOT moves the
  same dummy about 8 m ahead so the homing snowball has room to chase.
  Finishing shows "TUTORIAL COMPLETE!" with no FINAL SCORE row (the tutorial
  is not scored); Start plays the tutorial again. To reach it: Play Solo ->
  Next Mode twice (MODE: TUTORIAL) -> press the Training Yard card (the only
  enabled card; the strip scrolls to it).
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
- Modes (lobby mode row, host picks): `ffa` (free for all, first to 10 KOs),
  `tdm` (Red vs Blue, first team to 20 KOs), `koth` (stand alone on the hill
  zone, first to 20 s), `ctf` (grab the enemy flag, bring it to your own flag
  base while your own flag is home, first team to 3 captures). Teams come from
  the sorted peer list (index 0, 2, 4, 6 Red; 1, 3, 5, 7 Blue).
- One player creates a session and shares the 5-character ID. Friends join with
  that ID. Everyone needs the same build (same `app_id`).
- The host picks the mode and the map (only maps that can run the mode are
  offered) and starts the match. Late joins are refused.
- Each peer simulates its own kid and sends state at 20 Hz through the host.
  A hit removes one heart; cover, crouching and jumps protect the kid as in
  solo. A hit gives no invulnerability frames in multiplayer: only a respawn
  gives spawn protection (2.6 s, blinking). At 0 hearts the kid is downed and
  comes back at a team spawn (or a free-for-all spawn) after 2.6 s with full
  hearts and spawn protection, and the thrower gets 100 score and one KO. In
  CTF a downed carrier drops the flag.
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
Main Menu  ->  Mods          ->  Mods Menu   ->  Loading screen  ->  Main (solo Arena Survival on the mod map)
Main Menu  ->  Replays        ->  Replays Menu  ->  Watch Replay  ->  Replay Viewer (Back returns to Main Menu)
Main Menu  ->  Multiplayer    ->  Setup (Create / Join session)  ->  Lobby  ->  Loading screen  ->  Main (multiplayer)
Main Menu  ->  Options / Credits  (Maaack windows; Options has the Controller tab)
Main (solo)   ->  Start  ->  Pause Menu  ->  Resume / Restart / Options / Main Menu / Quit Game
Main (multi)  ->  Start  ->  Pause Menu  ->  Resume / Options / Leave Match / Quit Game
Main (solo)   -> 0 hearts / tutorial complete -> result overlay (no replay, no recap) -> Start plays again
Main (multi)  -> target reached -> replay saved + result overlay + Play of the Game recap
Main (multi)  -> after recap: everyone returns to the same Lobby (same session and roster)
On mobile / touch web: joystick + A / B / Select / Start drawn over Main while playing; START only on the result screen
```

The map picker has a solo mode row (Infinite Run -> Arena Survival -> Tutorial) and the
lobby has a multiplayer mode row (FFA, TDM, KOTH, CTF). Cards for maps that
cannot run the chosen mode are disabled. The Mods menu lists the loaded mods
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
| `project.godot` | Project settings: main scene (opening), autoloads `Game` and `Net`, input actions, Maaack theme, enabled plugins. Round 9 enabled `rendering/textures/vram_compression/import_etc2_astc` for the universal macOS export. |
| `.gitignore` | Keeps generated folders out of git, including `build/` (export output) and `/itch/` (the itch.io page copy and generated media, round 9). |
| `export_presets.cfg` | Export presets: Windows Desktop, macOS (Universal, ad-hoc signed), Linux and Web (round 9 added macOS; round 12 points the Web preset's `html/custom_html_shell` at `res://html/shell.html`). |
| `html/shell.html` | Custom HTML shell for the Web export (round 12): loading overlay in the menu style with the title and subtitle, a 2D canvas scene of one kid running down a snowy street while snowballs fly past him, the snowball-tipped progress bar and the error notice. Keeps the Godot placeholders, feature check, service-worker reload and `engine.startGame()` boot logic of the default Godot 4.7.2 shell. |
| `override.cfg` | Remaps `ui_accept`, `ui_cancel`, `ui_page_up`, `ui_page_down` for the NES-style controls. |
| `main.tscn` | Match scene: `Main` (controller), `MainCamera`, `World`, `Actors`, `HUD`. |
| `scenes/menus/main_menu.tscn` | Custom main menu with the live 3D AI-vs-AI battle backdrop and the "Malicious Compliance Covered in Snow" subtitle (the text is set in `scripts/menus/snowball_main_menu.gd`). |
| `scenes/menus/map_picker.tscn` | Solo map picker overlay. |
| `scenes/menus/multiplayer_menu.tscn` | Multiplayer setup + lobby (lobby roster scrolls, 8 players, colour dots). |
| `scenes/menus/mods_menu.tscn`, `scripts/menus/mods_menu.gd` | Mods menu: mod list, preview image, details, Play, Export .pck, Open Mods Folder, Back. |
| `scenes/menus/replays_menu.tscn`, `scripts/menus/replays_menu.gd` (`ReplaysMenu`) | Replays library: saved replays, details, auto-generated highlights, Watch Replay, Save Replay Copy (download on web; its dialog closes with pad B / Esc through `DialogBack`), Delete, Open Replays Folder, 30-day cleanup on open. |
| `scenes/replay_viewer.tscn`, `scripts/replay/replay_viewer.gd` (`ReplayViewer`) | Overwatch-style replay viewer/editor with the Player / Follow / Fly cameras, scrub, highlights, clip marks, render dialog and Save Replay. |
| `scripts/replay/replay_data.gd` (`ReplayData`) | Replay Resource metadata, events, highlights and the `"SSRP"` binary tick payload (20 Hz, input masks). |
| `scripts/replay/replay_recorder.gd` (`ReplayRecorder`), `scripts/replay/replay_store.gd` (`ReplayStore`) | Per-peer match recorder and the `user://replays` store (save, load, list, copy, bytes export, 30-day expiry purge). |
| `scripts/replay/replay_highlights.gd` (`ReplayHighlights`) | Auto-generates the Play of the Game and the other 10-30 s highlight windows. |
| `scripts/replay/replay_playback.gd` (`ReplayPlayback`) | Replay world: map loading, remote kid/enemy pawns, tick sampling for scrubbing, camera modes and fly camera, replayed effects. |
| `scripts/replay/potg_overlay.gd` (`PotgOverlay`) | Full-screen Play of the Game recap over the result screen (SubViewport playback, skip, runs while paused). |
| `scripts/replay/avi_writer.gd` (`AviWriter`), `scripts/replay/highlight_renderer.gd` (`HighlightRenderer`) | MJPEG AVI container writer and the highlight clip renderer (only clips up to 30 s, up to 1080p 60 fps, desktop only). |
| `scripts/menu_input.gd` (`MenuInput`) | Controller focus-ring helper for every menu: D-pad/stick move, A confirm on pad A and keyboard X / K (with synthesized `ui_accept`), B back on pad B and keyboard Z / J, keys left to focused text fields, slider/option left-right, enable/disable. |
| `scripts/controller_layout.gd` (`ControllerLayout`) | Xbox / Nintendo face-button layout: auto-detect Nintendo pads, swap joypad buttons 0/1 (and `ui_accept`), saved in `CustomSettings/GamepadLayout`. |
| `scripts/menus/onscreen_keyboard.gd` (`OnscreenKeyboard`) | Controller-friendly 8-column on-screen keyboard for the multiplayer name and session ID fields. |
| `scripts/menus/dialog_back.gd` (`DialogBack`) | Shared pad B / Esc close handler for the embedded FileDialogs in the replay viewer and the Replays menu. |
| `scripts/mobile_controls.gd` (`MobileControls`) | Code-drawn mobile / touch-web controls (joystick, A, B, Select, Start) shown while playing on a mobile device; slide-to-A between the A and B buttons (hold B, slide onto A, both stay down); START-only result mode on a result screen without a recap. |
| `menuExamples/scenes/menus/options_menu/controller/` | Options "Controller" tab (Auto / Xbox / Nintendo layout, detected pads), added to the options tabs. |
| `scenes/player_pawn.tscn`, `scripts/player_pawn.gd` (`PlayerPawn`) | Reusable kid model scene used by the player and every remote kid; palette and team paint. |
| `scenes/loading_screen.tscn` | Custom loading screen. |
| `menuExamples/scenes/opening/opening.tscn` | Opening logo intro (main scene): F1dg3t logo, Godot logo, WebRTC logo → main menu. |
| `F1dg3t.png` (`.import`) | F1dg3t logo, the first logo in the opening scene (added in round 7). |
| `scripts/main.gd` | Match controller: states, clear-based solo waves, synced player colours, solo and multiplayer flow (including the tutorial mode and its completion screen), pause wiring, multiplayer-only replay recording/finalize, Play of the Game flow, lobby return, mobile controls wiring (playing and result mode). |
| `scripts/tutorial_director.gd` (`TutorialDirector`) | Seven-step tutorial flow (move, jump, cover, throw, aim, homing shot, lob), HUD step prompts, moves the single training dummy for the throw and homing lessons, and the completion signal. |
| `scripts/training_dummy.gd` (`TrainingDummy`) | Tutorial training dummy: a snowman-style target on a post with a red bullseye, no health pool, takes any damage (`hits_taken`, `damage_taken`), flashes and wobbles, never knocked out; in the `training_dummies` group (`TrainingDummy.GROUP`) so snowballs hit it and the homing shot chases it, with a solid `StaticBody3D` (`DummyBody`) on layer 4 so the kid cannot walk through it. |
| `scripts/player.gd`, `scripts/input_state_machine.gd` | Player kid (built from `PlayerPawn`), A + B lob arc and aim distance, palette/team paint, and the tap / double-tap / hold detectors. |
| `scripts/snowball.gd`, `scripts/enemy.gd`, `scripts/cover.gd` | Projectile modes (homing chases rival kids or the tutorial training dummy), enemy AI, cover objects and fitted colliders. |
| `scripts/world.gd` | Endless streamed map lane for solo Infinite Run. |
| `scripts/game_maps.gd` | Built-in map registry, mod loader (`reload_mods`) for project `mods/` and the user mods folder (folders + `.pck` files), `map.gd` parser, preview textures, `.pck` export (`export_mod_pck`), pack bytes for multiplayer (`mod_pack_bytes`), install of received packs (`install_received_pck`), mod content fingerprint for the same-id version check (`mod_content_fingerprint`), `ModHelp.txt` writer, scene analysis (entity counts), `modes_for_map`, `maps_for_mode`, `supports_mode`, web flag. |
| `scripts/game_modes.gd` | The six arena modes (`ALL`) plus the solo-only Tutorial (`KNOWN`; `SOLO_MODES = [infinite, arena, tutorial]`): names, descriptions, targets, required scene features, team helpers, team colors, and the 8 player palettes (`MAX_PLAYERS = 8`). |
| `scripts/map_props.gd` | Map scene props (houses, trees, lamp posts, pond, fence, ...) built from primitives by the map builder. |
| `maps/street.tscn`, `maps/park.tscn`, `maps/plaza.tscn`, `maps/tutorial.tscn` | Built-in arena map scenes (ground, walls, covers, entities, scenery). Training Yard is the tutorial-only yard with one fixed snowbank cover by the lane. |
| `ent/ffa_spawn.tscn`, `ent/team_spawn.tscn`, `ent/flag.tscn`, `ent/hill.tscn` | Area3D key-point entities for maps (`@tool` scripts in `ent/*.gd`). Their pads, rings, flags and labels are editor-only debug shapes that follow the exported team/radius in the editor and are hidden at runtime (round 9). |
| `ent/heart.tscn`, `ent/heart.gd` (`HeartPickup`) | Health heart pickup built on the user's `Heart` model (`ent/Heart.glb`, `Heart.blend`). |
| `mods/ModHelp.txt` | User's mod map format notes. The game writes the same text into the user mods folder. Mod map folders go in `mods/`. |
| `mods/example_arena/` | Example mod "Snow Fort Arena" (`map.gd`, `arena.tscn`, `preview.png`): 5 modes, preview picture. |
| `tools/build_maps.gd` + `.tscn` | Rebuilds the four arena scenes in `maps/` (including `tutorial.tscn`) from the definitions. |
| `scripts/camera_follow.gd` | Follow camera + over-the-shoulder aim view (solo and multiplayer) with the look ramp and the strafe pitch lock. |
| `scripts/hud.gd`, `scripts/heart_bar.gd`, `scripts/homing_gauge.gd` | HUD, hearts, homing cooldown gauge, scoreboard, help, tutorial step panel at the top centre, game over / match over (sized to fit 1280x720); the result note is used by multiplayer results only (solo game over has no replay or recap note); the Tutorial result hides the FINAL SCORE row (`show_match_over(..., show_score = false)`). |
| `scripts/game_audio.gd` | Runtime sound synthesizer (no audio files). |
| `scripts/game_visuals.gd`, `scripts/kid_visual.gd` | Primitive-based models and colors. |
| `scripts/game_session.gd` (autoload `Game`) | Mode, map, username, saved settings, scene changes through the loading screen. |
| `scripts/loading_screen.gd`, `scripts/loading_art.gd` | Loading screen logic and drawn art. |
| `scripts/menu_battle.gd`, `scripts/menus/menu_backdrop.gd` | AI-vs-AI snowball fight behind the menus. |
| `scripts/menus/snowball_main_menu.gd` | Main menu buttons (7: Play Solo, Multiplayer, Mods, Replays, Options, Credits, Exit), controller ring, the "Malicious Compliance Covered in Snow" subtitle and the 3D backdrop hookup; opens the map picker, Mods menu, Replays menu and template windows. |
| `scripts/menus/map_picker.gd` | Solo map picker: solo mode row, map and mod cards (preview image, thin scrollbar, padding), disabled cards. |
| `scripts/menus/menu_style.gd` | Shared code-built menu look (colors, buttons, panels). |
| `scripts/pause_menu.gd` | Pause menu CanvasLayer, controller ring and the options window (with its own MenuInput ring). |
| `scripts/net/network_manager.gd` (autoload `Net`) | WebRTC/Tube sessions, lobby, roster, map, start, TURN switch, host mod `.pck` transfer RPCs with mod fingerprint passing and checks, return-to-lobby, map title/author metadata, web-player mod guard. |
| `scripts/net/tube_context.tres` | Tube settings: app id, character set, tracker, STUN. |
| `scripts/match_sync.gd`, `scripts/remote_player.gd` | Host-relayed match RPCs (state, throws, hits, events, and `broadcast_data` for the Play of the Game choice) and the smoothed remote kid (uses `PlayerPawn`, palette colours, team paint). |
| `addons/` | `maaacks_menus_template`, `clean_copy_examples`, `plugin_updater`, `godot_mcp`, `tube`, `webrtc_native`. |
| `menuExamples/` | Copied Maaack template examples and resources (theme, windows, opening, credits, Kenney input prompts). |
| `tools/setup_project.gd` | Rebuilds the NES InputMap and `main.tscn`; sets the main scene. |
| `tools/compile_check.tscn` / `.gd` | Loads every script (in `scripts/`, `ent/`, `tools/` and `tests/`) and main scene to catch compile errors: 59 scripts in round 11. |
| `tools/itch_media.tscn` / `.gd` | In-engine capture driver for the itch.io media (`--mode=shots` and `--mode=trailer`, `--out` default `user://itch_media_shots`); drives the real menus, the solo arena, the Tutorial, the replay viewer, the online lobby and a one-player FFA match for the replay and Play of the Game chapters, and prints `ITCH MEDIA MARK` lines for the trailer cut. |
| `tools/itch_guest.tscn` / `.gd` | Headless second game process ("Snow Kid") that joins the host's WebRTC session through the public tracker (no TURN relay) for the two-player lobby parts of the media. |
| `tools/itch_post.py`, `tools/make_itch_media.sh` | Itch.io post-processing (screenshots copy, trailer cut and upscale, GIF, cover) and the one-command rebuild script. |
| `itch/` | Generated itch.io media: `cover.png`, `screenshots/` (13 PNGs at 1920x1080), `trailer.mp4`, `gameplay.gif`, `page.md` (page copy) and `README.md` (upload checklist + how to regenerate). |
| `tests/acceptance_test.*` | Headless acceptance suite (1286 checks, 0 failed in round 12; round 12 added 22 checks for the custom Web loading shell plus the Escape-to-Start pause check; see section 15). |
| `tests/mp_test.*`, `tests/run_mp_test.sh` | Two-process + late-joiner WebRTC match test (288 checks in round 6: lobby return, same-id mod mismatch rejection, host mod map transfer with fingerprint check, second round on the mod map). |
| `tests/visual_tour.*` | Windowed screenshot tour (saves PNGs and a rendered highlight AVI to /tmp/snowball_shots or `$SNOWBALL_SHOT_DIR`). |

## 17. How to run and test it

Set `GODOT` to your Godot 4.7.2 binary and run from the project folder:

```bash
cd /home/f1dg3t/source/snowball-street
GODOT=/home/f1dg3t/.apps/Godot/Godot_v4.7.2-stable_linux.x86_64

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

# Same test, windowed client that also saves match screenshots
bash tests/run_mp_test.sh /tmp/snowball_shots_mp

# Windowed visual tour (needs a display; saves 31 PNGs + a rendered highlight AVI; add SNOWBALL_SHOT_DIR=/some/folder to choose the folder)
DISPLAY=:0 "$GODOT" --path . res://tests/visual_tour.tscn

# Build the itch.io media in itch/ (needs ffmpeg, ffprobe, python3 + Pillow; gamescope recommended on Linux; about 5 minutes)
GODOT_BIN="$GODOT" bash tools/make_itch_media.sh

# Export builds: the presets in export_presets.cfg are Windows Desktop, macOS, Linux and Web
"$GODOT" --headless --path . --export-release "macOS" build/snowball_street_macos.zip
"$GODOT" --headless --path . --export-release "Windows Desktop" build/snowball_street_win64.zip
"$GODOT" --headless --path . --export-release "Linux" build/snowball_street_linux_x86_64.zip
"$GODOT" --headless --path . --export-release "Web" build/web/index.html

# Restore the default input bindings and main.tscn
"$GODOT" --headless --path . -s res://tools/setup_project.gd
```

Results of the last full run (round 12 ran the compile check, the acceptance
suite and a Web test export; round 10 ran the itch.io media build; round 9 ran
the visual tour and a macOS test export; the map builder row is from round 8,
and the WebRTC match test and the 1080p60 render probe rows are from round 6
and were not run again in rounds 7 to 12):

| Check | Result |
| :--- | :--- |
| Compile check | 59 scripts, 0 failed (round 12; the 59th script is `scripts/training_dummy.gd` from round 11; also loads all entity, map, menu, viewer, options and tools scripts) |
| Map builder | 4 arena scenes saved (`street`, `park`, `plaza`, `tutorial`), 0 failed (round 8; `tutorial.tscn` is new; `street`, `park` and `plaza` were then restored to their committed versions because the rebuild only changed scenery variants and `unique_id`s, and the committed scenes load fine) |
| Acceptance | 1286 checks, 0 failed (headless, 0 script errors; round 12 added 22 checks for the custom Web loading shell: `html/shell.html` exists and is a full page; the Web preset in `export_presets.cfg` uses it; the shell keeps the five Godot placeholders, the `$GODOT_URL` script tag, the game canvas, `new Engine(GODOT_CONFIG)`, `engine.startGame()`, `getMissingFeatures()` and `installServiceWorker()`; the loading overlay has the progress bar, notice, title and subtitle; the 2D scene canvas draws `drawScene`, `drawKid`, `drawSnowball` and the `BALLS` list; the frame loop uses `requestAnimationFrame` and `prefers-reduced-motion`; `onProgress` drives the bar; the overlay fades and is removed after start; errors show the notice; and the shell has no external URLs. The pause test follows the committed `project.godot` Start action (Escape): the old "Escape alone does not open the pause menu" check is replaced by "Escape opens the pause menu (Start includes Escape)" and "Escape closes the pause menu again" (+1 net check). Round 11 added 25 checks for the Tutorial training dummy: THROW places it in `training_dummies` with no rival kids and a solid `DummyBody` on layer 4; a real normal snowball hits it (no KO, no score); the dummy is still in the yard 1.2 s after the hit and the director still points at it; `take_hit(999999, ...)` adds the damage and never knocks it out; HOMING moves the same dummy 8 m ahead, the homing snowball locks onto it and hits it while it stays standing; LOB completes with the dummy still in the yard and the result hides the FINAL SCORE row; after Start the old dummy is cleared and a second full throwing run with a fresh dummy completes at LOB), plus 22 checks for keyboard A / B in menus: keyboard A (X) opens the map picker from Play Solo without leaving `ui_accept` held; keyboard A (K) confirms Next Mode in the picker; keyboard B (J) cancels the picker and restores focus to Play Solo; keyboard A (K) opens the Options window and keyboard B (Z) closes it; keyboard B (Z) cancels the exit confirmation; X and Z still type in the focused multiplayer name field and keep focus; keyboard K types the focused on-screen keyboard key (A) and keyboard Z closes the keyboard and returns focus to the Type button. Round 10 ran it with the subtitle check expecting "Malicious Compliance Covered in Snow", after the restore from the rebase stash, with the user's exported `example_arena.pck` in the real mods folder; the tutorial test starts through the real picker (Play Solo at 1280x720, Next Mode twice, the strip scrolls the Training Yard card fully into view, the card press starts Main on map `tutorial` in mode `tutorial`; net +8 checks for the picker scroll fix). Round 9 added 21 checks: debug shapes visible in the stored map scene and in each entity scene before `_ready()`, hidden once each entity runs, hidden in running TDM, KOTH and CTF matches (team pads, hill ring/rim/label, flag cloth/pole/label), Blue team spawn label and colour, Blue flag label and "(TAKEN)" text, and a radius-6 hill scaling both Ring and Rim; the CTF cloth assertions now check `flag.carried`. A run after the `@tool` rewrite caught `ent/hill.gd` not hiding its markers at runtime (2 failures); fixed and re-run |
| itch.io media | `bash tools/make_itch_media.sh` exit 0 (round 10 rebuild with the new subtitle "Malicious Compliance Covered in Snow" on the title card, end card, cover and main menu shot): 13 screenshots at 1920x1080, `trailer.mp4` (H.264 High 1920x1080 60 fps `yuv420p` limited BT.709 + AAC LC 48 kHz stereo, 60.7 s, 32.8 MB, 11 chapters, -16.5 LUFS integrated, range 9.2 LU), `gameplay.gif` (640x360, 15 fps, 5.4 s, 2.3 MB), `cover.png` (1260x1000, 249,421 bytes); `ITCH MEDIA done fails=0` for the shots and the trailer run. End card and cover footer still say "WINDOWS • MACOS • LINUX • WEB BROWSER". Round 11 did not rebuild the media: the tutorial capture (`05_tutorial.png` and the trailer's tutorial chapter) shows the JUMP step, before the THROW step where the dummy first appears |
| macOS export | `godot --headless --path . --export-release "macOS" /tmp/mac_test.zip` exit 0 (round 9, after the export exclusions): 70,198,114-byte zip holding `Snowball Street.app` (universal binary, ad-hoc `_CodeSignature`), `Snowball Street.pck` 11,137,960 bytes, `icon.icns` and the universal `libwebrtc_native` framework; no `res://itch/` or `res://build/` files in the pack. Export works from Linux with the installed 4.7.2 templates; the build was not run on a Mac and is not uploaded |
| Web export | `godot --headless --path . --export-release "Web" /tmp/sb-web/index.html` exit 0 (round 12): 16 files in the output folder; `index.html` (34,361 bytes) is the custom `html/shell.html` with the title, all placeholders and the head filled in (0 leftover `$GODOT_` placeholders; icon, apple-touch icon and manifest links injected); `index.pck` 11,151,588 bytes, `index.js` 2,958,897 bytes, `index.wasm` 1,601,069 bytes, `index.side.wasm` 43,275,872 bytes; the only export warning is the known missing `webrtc_native` wasm32 GDExtension library. The build was served with COOP/COEP headers and loaded in Chromium on this computer: `crossOriginIsolated == true`, the loading overlay was removed after start and the main menu rendered (the console only showed the known web `webrtc_native` GDExtension load errors). The loading overlay was also rendered from the exported HTML with a stub engine and inspected on screenshots at 1280x720, 1920x1080, 740x360 and 390x844: indeterminate bar, 42% bar, error notice, kid run cycle and snowball passes with trails |
| WebRTC match test | host 149, client 134, late joiner 5 checks (288 total), 0 failed (replays, Play of the Game, lobby return, same-id mod mismatch rejection, host mod map transfer with fingerprint check, second round on the mod map) |
| Visual tour | 72 checks, 0 failed (round 9, run with gamescope at 1280x720 and a throwaway user folder), 30 PNGs at 1280x720 + `tour_highlight_clip.avi` (640x360, 30 fps, 45 frames, 1,098,282 bytes, MJPEG). Round 8 changed the solo game over block: it now expects no Play of the Game overlay, no replay recorder/data/saved replay, and saves `29_solo_game_over_result.png` instead of `solo_game_over_replay_saved.png` |
| 1080p60 render probe | Windowed 0.5 s clip from the tour replay: 30 frames, 1920x1080, 60 fps, 3,307,732 bytes; `ffprobe` / `ffmpeg` exit 0 |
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

## 18. Where the parts came from

| Part | Source | License / note |
| :--- | :--- | :--- |
| Engine | Godot 4.7.2-stable | MIT. |
| Idea, HTML prototype, Godot build prompt | Meta's Muse AI, from my two prompts (section 1 and 2) | The HTML prototype is not in this folder. |
| Menus, options windows, opening scene, theme, credits | Maaack's Godot Menus Template 1.8.1 (`addons/maaacks_menus_template`, copies in `menuExamples/`) | MIT. See `addons/maaacks_menus_template/ATTRIBUTION.md` and `menuExamples/ATTRIBUTION.md`. |
| Input prompt images | Kenney Input Prompts (`menuExamples/assets/kenney_input-prompts/`) | CC0. |
| Godot logo | Andrea Calabró, godotengine.org press kit | CC BY 4.0. |
| `godot-webrtc-logo.png` | WebRTC logo with the Godot robot; used only in the opening intro | — |
| Game icon `icon.svg` | Meta Muse.ai | Listed in `menuExamples/ATTRIBUTION.md` as "Game Icon by Meta Muse.ai". |
| Example mod preview picture `mods/example_arena/preview.png` | AI-generated picture (Freebuff image tool), cropped to 960x518 | Sample preview image for the example mod. |
| Health heart 3D model: `ent/Heart.blend`, `ent/Heart.blend1`, `ent/Heart.glb`, `ent/heart.gd`, `ent/heart.tscn` | Made by hand by F1dg3t (https://linktr.ee/F1dg3t) in Blender | The only human-made 3D model in the project. Everything else 3D is built from code. Listed in `menuExamples/ATTRIBUTION.md`. |
| `mods/ModHelp.txt` (mod map format notes), `README.txt`, `LICENSE`, `menuExamples/ATTRIBUTION.md`, the two prompts kept in sections 1 and 2, and the request messages | Written by the user (programming listed as "F1dg3t with Freebuff") | Kept in this document and the repo as project history. |
| WebRTC multiplayer setup | AndrooDev, "Godot Multiplayer Friendslop Co-Op Tutorial Series" (YouTube playlist linked in section 6) | The tutorial project and Part 3 fork were used as a reference for the setup. |
| Mobile touch control device check and layout reference | F1dg3t's GunSword project, `https://github.com/F1dg3tXD/GunSword` (`UI/mobile_controls.gd`) | Written by the same author (F1dg3t). Used as the reference for the `OS.has_feature("mobile") or web_ios or web_android` device check and the on-screen joystick/button layout; Snowball Street's `scripts/mobile_controls.gd` is a new code-drawn implementation with no copied assets. |
| WebRTC session addon | Tube (`godot-tube/tube`, `addons/tube`) | MIT. See `addons/tube/LICENCE.md`. |
| WebRTC native library | webrtc_native GDExtension (`addons/webrtc_native`) | Its own licenses are in `addons/webrtc_native/` (libdatachannel, libjuice, libsrtp, mbedtls, plog, usrsctp). |
| Editor bridge for the AI agent | Godot Editor MCP addon 2026.12.11 (`addons/godot_mcp`) | Development tool, not used by the game at runtime. |
| Web loading shell `html/shell.html` | Built for this project in this chat (round 12) | Hand-written HTML, CSS and canvas JavaScript; no images, fonts or libraries. The Godot placeholders and the engine boot logic follow the default Godot 4.7.2 web shell (`godot.html` from the export templates). |
| Everything else | Built for this project in this chat (programming by F1dg3t with Freebuff) | Scripts, maps, HUD, models, sounds, tests, tools, the example mod and its preview handling, the round 6 replay/PotG/viewer/highlight/controller/touch systems (including the MJPEG AVI writer; no ffmpeg or external video tool), and the round 12 Web loading shell. |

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
