# NgcFarm Mailer

An **NgcFarm module** (WoW Forever): mails your farmed goods to your banker character.
It needs the [NgcFarm](../NgcFarm) addon (2.11+), which lists it in its sidebar under **Modules**.

## 0.1.0

- Registers the **Mailer** page in NgcFarm (sidebar → Modules → Mailer).
- At a mailbox, an NgcFarm tab is pinned to the right edge of the mail window (like the side
  tabs of the spellbook); it opens the Mailer page.
- Settings are kept in NgcFarm's saved data (`NgcFarmDB.modules.mailer`).

More (banker, what to send, sending) comes next.

## Installation

Copy `NgcFarm_Mailer.toc` and `Mailer.lua` into
`World of Warcraft/_forever_/Interface/AddOns/NgcFarm_Mailer/` (a release zip contains the folder),
next to `NgcFarm`, and restart the game.

## Development

- Module API: see NgcFarm's `Modules.lua` (`NgcFarmAPI.RegisterModule`, `DB`, `Open`, `UI`).
- Tests (mocked WoW API): `texlua tools/test_mailer.lua`
- Release zip: `python tools/build_release.py` → `release/NgcFarm_Mailer-<version>.zip`
