# NgcFarm Mailer

An **NgcFarm module** (WoW Forever): mails your farmed goods to your banker character.
It needs the [NgcFarm](../NgcFarm) addon (2.11+), which lists it in its sidebar under **Modules**.

## How it works

1. Set your **banker** in NgcFarm → Modules → Mailer (type the name, press Enter).
2. At a mailbox, click the NgcFarm tab on the right edge of the mail window (the NgcFarm logo
   with a small envelope). The **Mailer frame** opens beside the mailbox, the same size as it.
   Right-click the tab to open the Mailer page in NgcFarm.
3. The **Items** tab lists everything in your bags (profession bags too) that can be mailed:
   soulbound, quest and conjured items are left out. Same items are grouped (`x27`).
4. **Fill mail** switches to Send Mail, enters the banker and attaches up to 12 stacks. It does
   not send: check the mail and press Send. With more stacks, press Fill mail again after sending.
5. The small red **x** next to an item ignores it: it leaves the list and Fill mail skips it.
   The **Ignored** tab (in the frame and on the module page) lists those items; its x brings an
   item back.

Settings are kept in NgcFarm's saved data (`NgcFarmDB.modules.mailer`: `banker`, `ignored`,
`frameOpen`).

## Installation

Copy `NgcFarm_Mailer.toc`, `Mailer.lua`, `mailer.tga` and `mailer_logo.tga` into
`World of Warcraft/_forever_/Interface/AddOns/NgcFarm_Mailer/` (a release zip contains the folder),
next to `NgcFarm`, and restart the game.

## Development

- Module API: see NgcFarm's `Modules.lua` (`NgcFarmAPI.RegisterModule`, `DB`, `Open`, `UI`).
- Tests (mocked WoW API): `texlua tools/test_mailer.lua`
- Textures: `python tools/make_icon.py <NgcFarm>/curseforge/logo.png` (the NgcFarm logo with an envelope)
- Release zip: `python tools/build_release.py` → `release/NgcFarm_Mailer-<version>.zip`
