# CHROMA CLASH

CHROMA CLASH is a multiplayer colour-survival game built with Luau and Rojo. It includes a server-authoritative lobby room flow, MemoryStore-backed room discovery, host-initiated reserved-server teleports, an arena colour-tile survival loop, and persistent profiles with match rewards.

## Project layout

- `lobby.project.json` maps shared modules and lobby server scripts into a lobby place.
- `arena.project.json` maps the same shared modules and arena server scripts into an isolated arena place.
- `src/Shared` contains configuration, constants, and shared Luau types.
- `src/Lobby/Server` contains lobby initialization, room membership, and request validation.
- `src/Lobby/Server/MatchmakingService.luau` handles remote-room routing and reserved arena teleports.
- `src/Lobby/Server/RoomDiscoveryService.luau` publishes expiring room records to MemoryStoreService.
- `src/Arena/Server` contains arena generation, colour assignment, round control, elimination, and winner resolution.
- `src/Server/Shared` contains server-only profile and leaderboard modules, mapped into each place's ServerScriptService.
- `src/Client` contains the lobby controller and generated UI, mapped only into the lobby place.
- `src/Arena/Client` contains the arena countdown, assigned-colour, and player-status UI, mapped only into the arena place.

## Lobby room flow

The lobby server supports creating public/private rooms, browsing and joining available public rooms, joining by room code, leaving, ready status, host handoff, and player-disconnect cleanup. Room membership and capacity are validated on the server, and lobby requests are rate-limited.

Room membership is authoritative on the owning lobby server. Public rooms are discoverable across servers, and a join routes the player to the owning lobby instance for server-side capacity validation. MemoryStore records expire if a lobby server stops refreshing them.

The host can start a room when its roster meets the competitive minimum, or start a one-player solo practice room. The server routes the roster to a new reserved arena server. Set `LobbyPlaceId` and `ArenaPlaceId` in `src/Shared/Config/PlaceConfig.luau`; the lobby start button stays disabled until `ArenaPlaceId` is set.

## Arena match flow

The arena builds its 10x10 tile grid on the server, assigns unique fixed colours, and automatically locks a roster after an eight-second join window (up to six players). One-player servers run solo practice; competitive matches run five standard rounds and continue into sudden death if tied. The server owns the timer, tile distribution, standing-tile raycast validation, elimination, and winner/draw result. Eliminated players are moved to an elevated spectator platform.

The arena accepts the players teleported into its server and also supports direct Studio joins for local gameplay testing. Competitive match wins, coins, survival rounds, and match totals are saved to player profiles; wins and coins are also written to ordered leaderboard stores. Solo practice does not award competitive wins or coins.

Player profiles load in both places. The lobby profile panel shows saved stats and lets players persist music and sound-effects preferences. Roblox DataStore access must be enabled for Studio testing; a failed profile load is reported and does not silently substitute a saved default.

The two project files are independent Rojo roots. Build and sync them separately to their corresponding Roblox places. Publish the lobby and arena as places in the same Roblox experience before testing teleport flows.

## Tooling

Install Rojo, Selene, and StyLua using their official distribution channels. Then:

```powershell
rojo serve lobby.project.json
rojo serve arena.project.json
selene src
stylua --check src
```

Only run one Rojo server at a time if both are configured to use the default port. Select the corresponding project file each time you connect from Roblox Studio.

## Development status

The project is at the lobby + arena gameplay stage. Roblox Studio and published places are required to run multi-client tests and validate DataStore, teleport, and cross-server services. The PlaceConfig IDs default to `0`; no asset IDs or third-party assets are assumed. Purchases, cosmetic inventory UI, and leaderboard display UI are not implemented yet.
