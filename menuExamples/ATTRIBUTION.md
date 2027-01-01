# Attribution

## Snowball Street

### A game by F1dg3t
F1dg3t — [linktr.ee/F1dg3t](https://linktr.ee/F1dg3t)
Game design, prompts and project direction.

### Programming
F1dg3t with Freebuff
All game code, maps, menus, tests and tools were written by the AI (Freebuff) in a chat with F1dg3t, round by round. See `DOCUMENTATION.md`.

### Heart model
F1dg3t — [linktr.ee/F1dg3t](https://linktr.ee/F1dg3t)
The health heart 3D model in `ent/` (`Heart.blend`, `Heart.blend1`, `Heart.glb`), made by hand in Blender. The only human-made 3D model in the game.

### Game icon
Meta Muse.ai
The Snowball Street icon (`icon.svg`) was made with Meta's Muse AI, the same tool that made the first HTML prototype of the game.

### 3D models, textures and animation
Blender 5.3.0 and the Python scripts in `src/`
The kid, Mall Santa, Mall Cop, giant keys, gates, mall sliding doors, mall props, neighborhood maps and their baked textures were built in Blender by the Python scripts in `src/` (`build_kid.py`, `build_santa.py`, `build_mall_cop.py`, `build_key.py`, `build_gate.py`, `build_mall_doors.py`, `prop_kit.py`). Background buildings, street scenery and visual effects are generated in code.
Blender: [blender.org](https://www.blender.org/) — GNU General Public License.

### Music
LMMS (Linux MultiMedia Studio) and ffmpeg
The explore, combat and boss music loops were written as code in `src/lmms_music/` (`build_music.js`, `work.mmpz`, `explore.mmpz`, `combat.mmpz`, `boss.mmpz`), rendered with LMMS and trimmed with ffmpeg.
LMMS: [lmms.io](https://lmms.io/) — GNU General Public License.
FFmpeg: [ffmpeg.org](https://ffmpeg.org/) — LGPL / GPL.

### Sound effects
Snowball Street code (procedural audio)
All sound effects are synthesized at runtime by `scripts/game_audio.gd`. No recorded samples are used, except the cursor, confirm and cancel cues bundled with the Godot XMB save menu (`addons/godot_xmb/assets/sounds/`).

### Sky shader
F1dg3t — [linktr.ee/F1dg3t](https://linktr.ee/F1dg3t)
`shaders/dynamic_pixel_sky.gdshader` comes from F1dg3t's own GunSword project. `shaders/mall_cutout.gdshader` and the other game shaders were written for Snowball Street with Freebuff.

### Opening logos
Godot Engine logo: Andrea Calabró — [godotengine.org/press](https://godotengine.org/press/) — CC BY 4.0 International.
WebRTC logo with the Godot robot: `godot-webrtc-logo.png`, used only in the opening intro.
F1dg3t logo: F1dg3t — `F1dg3t.png`, used only in the opening intro.

## Addons and libraries

### Dialogue Manager
Author: [Nathan Hoad](https://github.com/nathanhoad) and contributors
Source: [github: godot_dialogue_manager](https://github.com/nathanhoad/godot_dialogue_manager)
License: MIT License
Every speech balloon and all files in `dialogues/` use Dialogue Manager.

### Phantom Camera
Author: [Marcus Skov](https://github.com/ramokz)
Source: [github: phantom-camera](https://github.com/ramokz/phantom-camera)
License: MIT License
The chase and aim cameras, dialogue and cutscene punch-ins, victory cinematic, replay cameras and Play of the Game shots.

### Maaack's Godot Menus Template
Author: [Marek Belski and contributors](https://github.com/Maaack/Godot-Menus-Template/graphs/contributors)
Source: [github: Godot-Menus-Template](https://github.com/Maaack/Godot-Menus-Template)
License: MIT License
The main menu, options windows, pause menu, credits window, opening scene and UI theme in `addons/maaacks_menus_template/` and `menuExamples/`.

### Clean Copy Examples
Author: Marek Belski
Source: [github: Godot-Menus-Template](https://github.com/Maaack/Godot-Menus-Template)
License: MIT License
Editor tool that copied the template examples into `menuExamples/`.

### Plugin Updater
Author: Marek Belski
Source: [github: plugin-updater](https://github.com/Maaack/Godot-Plugin-Updater)
License: MIT License
Editor tool used to update plugins.

### SimpleDungeons
Author: MajikayoGames
Source: [github: SimpleDungeons](https://github.com/majikayogames/SimpleDungeons)
License: CC0 1.0 Universal
Dungeon room generation helpers used by the Infinite Dungeon.

### Tube
Author: Koop Myers
Source: [github: godot-tube](https://github.com/koopmyers/godot-tube)
License: MIT License
WebRTC lobby sessions and the tracker connection for online multiplayer.

### Godot WebRTC Native
Author: Godot Engine contributors
Source: [github: webrtc-native](https://github.com/godotengine/webrtc-native)
License: MIT License
The `webrtc_native` GDExtension that gives desktop builds real WebRTC peer connections.
Bundled libraries keep their own licenses in `addons/webrtc_native/`: libdatachannel and libjuice (MPL 2.0), mbedTLS (Apache 2.0 / GPL 2.0 / dual), libsrtp (BSD), usrsctp (BSD) and plog (MPL 2.0).

### Godot XMB
Author: F1dg3t
License: MIT License
The PSP-style save and load interface in `addons/godot_xmb/`, used by Infinite Dungeon save houses and the Load Save menu. Its save slots and autosave prompt use the bundled SCE-PS3 Rodin LATIN Regular font (`addons/godot_xmb/assets/fonts/`, credited below) and its cursor, confirm and cancel cues (`addons/godot_xmb/assets/sounds/`).

### SCE-PS3 Rodin LATIN Regular font
Source: [OnlineWebFonts.com](http://www.onlinewebfonts.com)
License: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)
The PSP-style save and autosave prompt font bundled in `addons/godot_xmb/assets/fonts/` ("Fonts made from OnlineWebFonts is licensed by CC BY 4.0").

### Kenney Input Prompts
Author: Kenney — [www.kenney.nl](https://www.kenney.nl/)
License: CC0 1.0 Universal
The D-pad, A, B, Start, Select, keyboard and mouse prompt icons in `menuExamples/assets/kenney_input-prompts/`.

### Godot Editor MCP
Author: Johnny D (hybridindie)
License: MIT License
Editor bridge used while building the game with Freebuff.

## Sourced

### Godot Engine Logo
Author: Andrea Calabró
Source: [godotengine.org : press](https://godotengine.org/press/)
License: [CC BY 4.0 International](https://github.com/godotengine/godot/blob/master/LOGO_LICENSE.txt)

### Git Logo
Author: [Jason Long](https://bsky.app/profile/jasonlong.me)
Source: [git-scm.com : logos](https://git-scm.com/downloads/logos)
License: [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)

## Tools

### Godot
Author: [Juan Linietsky, Ariel Manzur, and contributors](https://godotengine.org/contact)
Source: [godotengine.org](https://godotengine.org/)
License: [MIT License](https://github.com/godotengine/godot/blob/master/LICENSE.txt)
Game engine and runtime.

### Git
Author: [Linus Torvalds](https://github.com/torvalds)
Source: [git-scm.com](https://git-scm.com/downloads)
License: [GNU General Public License version 2](https://opensource.org/licenses/GPL-2.0)
Version control.

### Blender
Author: Blender Foundation and contributors
Source: [blender.org](https://www.blender.org/)
License: GNU General Public License
All 3D models, rigs, animation clips and baked textures were built with Blender.

### LMMS
Author: LMMS developers and contributors
Source: [lmms.io](https://lmms.io/)
License: GNU General Public License
The music loops were rendered with LMMS.

### Freebuff
Author: Freebuff
Source: [freebuff.com](https://freebuff.com/)
The AI coding agent that wrote the game code, maps, menus, tests and tools together with F1dg3t.

### Meta Muse.ai
Source: [muse.ai](https://muse.ai/)
The AI tool that made the first HTML prototype and the game icon.
