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
8. How the game works today.
9. How to run and test it.
10. Where the parts came from.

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

- `menuExamples/scenes/opening/opening.tscn` (Maaack's `Opening` node) shows
  two logos: the Godot logo and `res://godot-webrtc-logo.png`. Its
  `next_scene_path` is `res://scenes/menus/main_menu.tscn`.
- `project.godot` now sets `application/run/main_scene` to the opening scene.
  `tools/setup_project.gd` and `tools/compile_check.gd` match.
- Timing from the template: 0.5 s start delay, 0.2 s fade in/out, 1.6 s per
  logo, 0.5 s end delay — about 5 s for both logos. Space or Enter skips to the
  next logo; Esc skips straight to the main menu.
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

The final results table is in section 8.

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
assets I added (section 10) and text I wrote: `mods/ModHelp.txt`, the two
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
| `arena` | Solo | Arena scene. Rival kids come from the map's spawn entities or a free ring around the kid and can throw from any side within 26 m. New wave every 25 s; more and tougher kids per wave. Score = 100 per KO + seconds alive. | Survive as long as possible. Game over at 0 hearts. |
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
| `ent/flag.tscn` | `ent/flag.gd` (`FlagPoint`) | `team` (Red / Blue), `capture_radius` = 1.6 | CTF flag base. The cloth hides while the flag is carried. |
| `ent/hill.tscn` | `ent/hill.gd` (`HillZone`) | `radius` = 4.2 | KOTH hill zone with a painted ring. |
| `ent/heart.tscn` | `ent/heart.gd` (`HeartPickup`) | `lifetime` = 16, `heal_amount` = 1 | Health heart pickup (spawned on KO, not placed in maps). |

- Each spawn, flag and hill entity has a pad or ring, a 3D label and a
  collision shape, so it is easy to see and place in the editor. The heart
  scene has no pad or label: it is a pickup that the game spawns on a KO.
- `Main._collect_map_entities` finds these nodes anywhere under the arena
  scene root. `Main._apply_entity_markers` hides the markers of entities the
  current mode does not use, so a solo arena run shows only spawn pads, FFA
  shows only free-for-all pads, TDM shows team pads, CTF shows flags and team
  pads, and KOTH shows the hill ring.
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

## 8. How the game works today

### Controls

| NES control | Keyboard | Gamepad | In the game |
| :--- | :--- | :--- | :--- |
| D-pad | W A S D or Arrow keys | D-pad or left stick | Move in 8 directions. While aiming: steer the look (speed ramps up over 0.8 s in solo) and tilt the aim up/down. In multiplayer aim: left/right turns, up/down tilts. Menus: move focus. |
| A | X or K | A (south) | Tap: crouch / stand (crouched next to cover = IN COVER). Double-tap: jump (snowballs pass under). Hold: run. While aiming (B held): hold A = strafe mode, D-pad left/right moves sideways at 4.2 m/s without turning, D-pad up/down still tilts the aim. Menus: confirm. |
| B | Z or J | B (east) | Tap: throw (leaves the kid's hand). Double-tap: homing snowball (6 s cooldown). Hold: aim (look only; add A to strafe), release: aimed throw along the 3D aim, arcs over cover. Menus: back in the map picker and the lobby. |
| Start | Enter or numpad Enter | Start | In a match: open the pause menu (solo and multiplayer). On GAME OVER: restart the run. |
| Select | Shift | Back / Select | Solo: mute + help overlay. Multiplayer: scoreboard. |

The menus use `ui_accept` (Enter, numpad Enter, Space, pad A) to confirm and
`ui_cancel` (Esc, pad Start) to go back or close a window. `override.cfg` maps
those actions to the NES-style controls. The pause menu closes on keyboard Esc
or pad Start, and its buttons take Enter, Space and pad A.

### Solo rules

- Two solo modes: **Infinite Run** (endless streamed street on a built-in map)
  and **Arena Survival** (finite arena scene from `maps/`, rival kids come
  from all sides, new wave every 25 s). Pick the mode and the map in the map
  picker.
- 5 hearts. One heart is lost per snowball hit; a hit gives 1.7 s of blinking
  invulnerability and a camera shake.
- Crouching within 1.15 m of live cover gives full protection (IN COVER).
  Jumping lets snowballs pass under. Both avoid damage.
- Cover: snowbanks and snow forts break after several hits. Cars, bins, benches
  and gift stacks are solid.
- Throws leave the kid's hand: normal (tap B, 0.30 s cooldown), aimed (hold B,
  tilt up/down, release; 0.35 s, 18 m/s gravity arc), homing (double-tap B, 6 s
  cooldown, turns toward the nearest target). B alone turns the look only; B +
  A strafes while aiming.
- Rival kids throw gravity lobs from their hands that can arc over cover.
- Health hearts: knocked-out rival kids drop a heart (45% chance, always on the
  third KO in a row without a drop). The heart heals 1 heart when collected
  below 5 hearts, blinks after 12.5 s and expires after 16 s.
- Speeds: walk 6.2 m/s, run 9.5 m/s, crouch 3.3 m/s, aim strafe 4.2 m/s. Jump:
  0.72 s, 2.25 m high.
- Infinite Run: score = distance + 100 per knocked-out enemy; a new wave every
  120 m, max 10 enemies at once.
- Arena Survival: score = 100 per KO + seconds alive; wave = 1 + seconds / 25;
  more rival kids per wave (up to 12 at once).
- Game over at 0 hearts. Start restarts. The game remembers the last chosen
  map (in the map picker the solo mode always starts on Infinite Run).
- Built-in maps: Snowball Street, Frozen Park, Festival Plaza
  (`scripts/game_maps.gd`, scenes in `maps/`). Mod maps from `mods/` join the
  picker when their scene has the entities a mode needs.

### Multiplayer rules

- 2 to 6 human players on a finite arena scene from `maps/` (or a mod map).
  Top-down view, no AI enemies, player vs player.
- Modes (lobby mode row, host picks): `ffa` (free for all, first to 10 KOs),
  `tdm` (Red vs Blue, first team to 20 KOs), `koth` (stand alone on the hill
  zone, first to 20 s), `ctf` (grab the enemy flag, bring it to your own flag
  base while your own flag is home, first team to 3 captures). Teams come from
  the sorted peer list (index 0, 2, 4 Red; 1, 3, 5 Blue).
- One player creates a session and shares the 5-character ID. Friends join with
  that ID. Everyone needs the same build (same `app_id`).
- The host picks the mode and the map (only maps that can run the mode are
  offered) and starts the match. Late joins are refused.
- Each peer simulates its own kid and sends state at 20 Hz through the host.
  A hit removes one heart; cover, crouching and jumps protect the kid as in
  solo. At 0 hearts the kid is downed and comes back at a team spawn (or a
  free-for-all spawn) after 2.6 s with full hearts, and the thrower gets 100
  score and one KO. In CTF a downed carrier drops the flag.
- Throws: tap = normal, hold B and release = aimed arc (up/down pitch works in
  the top-down aim too), double-tap = homing. B alone turns the kid, A + B
  strafes. Homing balls turn toward the nearest kid to the throw that is not
  the thrower.
- Select opens the scoreboard (PLAYER, TEAM, KOs, DOWNS, HEARTS, SCORE). The
  roster in the lobby shows team tags in team modes.
- When a mode target is reached the match ends with a result overlay on every
  peer (the winner's peer sends a reliable `match_over` event). Start opens the
  pause menu. The match keeps running while the menu is open; the local kid
  stops, leaves the hill and drops a carried flag. Use Leave Match to go back
  to the main menu. If the host leaves, the other players get a message and
  return to the main menu.
- Internet is needed for the tracker (`wss://tracker.androodev.com`). The relay
  switch adds TURN servers for strict networks.

### Screen flow

```text
Opening (2 logos)  ->  Main Menu
Main Menu  ->  Play Solo      ->  Map Picker  ->  Loading screen  ->  Main (solo)
Main Menu  ->  Multiplayer    ->  Setup (Create / Join session)  ->  Lobby  ->  Loading screen  ->  Main (multiplayer)
Main Menu  ->  Options / Credits  (Maaack windows)
Main (solo)   ->  Start  ->  Pause Menu  ->  Resume / Restart / Options / Main Menu / Quit Game
Main (multi)  ->  Start  ->  Pause Menu  ->  Resume / Options / Leave Match / Quit Game
Main (solo/multi) -> target reached / 0 hearts -> result overlay  ->  Start  ->  Pause Menu
```

The map picker has a solo mode row (Infinite Run <-> Arena Survival) and the
lobby has a multiplayer mode row (FFA, TDM, KOTH, CTF). Cards for maps that
cannot run the chosen mode are disabled.

### Files in the project

| Path | What it is |
| :--- | :--- |
| `project.godot` | Project settings: main scene (opening), autoloads `Game` and `Net`, input actions, Maaack theme, enabled plugins. |
| `override.cfg` | Remaps `ui_accept`, `ui_cancel`, `ui_page_up`, `ui_page_down` for the NES-style controls. |
| `main.tscn` | Match scene: `Main` (controller), `MainCamera`, `World`, `Actors`, `HUD`. |
| `scenes/menus/main_menu.tscn` | Custom main menu with the live 3D AI-vs-AI battle backdrop. |
| `scenes/menus/map_picker.tscn` | Solo map picker overlay. |
| `scenes/menus/multiplayer_menu.tscn` | Multiplayer setup + lobby. |
| `scenes/loading_screen.tscn` | Custom loading screen. |
| `menuExamples/scenes/opening/opening.tscn` | Opening logo intro (main scene) → main menu. |
| `scripts/main.gd` | Match controller: states, waves, solo and multiplayer flow, pause wiring. |
| `scripts/player.gd`, `scripts/input_state_machine.gd` | Player kid and the tap / double-tap / hold detectors. |
| `scripts/snowball.gd`, `scripts/enemy.gd`, `scripts/cover.gd` | Projectile modes, enemy AI, cover objects and fitted colliders. |
| `scripts/world.gd` | Endless streamed map lane for solo Infinite Run. |
| `scripts/game_maps.gd` | Map registry, mod loader (`reload_mods`), `map.gd` parser, scene analysis (entity counts), `modes_for_map`, `maps_for_mode`, `supports_mode`. |
| `scripts/game_modes.gd` | The six modes: names, descriptions, targets, required scene features, team helpers, team colors. |
| `scripts/map_props.gd` | Map scene props (houses, trees, lamp posts, pond, fence, ...) built from primitives by the map builder. |
| `maps/street.tscn`, `maps/park.tscn`, `maps/plaza.tscn` | Built-in arena map scenes (ground, walls, covers, entities, scenery). |
| `ent/ffa_spawn.tscn`, `ent/team_spawn.tscn`, `ent/flag.tscn`, `ent/hill.tscn` | Area3D key-point entities for maps (scripts in `ent/*.gd`). |
| `ent/heart.tscn`, `ent/heart.gd` (`HeartPickup`) | Health heart pickup built on the user's `Heart` model (`ent/Heart.glb`, `Heart.blend`). |
| `mods/ModHelp.txt` | User's mod map format notes. Mod map folders go in `mods/`. |
| `tools/build_maps.gd` + `.tscn` | Rebuilds the three arena scenes in `maps/` from the definitions. |
| `scripts/camera_follow.gd` | Top-down chase camera + over-the-shoulder aim view with the look ramp. |
| `scripts/hud.gd`, `scripts/heart_bar.gd`, `scripts/homing_gauge.gd` | HUD, hearts, homing cooldown gauge, scoreboard, help, game over. |
| `scripts/game_audio.gd` | Runtime sound synthesizer (no audio files). |
| `scripts/game_visuals.gd`, `scripts/kid_visual.gd` | Primitive-based models and colors. |
| `scripts/game_session.gd` (autoload `Game`) | Mode, map, username, saved settings, scene changes through the loading screen. |
| `scripts/loading_screen.gd`, `scripts/loading_art.gd` | Loading screen logic and drawn art. |
| `scripts/menu_battle.gd`, `scripts/menus/menu_backdrop.gd` | AI-vs-AI snowball fight behind the menus. |
| `scripts/menus/snowball_main_menu.gd` | Main menu buttons and the 3D backdrop hookup. |
| `scripts/menus/map_picker.gd` | Solo map picker: solo mode row, map and mod cards, disabled cards. |
| `scripts/menus/menu_style.gd` | Shared code-built menu look (colors, buttons, panels). |
| `scripts/pause_menu.gd` | Pause menu CanvasLayer and the options window. |
| `scripts/net/network_manager.gd` (autoload `Net`) | WebRTC/Tube sessions, lobby, roster, map, start, TURN switch. |
| `scripts/net/tube_context.tres` | Tube settings: app id, character set, tracker, STUN. |
| `scripts/match_sync.gd`, `scripts/remote_player.gd` | Host-relayed match RPCs and the smoothed remote kid. |
| `addons/` | `maaacks_menus_template`, `clean_copy_examples`, `plugin_updater`, `godot_mcp`, `tube`, `webrtc_native`. |
| `menuExamples/` | Copied Maaack template examples and resources (theme, windows, opening, credits, Kenney input prompts). |
| `tools/setup_project.gd` | Rebuilds the NES InputMap and `main.tscn`; sets the main scene. |
| `tools/compile_check.tscn` / `.gd` | Loads every script and main scene to catch compile errors. |
| `tests/acceptance_test.*` | Headless acceptance suite (672 checks). |
| `tests/mp_test.*`, `tests/run_mp_test.sh` | Two-process + late-joiner WebRTC match test (198 checks). |
| `tests/visual_tour.*` | Windowed screenshot tour (saves PNGs to /tmp/snowball_shots or `$SNOWBALL_SHOT_DIR`). |

## 9. How to run and test it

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

# Windowed visual tour (needs a display; saves 23 PNGs; add SNOWBALL_SHOT_DIR=/some/folder to choose the folder)
DISPLAY=:0 "$GODOT" --path . res://tests/visual_tour.tscn

# Restore the default input bindings and main.tscn
"$GODOT" --headless --path . -s res://tools/setup_project.gd
```

Results of the last full run:

| Check | Result |
| :--- | :--- |
| Compile check | 35 scripts, 0 failed (also loads all entity and map scenes) |
| Map builder | 3 arena scenes saved (`street`, `park`, `plaza`), 0 failed |
| Acceptance | 672 checks, 0 failed |
| WebRTC match test | host 100, client 93, late joiner 5 checks, 0 failed |
| Visual tour | 57 checks, 0 failed, 23 PNGs |

Saved settings (options, username, last map) live in
`~/.local/share/godot/app_userdata/Snowball Street/player_config.cfg`.
The acceptance test and the match test put the username and last map back when
they finish. The acceptance test also creates three temporary mod folders
(`mods/zz_selftest*`) and removes them again at the end of the run. The visual
tour does not restore saved settings: it leaves the last map it played in the
saved settings.

The acceptance suite and the match test use the public tracker
(`wss://tracker.androodev.com`) and the TURN API
(`https://api.androodev.com/turn_complete`), so they need a working internet
connection.

## 10. Where the parts came from

| Part | Source | License / note |
| :--- | :--- | :--- |
| Engine | Godot 4.7.2-stable | MIT. |
| Idea, HTML prototype, Godot build prompt | Meta's Muse AI, from my two prompts (section 1 and 2) | The HTML prototype is not in this folder. |
| Menus, options windows, opening scene, theme, credits | Maaack's Godot Menus Template 1.8.1 (`addons/maaacks_menus_template`, copies in `menuExamples/`) | MIT. See `addons/maaacks_menus_template/ATTRIBUTION.md` and `menuExamples/ATTRIBUTION.md`. |
| Input prompt images | Kenney Input Prompts (`menuExamples/assets/kenney_input-prompts/`) | CC0. |
| Godot logo | Andrea Calabró, godotengine.org press kit | CC BY 4.0. |
| `godot-webrtc-logo.png` | WebRTC logo with the Godot robot; used only in the opening intro | — |
| Health heart 3D model: `ent/Heart.blend`, `ent/Heart.blend1`, `ent/Heart.glb`, `ent/heart.gd`, `ent/heart.tscn` | Made by hand by the user in Blender | The only human-made 3D model in the project. Everything else 3D is built from code. |
| `mods/ModHelp.txt` (mod map format notes), the two prompts kept in sections 1 and 2, and the request messages | Written by the user | Kept in this document as project history. |
| WebRTC multiplayer setup | AndrooDev, "Godot Multiplayer Friendslop Co-Op Tutorial Series" (YouTube playlist linked in section 6) | The tutorial project and Part 3 fork were used as a reference for the setup. |
| WebRTC session addon | Tube (`godot-tube/tube`, `addons/tube`) | MIT. See `addons/tube/LICENCE.md`. |
| WebRTC native library | webrtc_native GDExtension (`addons/webrtc_native`) | Its own licenses are in `addons/webrtc_native/` (libdatachannel, libjuice, libsrtp, mbedtls, plog, usrsctp). |
| Editor bridge for the AI agent | Godot Editor MCP addon 2026.12.11 (`addons/godot_mcp`) | Development tool, not used by the game at runtime. |
| Everything else | Built for this project in this chat | Scripts, maps, HUD, models, sounds, tests and tools. |

**Human-made content, stated plainly**

My only goal was to avoid providing anything human-made: I wanted the whole
game built by AI. I could not do that. The hand-made heart model in `ent/`
(`Heart.blend`, `Heart.blend1`, `Heart.glb`, `heart.gd`, `heart.tscn`) is the
one 3D model I made myself, and it is in the game as the health pickup. The
project also holds assets I added from other people (table above) and text I
wrote (`mods/ModHelp.txt`, the two prompts and the request messages). All other
content was generated by the AI in this chat.
