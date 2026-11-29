# NgcFarm Mailer

An **NgcFarm module** (WoW Forever, Classic client): prepares mail with your farmed items for
your banker character. It needs the [NgcFarm](../NgcFarm) addon (2.11.0+), which lists it in its
sidebar under **Modules**; values need NgcFarm with `NgcFarmAPI.ItemValue` (API 2). Without this addon NgcFarm simply shows no modules.

## How it works

1. Set your **banker** in NgcFarm → Modules → Mailer: `Name` (spaces allowed on WoW Forever), or `Name-Realm` for another realm,
   then Enter. Banker and ignored items are saved **per character**.
2. At a mailbox, click the NgcFarm tab on the right edge of the mail window (the NgcFarm logo with
   a small envelope). The **Mailer frame** opens beside the mailbox, the same size as it: on the
   right, or on the left when there is no room on the screen. It closes with the mailbox.
   Right-click the tab to open the Mailer page in NgcFarm.
3. **Items** lists what in your bags can be mailed: backpack, bag slots (profession bags too) and
   the reagent bag when the client has one; never the bank. Left out: soulbound, quest items,
   conjured items, slots already in the mail (locked). Same items are grouped (`x27`); hover for the
   tooltip.
4. **Fill Mail** switches to Send Mail, enters the banker and attaches stacks into the free
   attachment slots, one after another with a short pause. It never
   sends: check the mail and press Send; with more stacks press Fill Mail again after sending.
   - Subject: `NgcFarm <dd.mm.yyyy>`, only when you have not typed one yourself.
   - The summary shows the mail value (all attachments, NgcFarm prices: AH after the cut or vendor).
   - It keeps the attachments already in the mail and fills only the free slots.
   - It stops, changing nothing, when the mail is for someone else, has gold or COD, or an item is
     on the cursor; and it stops when the mailbox is closed.
   - When stacks are left, the next mail is filled right after you send this one (option
     *Fill the next mail after you send one*, on by default).
5. **Take All** (on the banker) takes the items and gold from mail whose subject starts with
   `NgcFarm`, one at a time; COD mail is never touched. It stops on full bags.
   With the switch **Gold only** (under the buttons and on the module page, same setting, off by
   default) it takes only the money, from every mail that has money (any sender, not only NgcFarm
   or Auction House mail), with `TakeInboxMoney`: items stay in the mailbox, mails without money are
   skipped, COD is never paid, full bags do not matter. The game removes a mail once it is empty;
   Mailer never deletes mail. The count next to the switch and on the button follows the mode.
   The switch is locked while Take All runs.
6. Each row shows the item's **NgcFarm value** (AH after the cut or vendor, the price source from
   NgcFarm Options); the total is under the list. Sort by value (Fill Mail then takes the most
   valuable first) or by name.
7. The small red **x** next to an item ignores it: every stack of it leaves the list and Fill Mail
   skips it. The **Ignored** tab (in the frame and on the module page, same data) lists those items,
   also when they are not in your bags; **Restore** brings an item back.

The module page (NgcFarm → Modules → Mailer) has **Mailer** (banker, options), **Items** (the bag
list with values, also away from a mailbox), **Ignored** and **History**: what went to the banker
today, in the last 7 days and in all, one row per day (mails, stacks, value incl. gold), from every
mail sent to the banker by any of your characters. A click on a day lists its mails (time, sender, stacks, value; the
tooltip lists the items). The red x deletes a day or a single mail, **Clear history** deletes all (both ask with a
second click); more than 16 days scroll with the mouse wheel.

Saved data: `NgcFarmDB.modules.mailer` → `chars["Name-Realm"] = {banker, ignored = {[itemID] = {name, link, icon}}}`,
`frameOpen` (the frame reopens with the mailbox when you left it open), `sort`, `refill`, `goldOnly`,
`history` (last 1000 mails to the banker: time, from, to, stacks, items, value, gold).

## Installation

Copy `NgcFarm_Mailer.toc`, `Mailer.lua` and the `Media/` folder (`mailer.tga`, `mailer_logo.tga`)
into `World of Warcraft/_forever_/Interface/AddOns/NgcFarm_Mailer/` (a release zip contains the
folder), next to `NgcFarm`, and restart the game. Updating from 0.5.1 or older: the old
`mailer.tga` and `mailer_logo.tga` next to the TOC can be deleted.

## Repository layout

```
NgcFarm_Mailer.toc, Mailer.lua   the module (one Lua file: data, mailbox frame, module page)
Media/                           textures: mailer.tga (icon), mailer_logo.tga (frame header)
tools/                           tests, texture maker, release builder (not shipped)
release/                         ready-to-install packages (NgcFarm_Mailer-<version>.zip)
```

## Development

- Module API: see NgcFarm's `Core/Modules.lua` (`NgcFarmAPI.RegisterModule`, `DB`, `Open`, `UI`).
- Tests (mocked WoW API): `texlua tools/test_mailer.lua` (or any Lua 5.3/5.4, e.g. Python `lupa`)
- Textures: `python tools/make_icon.py <NgcFarm>/curseforge/logo.png` (the NgcFarm logo with an envelope)
- Release zip: `python tools/build_release.py` → `release/NgcFarm_Mailer-<version>.zip`
