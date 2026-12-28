extends RefCounted
# Snowball Street example mod (single map).
# Copy this folder to res://mods/<your_mod>/ and edit the fields below.
# MapTypes lists the modes this map can play. A mode is offered only when the
# scene has the entities it needs (FfaSpawn, TeamSpawn, FlagPoint, HillZone).
const MapName = "Snow Fort Arena"
const MapAuthor = "F1dg3t"
const MapScene = "arena.tscn"
const MapPreview = "preview.png"
const MapDescription = "Example mod map: a snowy fort around a frozen pond with a hill, two flags and snowbank cover."
const MapTypes = ["arena", "koth", "ctf", "tdm", "ffa"]
