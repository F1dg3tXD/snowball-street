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
- Multiplayer (2 to 8 players, WebRTC, no server to host): Free for All,
  Team Deathmatch, King of the Hill and Capture the Flag. Every player gets
  their own colour. In team modes the coat uses the team colour and the hat
  and scarf keep the player colour.
- Throws: tap B for a normal throw, double-tap B for a homing snowball, hold
  B to aim over the shoulder (left/right looks, up/down tilts the throw).
  Hold A too to sidestep while aiming; up/down then changes how far the lob
  lands (the aim dots show where it comes down).
- Cover, crouching, jumping, health hearts, a full pause menu, options,
  sound volume, gamepad support and a scoreboard.
- Mods: single-map mods made in the Godot editor. Drop a .pck file from
  another player into your mods folder, or open the Mods menu to play, export
  a mod as a .pck and open the mods folder. The example mod is in
  mods/example_arena/.

HOW TO RUN IT
-------------
You need Godot 4.7.2 (standard build, Linux, Windows or macOS) with .NET
not needed.

  godot --path .                 # play the game
  godot --headless --path . --import   # first time after a fresh download

Multiplayer needs an internet connection (public WebRTC tracker). One player
creates a session and shares the 5-character ID; friends join with that ID.
All players need the same build.

Tests and tools are in tests/ and tools/. Run them from the project folder:

  godot --headless --path . res://tools/compile_check.tscn
  godot --headless --path . res://tests/acceptance_test.tscn
  bash tests/run_mp_test.sh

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

The Mods menu has an "Open Mods Folder" button. mods/ModHelp.txt has the
details.

LICENSE
-------
MIT License. See LICENSE. Third-party parts (Godot, Maaack's Godot Menus
Template, Kenney Input Prompts, Tube, webrtc_native, logos) keep their own
licences; they are listed in DOCUMENTATION.md and
menuExamples/ATTRIBUTION.md.

MORE
----
DOCUMENTATION.md tells the whole story of how the game was made, how it
works today, how it was tested, and where every part came from.
