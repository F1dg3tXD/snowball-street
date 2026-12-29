SNOWBALL STREET
===============

Snowball Street is my first, and probably last, fully AI generated game.

It is a small 3D snowball fight game made in Godot 4.7.2. You play a kid in
a red coat. You run through snowy streets and arenas, hide behind snowbanks,
cars and bins, and throw snowballs at rival kids. You can play alone or with
up to 8 players over the internet.

The game is small on purpose. The idea, the HTML prototype and the Godot
build prompt came from Meta's Muse AI. All of the code, maps, models, sounds
and tests were made by an AI (Freebuff) in a chat, round by round. The only
3D model I made by hand is the health heart in ent/ (made in Blender). The
game icon and the sample mod preview picture came from AI tools. See
DOCUMENTATION.md for the full story and the list of third-party parts.

WHAT IS IN THE GAME
-------------------
- Solo Infinite Run: run down an endless snowy street. Rival kids come in
  waves; a new wave starts only after you clear the current one.
- Solo Arena Survival: fight in a walled neighborhood arena, on the three
  built-in maps or a mod map. Waves are cleared the same way.
- Tutorial (Training Yard): a guided practice level in seven steps - move,
  jump, take cover, throw, aim over the shoulder, homing shot and the B + A
  lob - against a training dummy that takes any hit and never goes down.
  Solo runs and the tutorial do not record replays; the result screen just
  asks for Start to play again.
- Multiplayer (2 to 8 players, WebRTC, no server to host): Free for All,
  Team Deathmatch, King of the Hill and Capture the Flag. Every player gets
  their own colour. In team modes the coat uses the team colour and the hat
  and scarf keep the player colour. After a round everyone goes back into the
  same lobby to play the next one. The host can pick a mod map; its .pck is
  sent to every player automatically when the round starts (web players
  cannot use mod maps). A player who already has a mod with the same name
  but different files is told to update or remove it instead of playing on
  different maps.
- Throws: tap B for a normal throw, double-tap B for a homing snowball, hold
  B to aim over the shoulder (left/right looks, up/down tilts the throw).
  Hold A too to sidestep while aiming; up/down then changes how far the lob
  lands (the aim dots show where it comes down).
- Cover, crouching, jumping, health hearts, a full pause menu, options,
  sound volume, gamepad support and a scoreboard.
- Play of the Game: every multiplayer round records a replay (all players'
  inputs, at 20 Hz). At the end the best 10-30 second highlight plays like
  Overwatch's Play of the Game. Replays are saved as Godot Resources in
  replays/ inside the user folder and are deleted automatically after 30
  days. Solo runs have no replay and no recap.
- Replays menu: watch a saved multiplayer replay in a spectator viewer (follow any player,
  Player / Follow / Fly cameras, scrub, speeds, Mark In / Mark Out), render a
  highlight clip to an AVI video up to 1080p at 60 fps (only clips of up to
  30 seconds; not on web), or use Save Replay (Copy) to keep a copy in a
  folder you choose so it never expires. On web, Save Replay downloads the
  replay file.
- Controllers: every menu can be used with the D-pad, A and B (the keyboard
  A / B keys X / K and Z / J also work in menus; text fields keep their
  letters). Options > Controller has an Auto / Xbox / Nintendo face-button
  layout (Nintendo pads have A and B swapped). Multiplayer name / session
  fields have a Type button that opens an on-screen keyboard.
- Mobile and touch web browsers get on-screen touch controls (joystick, A, B,
  Select, Start) that appear while playing the map. Hold B and slide the same
  thumb onto A to hold both (aim, then lob or sidestep); lifting the finger
  releases both. The result screen keeps a START button so a touch player can
  always play again.
- Mods: single-map mods made in the Godot editor. Drop a .pck file from
  another player into your mods folder, or open the Mods menu to play, export
  a mod as a .pck and open the mods folder. The example mod is in
  mods/example_arena/. In multiplayer the host can select a mod map in the
  lobby; the other players download it when the match starts.
- Web version: multiplayer replays work (stored in the browser and
  downloadable with Save Replay), but mods from user folders and highlight
  video rendering are not available. The browser build loads through a custom
  loading page (html/shell.html): the game title and a small animated 2D
  scene of one kid running down a snowy street while snowballs fly past him,
  with a snowball-tipped loading bar, then it fades into the game.

HOW TO RUN IT
-------------
You need Godot 4.7.2 (standard build; Windows, macOS or Linux) with .NET
not needed.

  godot --path .                 # play the game
  godot --headless --path . --import   # first time after a fresh download

Builds: Windows (64-bit), macOS (Universal: Apple silicon and Intel), Linux
(64-bit) and a web browser build. Export them with the presets in
export_presets.cfg:

  godot --headless --export-release "Windows Desktop" build/snowball_street_win64.zip
  godot --headless --export-release "macOS" build/snowball_street_macos.zip
  godot --headless --export-release "Linux" build/snowball_street_linux_x86_64.zip
  godot --headless --export-release "Web" build/web/index.html

The Web preset uses the custom loading shell in html/shell.html (see the Web
version bullet above). Keep the html/ folder with the project. The macOS build has no Apple
developer signature: on first launch, right-click
the app and choose Open. The user data folder is snowball_street on every
system (Linux ~/.local/share, Windows %APPDATA%, macOS
~/Library/Application Support).

Multiplayer needs an internet connection (public WebRTC tracker). One player
creates a session and shares the 5-character ID; friends join with that ID.
All players need the same build.

Tests and tools are in tests/ and tools/. Run them from the project folder:

  godot --headless --path . res://tools/compile_check.tscn
  godot --headless --path . res://tests/acceptance_test.tscn
  bash tests/run_mp_test.sh

The itch.io page media in itch/ (cover, 13 screenshots, trailer, GIF) is
made from real gameplay by tools/make_itch_media.sh. It needs ffmpeg,
python3 with Pillow and, on Linux, gamescope (see itch/README.md).

MODS
----
Mods are single maps, not map packs. Each mod is one folder with:

  map.gd       name, author, scene file, modes, description, optional preview
  <scene>.tscn the map scene made in the Godot editor (use the entities in ent/)
  preview.png  optional preview image (PNG, JPG or WebP)

Copy mods/example_arena/ to a new folder in mods/, edit the scene and map.gd,
then start the game and open Mods to export the folder as a .pck file. Share
that .pck file; other players put it in their mods folder:

  Linux:   ~/.local/share/snowball_street/mods
  Windows: %APPDATA%\snowball_street\mods
  macOS:   ~/Library/Application Support/snowball_street/mods

The Mods menu has an "Open Mods Folder" button. mods/ModHelp.txt has the
details.

LICENSE
-------
MIT License. See LICENSE. Third-party parts (Godot, Maaack's Godot Menus
Template, Kenney Input Prompts, Tube, webrtc_native, logos) keep their own
licences; they are listed in DOCUMENTATION.md and
menuExamples/ATTRIBUTION.md.

REPLAYS
-------
Replays live in the user folder under replays/:
  Linux:   ~/.local/share/snowball_street/replays
  Windows: %APPDATA%\snowball_street\replays
  macOS:   ~/Library/Application Support/snowball_street/replays
Rendered highlight clips (default) go to highlights/ beside it. Replays older
than 30 days are deleted when the game starts (main menu) and when the Replays
menu opens. Save Replay Copy writes a copy where you choose; that copy does not
expire and can be shared (put a shared .res file in replays/ to watch it).

MORE
----
The opening intro shows three logos in this order: the Godot logo, the WebRTC
logo and the F1dg3t logo (about 7 seconds). The main menu subtitle is
"Malicious Compliance Covered in Snow".

DOCUMENTATION.md tells the whole story of how the game was made, how it
works today, how it was tested, and where every part came from.
itch/ holds the itch.io page media (cover.png, screenshots/, trailer.mp4,
gameplay.gif) and the page copy (page.md, README.md with an upload checklist).
