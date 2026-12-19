# Time to Raid

Time to Raid helps World of Warcraft: Forever guilds find raid times that work for the most members. Members save their usual weekly availability once and update it when plans change. Organizers can compare start times and see who can stay for the full raid before opening sign-ups.

Download the ZIP from [CurseForge](https://www.curseforge.com/wow/addons/time-to-raid), extract it into `World of Warcraft/_forever_/Interface/AddOns`, then type `/ttr` in game. See the [addon guide](docs/Addon-guide.md) for details.

Run the regression suite from the repository root with Lua 5.1 or later.

```sh
lua tests/run.lua
```

CurseForge packages version tags from this repository. Keep `TimeToRaid.toc` at the repository root and match its version to the tag.
