# NgcFarm Mailer

An **NgcFarm module** (WoW Forever, Classic client): prepares mail with your farmed items for
your banker and other characters (recipient profiles). It needs the [NgcFarm](../NgcFarm) addon (2.11.0+), which lists it in its
sidebar under **Modules**; values need NgcFarm with `NgcFarmAPI.ItemValue` (API 2). Without this addon NgcFarm simply shows no modules.

## How it works

1. Set up your **recipient profiles** in NgcFarm → Modules → Mailer → Recipients: a profile has a
   name ("Banker", "Alchemy", "Tailor"…), the character it mails to and its own ignored items.
   Character: `Name`, or `Name-Realm` for another realm; on WoW Forever the full name with the
   surname (`First Surname`). **+** adds a profile ("Alt 1", "Alt 2"…, rename it), **Set as default**
   picks the one the mailbox starts with, **Delete profile** asks with a second click (the last
   profile cannot be deleted). Several profiles may mail the same character. More than six profiles:
   page the tabs with **<** **>** or the mouse wheel.
   **Settings are shared across characters on this account**: set them up once, every character of
   this WoW account on this computer sees the same profiles (no sync between computers).
2. At a mailbox, click the NgcFarm tab on the right edge of the mail window. The **Mailer frame**
   opens beside the mailbox, the same size as it (right, or left without room). It closes with the
   mailbox. Right-click the tab to open the Mailer page in NgcFarm.
3. Frame layout: tabs **Items / Ignored (n) / Finances**, the tab's content, and a fixed panel at the
   bottom: item and stack count, Total and Sort (Items), **Take All** with the **Gold only** switch,
   **To:** with the recipient profile ("Banker — Ada Bank"; the full text in the tooltip), **Fill Mail**.
   Each mailbox visit starts with the default profile; your pick stays while the mailbox is open,
   also when you hide the frame. Changing profiles in the settings does not change the pick.
4. **Items** lists what in your bags can be mailed and is not ignored by the picked profile:
   backpack, bag slots (profession bags too), the reagent bag; never the bank. Left out: soulbound,
   quest and conjured items, slots already in the mail. Hover for the tooltip.
5. **Fill Mail** prepares the mail for the picked profile: Send Mail tab, its recipient, stacks into
   the free attachment slots (most valuable first). It never sends: check the mail and press Send.
   - It keeps attachments already in the mail; it never touches gold or COD.
   - It stops, changing nothing, when the mail is for someone else, has gold or COD, or an item is on
     the cursor; and when the mailbox closes.
   - It refuses with a short reason: no recipient, an invalid name, the recipient is the logged-in
     character ("This character"), another realm your realm is not connected to, or a character
     Mailer knows is of the other faction.
   - While it runs the profile cannot be switched, and its recipient, ignored items and the profile
     itself cannot be changed or deleted.
   - Subject `NgcFarm <dd.mm.yyyy>` unless you typed one. With stacks left, the next mail is filled
     right after you send (option, on by default), only for the same profile.
6. **Take All** works on the logged-in character's mailbox, whatever profile is picked: items and
   gold from mail with the `NgcFarm` subject; COD mail is never touched. With **Gold only** (one
   setting for the account) it takes only the money, from every mail that has money; items stay in
   the mailbox, COD is never paid. Take All and Fill Mail never run at the same time.
7. **Send mode** (per profile, the buttons on top of the Ignored / Selected tab and under Recipients):
   *All except ignored* sends every mailable item except the Ignored ones; *Selected items only* sends
   only the items on the profile's Selected list (drag an item from the bags onto **+**, or type /
   shift-click an item link or an item ID into the box). Both lists are kept when you switch; an empty
   Selected list sends nothing. Selected shows how many of each item are in your bags (0 = none now,
   red = cannot be mailed); its x removes the item (it does not go to Ignored).
8. The small red **x** on Items ignores an item for the picked profile (or, in Selected mode, takes it
   off Selected); **Ignored** (in the frame and on
   the settings page, same data) lists that profile's ignored items, also those not in your bags;
   **Restore** brings one back for that profile. Unrelated to NgcFarm's farm item exclusions.

The module page has **Mailer** (Recipients, options), **Items** and **Ignored** (for the profile
selected under Recipients), **History** (mail sent to your recipients from all characters, per day;
a click on a day lists its mails; the red x deletes a day or a mail, both ask twice) and **Finances**.

`/ngcmailer` prints who Mailer thinks is logged in and the character key it uses.

Saved data (`NgcFarmDB.modules.mailer`, account-wide):
`recipients = {version, profiles = {[id] = {id, name, character, realm, mode ('ignored' | 'selected'), ignored = {[itemID] = {name, link, icon}}, selected = {…}, origin}},
order, default, nextId, migrated}`, `frameOpen`, `sort`, `refill`, `goldOnly`,
`history` (last 1000 mails to a recipient: time, from, to, profile, stacks, items, value, gold),
`finance` (schema 1, per character: `chars["First-Surname" or "Name-Realm"] = {since, realm, faction, seq, tx, days, goal}`;
`ahSenders`, `names`, `ui`). `chars["Name-Realm"] = {banker, ignored}` is the pre-0.9.0 per-character data,
kept untouched after the migration. Never saved: bags, mail, the profile picked at the open mailbox,
a running Fill Mail or Take All.

### Migration from 0.8 (per-character banker)

Versioned and idempotent. All old per-character settings are in the same account file, so they are
merged on the first load of 0.9.0, the logged-in character first: its banker becomes the account's
default (when there is none yet), then the 0.2.0 account settings and the other characters. The same
recipient with the same ignored items is one profile; the same recipient with other ignored items
gets its own profile named after its character ("Banker (Bram)"); ignored lists are never added
together. Each merged character is remembered in `recipients.migrated`: a profile you delete or
rename later is never recreated from old data, also when an older Mailer writes per-character data
again. The old data is not deleted.

Finances: records were kept as "Name-<realm>", which on WoW Forever (no realms) was "Ada-" for both
"Ada Stone" and "Ada Bank". Such a record moves to the new key of one character only: the first to
log in with that first name, unless a profile names another character with that first name (then only
that one). Old operations are never split or copied.

## Finances (banker statistics)

The **Finances** tab (in the mailbox frame, which grows for it and goes back to its compact size on the other tabs, and on the module page) answers: how
much gold did I take from mail, how much of it came from Auction House sales, how does it change, what
sells best, how often do auctions come back, and what can I roughly expect.

**What is recorded.** Money you take from mail from the first login with 0.8.0 on: with Take All,
Gold only, the game's mail window or another addon, as long as it goes through the game's take
functions. A take counts once your money went up by its amount and the mail left the inbox. Nothing is
recorded from reading the inbox, and older mail is never imported. Not recorded: mail taken before
that date, while the addon was off, or on characters without Mailer.

**Metrics** (all amounts in copper, shown as gold / silver / copper):
- *Gold taken from mail*: all money taken in the period, every source.
- *AH sales*: money from recognised "auction sold" mail, exactly as the game paid it (sale price minus
  the AH cut plus your deposit back). Revenue, not profit: the cost of the items is unknown.
- *Units sold*: from the auction invoice; unknown quantities are not guessed.
- *AH per full day*: AH sales of the full days in the period / their number (a full day: after the
  first, partial day of collection and before today).
- *Vs previous period*: the same span right before, cut at the same time of day (Range: the same
  number of whole days before). No percentage from zero; none when that time is before collection.
- *Top items*: total, units, price per unit = sum of the sales with a known quantity / their units
  (weighted), share of AH sales. Sales without an item: "not assigned to an item".
- *Auctions back*: recognised expired and cancelled auctions, counted when their items are taken.
  Not a sell-through rate (the listings themselves are not tracked).
- *Forecast*: average AH sales of up to 28 full days (at least 7), days without sales as 0, times 7 and
  30; transfers and unknown money left out. With 2+ whole weeks the weakest and best week are shown.
- *Goal*: optional, this character's AH sales in the calendar week (Mon–Sun) or month: done, left,
  needed per day.
- Days and hours are realm (server) time; charts use when the mail was taken (the game does not say
  when an auction sold).

**Kinds**: AH sale, AH bid refund, COD payment, returned mail, system mail, player mail, transfer (your
own characters that used Mailer on this account), unknown source, expired / cancelled auction. In the
full history, unknown / player / system mail can be marked as transfer or other income (undo
restores it; the original record stays).

## Installation

Copy `NgcFarm_Mailer.toc`, `Mailer.lua`, `Finance.lua`, `FinanceUI.lua` and the `Media/` folder (`mailer.tga`, `mailer_logo.tga`)
into `World of Warcraft/_forever_/Interface/AddOns/NgcFarm_Mailer/` (a release zip contains the
folder), next to `NgcFarm`, and restart the game. Updating from 0.5.1 or older: the old
`mailer.tga` and `mailer_logo.tga` next to the TOC can be deleted.

## Repository layout

```
NgcFarm_Mailer.toc, Mailer.lua   the module: data, mailbox frame, module page
Finance.lua, FinanceUI.lua       Finances: recording and reports; the panel
Media/                           textures: mailer.tga (icon), mailer_logo.tga (frame header)
tools/                           tests, texture maker, release builder (not shipped)
release/                         ready-to-install packages (NgcFarm_Mailer-<version>.zip)
```

## Development

- Module API: see NgcFarm's `Core/Modules.lua` (`NgcFarmAPI.RegisterModule`, `DB`, `Open`, `UI`).
- Tests (mocked WoW API): `tools/test_mailer.lua`, `tools/test_profiles.lua`, `tools/test_send_mode.lua`, `tools/test_finance.lua`, run from the repository root with any Lua 5.3+ (e.g. Python `lupa`)
- Textures: `python tools/make_icon.py <NgcFarm>/curseforge/logo.png` (the NgcFarm logo with an envelope)
- Release zip: `python tools/build_release.py` → `release/NgcFarm_Mailer-<version>.zip`
