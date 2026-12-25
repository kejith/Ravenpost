# Ravenpost

Messenger addon for World of Warcraft: Forever (Interface 16001, Lua 5.1).

## Rules

- Everything versioned is English; other languages exist only in the catalogs (German in `Locales.lua`, the rest in
  `Locale_<code>.lua`). The English text is the key: `L["..."]`. A new text needs every language, the tests check it.
- Clean room: never read or copy code, art or sounds of WIM (all rights reserved) or of Telegram. No Telegram branding.
- Privacy: no account numbers, private paths or character names in versioned files.
- Explanations in the interface go behind the "?" of a setting, not into visible text.

## Structure

| Path | Contents |
| --- | --- |
| `Core/` | No frames. `Engine` (chat events, sending, lockdown), `Store` (saved variables, search, retention), `Comm` (addon messages, format in its header), `Notify`, `Filters`, `Players`, `Text` |
| `UI/` | `Theme` (colors, fonts), `Skin` (art of the game's own windows for the `forever` theme), `Widgets` (shared controls), `Window` (main window, pop-outs), `ChatList`, `Pane` (one conversation; popped out, its header is the title bar), `Messages` (bubbles), `Profile`, `Settings`, `Toast`, `Emoji`, `Minimap` |
| `Main.lua` | Startup, slash commands, bindings, hand-over from the game's own chat input |
| `tests/wowsim.lua` | Simulated client: anchors, sizes, timers, chat API. Unknown methods and globals are errors |
| `tests/simhost.py` | Text measuring and painting for the simulation |
| `scripts/build_media.py` | Generates textures and sounds, and the fonts from Inter |
| `scripts/build_logo.py` | Draws the logo: `logo.png`, `Media/Logo`, the round `Media/Minimap` and the one-color `Icons/Mark` |

Modules talk through `ns.Fire` / `ns.Listen` (`MESSAGE`, `INCOMING`, `CHATS`, `READ`, `SETTING`, `LOCK`, ...).

## Pitfalls

- Chat lockdown: event arguments can be secret values. Check `ns.IsSecret` before any comparison or string operation.
- Never hide a message in the default chat that has no chat here.
- Never take the keyboard focus unasked: a running player would type.
- Do not mix a corner anchor with an edge anchor (`TOPLEFT` + `RIGHT`): the simulation refuses it.
- Never clear the anchors of a scroll child: the client then paints nothing of it.
- Forever names are "First Last" without a realm, "First-Last" in links; `UnitName` returns the surname second, and only
  after `PLAYER_LOGIN`. Use `ns.UnitFullName` and `ns.CleanName`.
- Inline textures do not make a line taller.
- Links are reported only to the frame that directly owns the font string, not to its parents.
- `/who` about one person fires no `WHO_LIST_UPDATE`: the answer is only a system message. `Players` reads it with the game's own
  `WHO_LIST_FORMAT`, which also works in languages that reorder it.
- `C_FriendList.SendWho` and `AddFriend` are restricted. Menu entries use `command` for them: a slash command of the game,
  run by Blizzard's `InsecureActionButtonTemplate` (not in combat).
- House style, shared with the author's other addons: square areas with a 1px frame (`W.Box`, `W.Panel`, `W.Edge`), gold
  accent, crimson only for the active or main action, no soft shadows or round corners, no avatars. Names always have the class color
  (`Theme.PaintName`, `Theme.Named`), followed by the level in the muted color; groups and unknown people are neutral. The default theme
  is `forever`; every palette defines the same keys.
- The `forever` theme (`native = true`) swaps frames and controls for the game's own: `Skin.Bind(fn)` runs `fn(on)` at once and
  after every theme change. Name atlases without the `-c60` suffix: the Forever client puts its bronze art in by itself. New
  names also go into `tests/gameart.py`. Its areas are translucent, so a panel over other content needs the color `cover`.
- `W.Field` hooks the focus scripts of its edit box: use `HookScript` on it, not `SetScript`.
- The simulation is not the game. Taint, secure input and rendering need a check in the client.

## Commands

The `forever` shots show the game's art only with an export in `build/gameart` (Blizzard's, never commit it; finished
pictures of the addon in `docs/store` are fine).

`just check-fast`, `just check`, `just fmt`, `just shots`, `just images`, `just store`,
`just store-status`, `just install`.

## Releases

As with the author's other addons: raise `## Version:` in `Ravenpost.toc`, give `CHANGELOG.md` a section `## [version] - date`,
push to `beta`, which is tested and packaged but never released. Only when the user says so, bring `beta` to `main`
(fast-forward). `ci.yml` tests and packages every push; on `main` a version without a tag gets one and `release.yml` publishes it to GitHub
and CurseForge. Never tag by hand.

The CurseForge page itself has no API, the user edits it. So before a release run `just store` and look at the new pictures,
adapt `docs/curseforge-description.md`, and after the release tell the user (`just store-status`):

1. what changed, in two or three sentences;
2. which pictures of `docs/store` to replace on CurseForge, by file name, or that all stay;
3. whether the description changed, and if so the whole text of `docs/curseforge-description.md`, ready to paste.

Nothing is released until `Ravenpost.toc` has `## X-Curse-Project-ID: <number>`. The repository also needs the secret
`CF_API_TOKEN`. Wago works the same way with `## X-Wago-ID:` and `WAGO_API_TOKEN`.
