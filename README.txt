SNOWBALL STREET
===============

Snowball Street is my first, and probably last, fully AI generated game.

It is a small 3D snowball fight game made in Godot 4.8 (started on 4.7.2;
upgraded in round 13). You play a kid in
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
- Solo Infinite Dungeon (replaces solo Arena Survival): one life on a fresh
  seeded Snowball Street neighborhood. Clear rival waves, pick a wave upgrade
  after every clear, and survive for the local top-10 high-score leaderboard
  shown on the result screen. One life: zero hearts ends the run at once. The
  neighborhood has no border walls and is a 29 x 29 cell, 464 m tiled patch
  (5 times the old area): walk past any edge and you appear on the opposite
  edge at the same relative position, like a Starfox 64 battle arena. Far
  districts rebuild smashed cover behind you. The fenced neighborhoods
  (districts a0..a5) sit between the streets: each one holds one rival wave
  set. Rivals stay in their own fenced neighborhood and only aggro or throw
  while you stand inside it. Entering a fenced neighborhood you have not
  visited yet, or one that was refreshed behind you, spawns its wave set
  inside the fence; streets and the mall lot hold no waves. A new
  neighborhood's wave replaces the old gang. Walk into a save house to open
  the XMB save screen (world seed + saved place). The old arena maps still
  run from the Mods menu; all maps wrap at their edges instead of using
  border walls.
- Tutorial is the first solo mode in the map picker, so a new game shows it
  first. Mini-map (Santa Hunt and Infinite Dungeon): 29 x 29 cells; grey is
  undiscovered, blue-grey was visited, green is a cleared neighborhood
  (district), and a red cell marks where the kid died while rivals were
  still near; clearing that cell turns it green again. A cleared
  neighborhood's cells turn green and clear any red death mark in it. Inside
  Snowball Mall
  the mini-map switches to a floor plan of the mall floor the kid is on
  (walkways, stores, combat shops, connectors, the kid's local facing and a
  cyan arrow at the entrances of big rooms and stairs; small facade shops do
  not mark entrances).
- Dynamic music: an AudioStreamInteractive plays explore, combat and boss
  clips rendered from the LMMS project in src/lmms_music/work.mmpz (three
  48-bar multi-section songs with lead, harmony, bass and drums: explore
  110.8 s, combat 78.9 s, boss 90.0 s) and crossfades
  between them as fights start, end and reach Mall Santa. Procedural sounds
  cover car honks (when a car hits the kid or a rival), snowball splats,
  shopper gasps, grunts and screams, pushes, UI move/confirm/back, mini-map
  pings, doors, gates, bells, coins, high scores, dungeon start, boss roar
  and mall ambience.
- Lived-in mall and street: neutral shoppers (happy or stressed) wander
  the mall walkways: 8 in the lobby and 16 / 14 / 14 on the first three floors
  plus 10 on every extra floor (52 on a 3-floor mall, 122 on a 10-floor mall).
  A snowball hit ragdolls them; they get up and then flee
  or shove the kid (a shove ragdolls the kid with no heart loss). The mall
  interior is a seeded grid of stores on every floor: about 25-30 small
  stores per floor in three widths (2.8 m, 5.6 m, 8.4 m on a 2.8 m module) and
  three depths, each with a real walk-in interior, a doorway in the facade,
  solid facade and wall colliders, prop dressing and its own flat 3D Label3D
  name sign whose font size shrinks to fit inside the sign box (long names
  never overlap the fascia). Every storefront uses a Blender facade model: 5.6 m kits (red,
  teal, blue and plum), 2.8 m kiosks and 1.4 m wing panels for 8.4 m stores.
  The four big combat stores per mall host the rival fights.
  Street corners have benches, hydrants, mailboxes, snowmen, planters and
  bins. Shop names and the mall name are flat 3D Label3D text with glow
  lights.
- Lived-in city blocks: the empty 48 m lots between the districts and the
  streets are filled by a modular building set (8 Blender GLB pieces:
  window wall, plain wall, shopfront, door, flat roof, gable roof, chimney
  and balcony). Each seed fills all 42 free block slots with a mix of
  rowhouses, shopfronts, apartments, townhouses and small parks (about
  300 buildings per seed). Every non-park block has buildings around all
  four street edges facing a shared courtyard, and every building has a
  solid collider. Lit windows glow warm at night and stay dark glass by
  day. Sidewalks around every block carry 3-5 shoppers in block loops (about
  140 on the test seeds; hit them with a snowball and they ragdoll and react
  like mall shoppers), and 128 cars drive the streets in both directions.
- Phantom Camera: the game uses the Phantom Camera plugin (addons/
  phantom_camera). The gameplay camera is driven by PhantomCamera3D nodes
  (top-down chase, over-the-shoulder aim, cinematic shot) under a
  PhantomCameraHost. Dialogue and story cutscenes punch in to a close-up or
  two-shot PhantomCamera3D on the characters and cut back when the balloon
  closes; tutorial lines do the same. The camera frames the faces: actors
  turn to face each other before each shot, close-ups stand in front of the
  speaker, and two-shots stay on the front side of both. Late story
  cutscenes keep tracking Santa (including his ragdoll) and the kid while the
  dialogue balloon is open, and pull the two-shot back when the actors stand
  far apart. Replays, Play of
  the Game highlights and the victory cinematic use their own Phantom
  Camera rigs with tweened cinematic shots.
- Blender models: covers (snowbanks, parked cars, bins, benches, forts, gift
  stacks), street traffic cars, plain and save houses, the boss stage podium
  and candy poles, street/park/plaza scenery, market stalls, training dummy,
  mall doors, mall lobby props, boss candy props, shoppers, storefront facade
  kits and shop props are all real 3D models built in Blender (GLB) instead
  of code-built primitive shapes.
- Full street grid: every street-line cell of the 29 x 29 grid (rows and
  columns 0, 4, 8 ... 28) has a corridor tile, so all 64 street intersections
  exist and traffic cars drive the streets, where they can run over the kid or
  rival kids.
- Menu motion: main menu buttons stagger in and lift on focus, the map picker
  cards pop in, modal windows fade and pop, pause and help panels animate, and
  the menu background rivals knock each other into ragdolls. Mall Santa can be
  fought with zero, one, two or all three witness clues; clues are optional.
- Roguelike upgrades: after every cleared wave (solo and co-op) the game
  pauses and offers 3 upgrade cards. Pick one: BIG HOMING SNOWBALL, LASTING
  HOMING, ALL SNOWBALLS HOMING, +1 HEART, +1 DAMAGE, +1 RESISTANCE, SWAP JUMP
  FOR DASH, BIGGER SNOWBALLS, QUICK BOOTS, QUICK THROWS, FAST HOMING
  CHARGE, SECOND WIND (heal a heart at each wave picker) or QUICK DASH
  (faster recharge and longer dash once Dash is owned). Cards stack and apply
  at once.
- Tutorial (Training Yard): a guided practice level in seven steps - move,
  jump, take cover, throw, aim over the shoulder, homing shot and the B + A
  lob - against a training dummy that takes any hit and never goes down.
  Coach Frost teaches each step with Dialogue Manager speech bubbles that
  show the real input icons (D-pad, A, B, Start, Select) for the active
  controller or keyboard.
- Solo Santa Hunt (Co-op mode, now with the full story): the Mall Santa
  stole the Snowball Street charity fund and went into hiding like the
  wanted felon he is. Three witnesses (Milo in South Gate, Rosa in Maple Row
  Center, Sam in Station Square) give optional clues in their own districts:
  you can fight Mall Santa with zero, one, two or all three clues. Clear
  district waves (one global wave counter across all districts), take the
  giant keys, open the branching gates, slide open the mall doors and corner
  Santa at the mall; only then does he come out
  behind his Mall Cops (44 story HP). The run rolls its own map seed and
  uses the Dialogue Manager plugin with letterboxed cinematic balloons
  (Start skips, A advances, B skips typing). At 0 HP Santa drops into a
  physics ragdoll and lies where he falls. After the final cutscene the
  screen dims and a scrollable credits roll plays over the boss room
  (Up/Down, D-pad, mouse wheel or touch drag scrolls; Start / A / Enter or
  a tap skips). When the credits end, the "CHARITY FUND RECOVERED!" game
  end screen opens.
  Story Mode is merged into this one mode. Multiplayer co-op uses the same
  builder and gated rules; the host shares the map seed and game state with
  the clients.
- Solo respawn skip: when the kid is knocked out in solo Santa Hunt, the
  countdown shows "A / ENTER: SKIP"; press A or Enter to respawn at once.
- Gated roguelike neighborhood: 7 districts (South Gate, Maple Row West /
  Center / East, Cedar Lane, Station Square and Snowball Mall) separated by
  gates. The area is generated by the SimpleDungeons addon: six 48 m district
  blocks and a mall forecourt lot sit on a 29 x 29 street grid (464 x 464 m,
  a 7 x 7 block-slot layout). The mall lot lands on a random perimeter block
  slot of the grid and the mall behind it turns with the lot; the six
  districts shuffle across the other slots, so the mall is in a new place
  each seed. Each district plot runs several rival
  waves (2 in South Gate and Maple Row, 3 in Cedar Lane and Station Square):
  a wave waits hidden until a player enters its district (or shop cell), then
  spawns. Each cleared wave offers an upgrade, the next wave brings one more
  rival, and clearing the last wave drops one comically large key per wave
  (the keys are labelled 1/N and spare keys carry over). Each plot also gets a
  seed-picked twist: heavy rivals (+1 HP, slower throws) or rapid rivals
  (-1 HP, faster throws). One key opens one gate (the mall front gate is free;
  the sliding mall doors need one key). Closed gates block the whole opening.
  Santa hides in a seed-picked district, with a 55% chance the mall (inside the mall building),
  so you must explore and may have to follow the trail board if the mall is
  empty.
- Mall Cops: 3 Mall Cops guard Santa in the boss fight. While any cop is
  standing Santa takes only half damage; knock them all out to break his
  guard.
- Save houses: each run has only 2 save houses, picked in 2 different hunt
  districts from the run seed (not one per district), and smaller plain
  houses fill other spots. Save houses are the ones with chimney smoke and a
  warm yellow light at the front door. In Infinite Dungeon, walk in to open
  the XMB save screen (see SAVES below); in Santa Hunt/Story, if you are
  knocked out you wake up in that bed and keep every upgrade you collected.
- Snowball Mall: a huge seeded complex of 3 to 10 floors (96 x 125 m per
  floor plan, floor count rolled per seed) built with the SimpleDungeons addon
  from prefab rooms: entrance lobby, four dressed combat shop cells across
  several floors, a floor-1 upgrade-card shop, Santa's Grotto boss room on
  the top floor, plus stair, escalator and elevator rooms joining every
  adjacent pair of floors. Some small facade shops hide a pickup (a heart or
  an unowned upgrade card) on the floor in clear reach of the doorway; walk
  into it to collect it and a top-centre banner names the card or heart you
  picked up. Every wall
  has real door openings and the upper floors have real stairwell and shaft
  holes. Stairs, escalator and mall floors join edge to edge: street corridor
  cells are single full-cell tiles, district and mall forecourt floors span
  the whole cell under the walls (continuous paving at every gate), mall room
  floors span their full cells flush with the slab, mall slab visuals skip the
  cells where a room owns the floor (so room floors and slab tops never share
  a surface and no z-fighting shows), and mall corridors add no tiles over the
  continuous slab, so no inset preview squares show between map cells. Stair and escalator cells carry a sloped ramp collider that matches
  the walkable ramp plus flat landing colliders at both doors (and the floor
  height function), so the kid walks up with normal movement and no jumping.
  The elevator is a moving collision platform:
  call it from a floor landing or wait on it, and it rides the kid between all
  floors, opens its safety rails only at the stopped floor and has a
  walkable landing ring around the shaft. Clearing each shop's rival wave
  unlocks the next sliding glass door. Every new run reshuffles the rooms,
  sides, sizes, shop names, decor and cover. Opening the mall doors starts a
  4-wave mall district whose waves wait until the kid steps into each shop
  cell. When the kid is inside the mall, the mall's outer shell (outer walls,
  facade, roof, sign) is not rendered and, on a floor, every floor above and
  below is culled: only the floor the kid is on is rendered, with two-floor
  stair and escalator rooms visible on both of their floors. When the kid is
  outside, only the shell, facade and roof render and the interior is hidden.
  The HUD mini-map adds a mall floor plan while the kid is inside: the
  current floor's walkways, small stores, four combat stores (green once
  cleared), upgrade shop, boss room, stair, escalator and elevator, with the
  kid's position and facing in mall-local space.
- Rival money and the mall shop: knocked-out rivals drop $2-$5 coins. Walk
  over a coin to add it to the shared run money. The floor-1 shop cell sells
  three seeded upgrade cards for $18, $27 and $36 behind a real rigged
  shopkeeper NPC; each card is bought once per run. A REROLL button swaps the
  three cards for new ones for $10, then $15 more each time ($10, $15, $20
  ...). In online co-op the host owns the shared money and validates
  purchases and rerolls for every player.
- Do U Lift: a one-time upgrade card. Tap A near a trash can or box to wear
  it as a shield that blocks all hits until it breaks. Trash cans have 6
  shield HP; boxes have 4 and get wet from the snow (ambient snow and every
  blocked hit add wetness; at 100% the box breaks on its own). A broken prop
  is used up, so find another one.
- Jump onto cars and cover: a descending jump that reaches the top of a car,
  snowbank, bench, gift stack or other live cover lands on top instead of
  being pushed off at ground level. Walk off to drop down.
-   Street traffic: 128 seeded cars drive along the main street grid lines
  (rows and columns 0, 4, 8 ... 28) in both directions, each in its right-hand
  lane with at least 14 m of gap between cars in the same lane. A moving car that hits a kid knocks
  them into a ragdoll and costs one heart; after about 1.4 s they get back up
  with brief invulnerability and collisions restored. Jump on a car roof to
  ride it: the car carries the kid along the street and does not hurt them.
  Cars wait behind each other and let the car nearest the crossing go first,
  so they do not drive through each other. Each street tile is textured from
  its real street connections with a procedural asphalt shader (dashed centre
  lines, edge lines, zebra crossings, snowy sidewalks), so off-grid street
  runs also look like streets; the mall forecourt uses a procedural parking
  lot shader (two aisles, bay rows, accessible bays, crossings and a central
  walkway) mapped from the lot's own size, not the box UVs. Both shaders are
  WebGL-safe (simple maths only, no screen or depth textures).
- Knock-over physics props: trash cans and cardboard boxes in the districts,
  Infinite Run and the mall can be pushed, knocked over and broken by
  snowballs. While intact they block snowballs and give cover.
- UI scale: menus, overlays, pickers, keyboards, options windows and popups
  are scaled to 84% so they fit compactly; the in-game HUD keeps its compact
  bottom strip from round 22.
- Healing past 5 hearts: extra +1 HEART cards now heal all the way to the
  upgraded maximum (6, 7, ...) instead of stopping at 5.
- Day/night sky: the custom GunSword sky shader gives Snowball Street a day
  and night cycle. The sun and moon are named DirectionalLight3D lights
  (Sun first = shader LIGHT0, Moon second = LIGHT1) aimed so the shader's
  light direction is right (not flipped). The moon has its own 2-day lunar
  orbit (0.5 = full moon at start), so new moon at noon lines it up with
  the sun and the shader can draw a solar eclipse. Street lights turn on at
  night, rivals and Mall Cops glow red, allies glow green and save houses
  glow warm yellow.
- Indoor roofs: when the kid walks into a save house, its roof, snow cap and
  chimney hide; when the kid walks into Snowball Mall, the mall roof band
  hides, so the player stays visible indoors. Walking out shows them again.
- Jump collider: the player's collider capsule rises with the kid model
  through the jump arc and comes back to the feet on landing, so it always
  matches the visual mesh.
- Level picker: opens on Tutorial (Training Yard only) as the first solo
  mode; Next Mode cycles Tutorial -> Infinite Dungeon -> Infinite Run ->
  Santa Hunt. Only maps compatible with the selected mode are shown (Infinite
  Dungeon and Santa Hunt: every installed map except the Training Yard;
  Infinite Run: the three street maps; Tutorial: Training Yard only). The
  Training Yard map is never offered outside Tutorial mode. Infinite Dungeon
  shows the best saved score in its mode description.
  The panel is clamped to the screen width (752 px at an 800 px viewport,
  1180 px cap), follows the card count (650 px floor), the mode description
  wraps and the card strip scrolls horizontally.
- Custom map seeds: the map picker has a SEED row for every procedural map
  mode (Infinite Dungeon, Infinite Run and Santa Hunt). Type digits (or use
  the on-screen number pad), leave it empty or 0 for a random seed in
  Infinite Dungeon and Santa Hunt or the classic default street in Infinite
  Run, or press Random to fill a random non-zero seed. The run builds its
  neighborhood or streamed street from that seed, and PLAY AGAIN / restart
  keeps a custom seed. In online co-op the host sets the seed in the lobby
  and clients see the host seed; the host shares it with every client.
- Solo runs, the tutorial and Santa Hunt do not record replays; the result
  screen just asks for Start to play again.
- Multiplayer (2 to 8 players, WebRTC, no server to host): Free for All,
  Team Deathmatch, King of the Hill, Capture the Flag and Co-op: Santa Hunt.
  Every player gets their own colour. In team modes the coat uses the team
  colour and the hat and scarf keep the player colour. Versus modes are best
  of 3 rounds (FFA round 3 KOs, TDM 8 team KOs, KOTH 10 s on the hill, CTF
  1 capture). After each round the losers pick one of 3 modifier cards (the
  round winners get no card and see a waiting panel). After a match everyone
  goes back into the same lobby to play the next one. The host can pick a
  mod map; its .pck is sent to every player automatically when the round
  starts (web players cannot use mod maps). A player who already has a mod
  with the same name but different files is told to update or remove it
  instead of playing on different maps.
- Co-op Santa Hunt: the team crosses the gated neighborhood (seeded layout:
  road, houses, save houses, mall, cover, gates), clears every rival wave of
  a district plot to get an upgrade per wave and one giant key per wave,
  opens one gate at a time, and
  searches for Santa's hideout (mall highest chance). Physics objects stay in
  sync in multiplayer (co-op and versus): trash can and box lift/break, cover
  damage/destruction, shoves and hidden shop pickups are shared, and remote
  kids show a worn trash can or box shield. In the mall, opening
  the sliding doors starts the 4-wave mall district; clearing all four shop
  cells opens Santa's Grotto on the top floor. In solo/online Santa Hunt the last
  mall wave starts the Mall Santa and his Mall Cops there; in Story Mode the
  confrontation starts inside the unlocked top-floor boss room. In other
  hideouts clearing the hideout district starts the boss fight. The run ends
  with a score (100 per rival KO, 25 per
  Santa damage, 10 per heart left, +500 win bonus), a team total and an MVP.
- Victory cinematic: at the end of a full game the winner gets a cinematic
  with their name and "VICTORY" in the UI and one of 5 Blender victory
  animations (Wave, Jump, Spin, Dance, Flex), with confetti and an orbiting
  camera. A/B/Enter/Esc/click skips it. The Play of the Game replay only
  opens after this cinematic.
- Death replay and respawn: in multiplayer a downed kid goes limp and stays
  a ragdoll until respawn. The respawn timer is 10 seconds and a HOW YOU DIED
  replay shows the last 4.5 seconds before the knockout. Replays on
  procedural maps (co-op Santa Hunt, Infinite Dungeon and other seeded
  maps) rebuild the real neighborhood from the map seed saved in the replay;
  the saved replay keeps that seed, so the death replay, viewer, Play of the
  Game and highlight renderer show the same map. The replay viewer fly
  camera can reach the whole 464 m neighborhood. The replay can always be
  skipped. With 1v1 (2 players or fewer) skipping the replay also
  skips the timer and respawns at once; with more than 2 players the timer
  keeps running. In solo Santa Hunt there is no replay, and A or Enter skips
  the respawn timer.
- Menus: only the menu in focus takes input. A sub-menu, dialog, picker or
  keyboard blocks the mouse and controller input to the menu behind it until
  it is dismissed. Options, Credits and Pause -> Options open as centered
  windows (1120x660, credits 1040x640) instead of stretched full-screen
  panels, the Controller tab no longer blows up to 12000 px, and the 3D menu
  backdrop renders at full desktop resolution. The Credits window lists
  everything the game uses: collaborators, the heart model and icon, every
  addon, library, model, music and sound source, logos, tools and engine.
  The same list scrolls after the Story Mode final cutscene.
- Throws: tap B for a normal throw, double-tap B for a homing snowball, hold
  B to aim over the shoulder (left/right looks, up/down tilts the throw).
  Hold A too to sidestep while aiming; up/down then changes how far the lob
  lands (the aim dots show where it comes down).
- Cover, crouching, jumping, health hearts, a full pause menu, options,
  sound volume, gamepad support and a scoreboard.
- Play of the Game: every multiplayer match records a replay (all players'
  inputs, at 20 Hz). At the end of the full game, after the victory
  cinematic, the best 10-30 second highlight plays like Overwatch's Play of
  the Game. Replays are saved as Godot Resources in replays/ inside the user
  folder and are deleted automatically after 30 days. Solo runs have no
  replay and no recap.
- Replays menu: watch a saved multiplayer replay in a spectator viewer (follow any player,
  Player / Follow / Fly cameras, scrub, speeds, Mark In / Mark Out), render a
  highlight clip to an AVI video up to 1080p at 60 fps (only clips of up to
  30 seconds; not on web), or use Save Replay (Copy) to keep a copy in
  Documents/SnowballStreet/Replays so it never expires. Each replay stores
  its map seed; procedural replay maps are rebuilt from it. On web, Save Replay
  downloads the replay file.
- Controllers: every menu can be used with the D-pad, A and B (the keyboard
  A / B keys X / K and Z / J also work in menus; text fields keep their
  letters). Options tabs change with Select (Shift), the replay viewer fly
  camera rises with Select and falls with A, and the upgrade card picker
  shows D-pad left/right and A with input icons. Options > Controller has an
  Auto / Xbox / Nintendo face-button layout (Nintendo pads have A and B
  swapped). Multiplayer name / session fields have a Type button that opens
  an on-screen keyboard. The XMB save menu shows the real device prompts for
  the active controller or keyboard (Xbox, Nintendo or keyboard keycaps) and
  fades in while the music volume lerps down to silence.
- The kid: one rigged 3D model (models/kid.glb, 26,858 triangles in a body
  mesh and a head mesh with Blink/Smile/Angry facial blend shapes, 25-bone
  skeleton, 8 actions with looping idle/run/crouch/aim and 1024 baked diffuse,
  normal and roughness maps). It is built from separate clean all-quad parts
  (garments, fur trims, hair, eyes, boots with laces...), each with its own
  real material (wool, knit, fur, leather, skin, eyes) baked down into the
  atlas; six palette materials tint the atlas.
  The player, every rival and the menu kids use it, recoloured per palette; an
  animation blend tree mixes idle, run, crouch, aim, jump, throw, hit and
  knockout. Both legs use a Godot TwoBoneIK3D (IKModifier3D) that blends with
  the animations: the foot targets ride on the animated feet and shift by the
  ground height under each foot (mall stairs and ramps, elevator, cover tops),
  the IK weight eases to zero on flat ground and switches off while jumping.
  Going down turns the kid into a physics ragdoll: 22 bodies with
  colliders fitted to the body parts (head, torso, arms, legs, boots, scarf
  tails) launch away from the snowball, tumble, bounce and lie on the snow. The
  ground is solid in every map, and kids can walk into and shove a downed body
  while it is still on screen. The Blender source scripts are in the
  git-ignored src/ folder (not
  in the repo). For weak hardware the game uses Godot 4.8 texture streaming,
  distance culling, house occlusion culling, a two-split sun shadow, and the
  Compatibility renderer with no MSAA on Android/mobile devices.
- The kid also has 5 victory animations (Wave, Jump, Spin, Dance, Flex) made
  in Blender and used by the victory cinematic.
- The mall Santa: a second Blender character built with the same clean quad
  part and baked-texture technique as the kid (73 parts, 11,728 quads, baked
  diffuse/normal/roughness maps, same material names), with red coat, white
  fur trim, hat and beard. He is the final boss of Co-op Santa Hunt and uses
  the same rig and animation blend tree.
- Mall Cop: a Blender character built like Santa (25-bone rig, same material
  names, baked maps, idle/run/crouch/jump/aim/throw/hit/knockout and 5
  victory clips), with a navy security coat, hat and yellow scarf. He guards
  Santa in the boss fight and takes half of Santa's damage for him.
- Giant key, gate and mall sliding doors: Blender props made the same way,
  with baked maps. The key spins over a cleared district, the gate has rigged
  left/right leaves that swing open with an Open clip, and the mall doors
  slide apart with their own Open/Close clips.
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
You need Godot 4.8 (standard build; Windows, macOS or Linux), no .NET needed.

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
  godot --headless --path . res://tests/physics_sync_check.tscn
  godot --headless --path . res://tests/sign_fit_check.tscn
  godot --headless --path . res://tests/street_crowd_check.tscn
  godot --headless --path . res://tests/mall_check.tscn
  bash tests/run_mp_test.sh
  bash tests/run_mp8_test.sh

The itch.io page media in itch/ (cover, 16 screenshots, trailer, GIF) is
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
MIT License. See LICENSE. Third-party parts (Godot, Dialogue Manager,
Phantom Camera, SimpleDungeons, Maaack's Godot Menus Template, Clean Copy
Examples, Plugin Updater, Kenney Input Prompts, Tube, webrtc_native and
its bundled libraries, Godot XMB with its SCE-PS3 Rodin font, godot_mcp,
logos, Blender, LMMS, ffmpeg) keep their own licences; the complete list
is shown in the in-game Credits window and
after the Story Mode final cutscene, and in DOCUMENTATION.md and
menuExamples/ATTRIBUTION.md.

SAVES
-----
Infinite Dungeon saves live in the user folder under saves/. Walk into a save
house to open the XMB save screen (wave backdrop, clock, slot list, detail
panel and real device prompts for Xbox, Nintendo or keyboard). The screen
fades in while the Music bus volume lerps down to silence, and restores it
when the menu closes.
A save stores the world seed, the save house and the saved place, plus wave,
money, cards, hearts, KOs, run time and loop count. Load Save on the main menu
opens the same XMB screen in load mode and starts Infinite Dungeon from that
seed at the saved house. Saved thumbnails show only the game world: the HUD
and other game UI sit on layer 16-199 and XMB menus on layer 200, and both are
hidden while the preview is taken. Saves are made only in Infinite Dungeon.

REPLAYS
-------
Replays live in the user folder under replays/:
  Linux:   ~/.local/share/snowball_street/replays
  Windows: %APPDATA%\snowball_street\replays
  macOS:   ~/Library/Application Support/snowball_street/replays
Rendered highlight clips (default) go to highlights/ beside it. Replays older
than 30 days are deleted when the game starts (main menu) and when the Replays
menu opens. Save Replay Copy writes a copy to Documents/SnowballStreet/Replays
(no folder dialog); that copy does not expire and can be shared (put a shared
.res file in replays/ to watch it).

MORE
----
The opening intro shows three logos in this order: the Godot logo, the WebRTC
logo and the F1dg3t logo (about 7 seconds). The main menu subtitle is
"Malicious Compliance Covered in Snow".

DOCUMENTATION.md tells the whole story of how the game was made, how it
works today, how it was tested, and where every part came from.
itch/ holds the itch.io page media (cover.png, screenshots/, trailer.mp4,
gameplay.gif) and the page copy (page.md, README.md with an upload checklist).
