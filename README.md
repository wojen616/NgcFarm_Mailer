# NgcFarm Mailer

An **NgcFarm module** (WoW Forever, Classic client): prepares mail with your farmed items for
your banker and other characters (recipient profiles). It needs the [NgcFarm](../NgcFarm) addon (2.11.0+), which lists it in its
sidebar under **Modules**; values need NgcFarm with `NgcFarmAPI.ItemValue` (API 2). Without this addon NgcFarm simply shows no modules.

## How it works

1. Set up your **recipient profiles** in NgcFarm → Mailer → Recipients: a profile has a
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
   **Per character** (1.4.0) it remembers whether you left it open, where you dragged it (drag the
   logo / title) and **Lock window**; it comes back at the next mailbox, also after /reload or a new
   login. Only the x and the NgcFarm tab count as closing it. **Escape** hides it for this visit
   (the first Escape the Mailer window, the second the mailbox), and like the mailbox closing or
   logging out it is not remembered.
   **Reset position** (Mailer → Options) puts it back beside the mail window; after a resolution or
   UI scale change it is kept on the screen.
3. Frame layout: tabs **Items / Ignored (n)** or **Selected (n)** (and **Finances**, which opens the NgcFarm Finances window when that module is installed), the tab's content, and a fixed panel at the
   bottom: item and stack count, Total and Sort (Items), **Collect All**, **Collect from Alts** and the **Gold only** switch,
   **To:** with the recipient profile ("Banker — Ada Bank"; the full text in the tooltip), **Fill Mail**.
   Each mailbox visit starts with the default profile; your pick stays while the mailbox is open,
   also when you hide the frame. Changing profiles in the settings does not change the pick.
4. **Items** lists what in your bags can be mailed and is not ignored by the picked profile:
   backpack, bag slots (profession bags too), the reagent bag; never the bank. Left out: soulbound,
   quest and conjured items, slots already in the mail. Hover for the tooltip.
   - **Skip for now**: a click on an item's name or row skips it (all its stacks) for the picked
     profile: it stays on the list, grey and struck through, and Fill Mail leaves it out; click again
     to include it. Each profile has its own skips; switching tabs or recipients, bag changes and Fill
     Mail keep them. Closing the Mailer (the window at the mailbox, and the Mailer page if it is open)
     drops them all. Never saved, never added to Selected / Ignored.
   - Item count, stacks and Total count only what Fill Mail would really attach (skipped items not).
   - Total: **AH** (NgcFarm prices, never vendor in their place) and **Vendor** (item sell price), unit price x count;
     "(partial)" when some items have no price (hover for the count and the AH source). **Gold** in the letter is shown apart.
   - **Groups**: Items, Ignored, Selected and the recipient's list in the settings are grouped by the
     game's item class (its localized name; key = class id; order by class id, "Other" last; the
     list's sort inside a group). Items without item data yet sit in "Other" until the data comes.
     A header (arrow, class, number of different items) folds / opens its group; open by default,
     remembered per recipient profile and list (account-wide). Only the view: skips, lists, Fill
     Mail, counts and Total are not changed.
   - **No food/drink** / **No buff consumables** (switches of each recipient profile, off by default):
     these kinds are never sent by Fill Mail, whatever the send mode, also when they are on Selected.
     Buffs: elixirs, flasks, scrolls, potions other than healing / mana / rage, buff food, poisons,
     weapon stones and oils, lures. Send rules do not use profiles, so they are not affected.
5. **Fill Mail** prepares the mail for the picked profile: Send Mail tab, its recipient, stacks into
   the free attachment slots (most valuable first). It never sends: check the mail and press Send.
   - It keeps attachments already in the mail; it never touches gold or COD.
   - It stops, changing nothing, when the mail is for someone else, has gold or COD, or an item is on
     the cursor; and when the mailbox closes.
   - It refuses with a short reason: no recipient, an invalid name, the recipient is the logged-in
     character ("This character"), another realm your realm is not connected to, or a character
     Mailer knows is of the other faction.
   - While it runs the profile cannot be switched, and its recipient and the profile itself cannot be
     changed or deleted. Its Selected / Ignored lists and the skips may change: the waiting stacks
     follow them, and each stack is checked against the current recipient, rules, skips and slot right
     before it is attached. Stacks already in the mail stay there. A send mode change stops it.
   - Subject `NgcFarm <dd.mm.yyyy>` unless you typed one. With stacks left, the next mail is filled
     right after you send (option, on by default), only for the same profile.
6. **Collect All / Collect from Alts** (1.4.0, replaces Take All) work on the logged-in character's
   mailbox, whatever profile is picked. Collect All takes items and gold from every mail that can be
   collected; Collect from Alts only from mail whose sender is exactly one of **My characters**
   (name and realm). With **Gold only** (one setting for the account) only the money; items stay.
   Never: COD mail (it would be paid), GM mail (the game wants you to open it), deleting mail.
   - The tooltips show what would be collected, e.g. "12 messages · 34 items · 18g": items are
     **units** (stack sizes added up), the stacks are in the next line; COD / GM mail is not counted;
     "Loading the mailbox…" while the inbox is not read yet (never a wrong zero).
   - One queue: while either runs, Collect All is **Stop** and Collect from Alts waits; the status
     line shows the mode and progress ("Collecting from alts: 3/12"). Stop sends no new request; the
     one already on its way is waited for ("Stopping…", not clickable), then both buttons are back.
   - One request at a time, confirmed by the mailbox itself (that money or that attachment is gone,
     `C_Mail.IsCommandPending` idle); every step reads the inbox again (indexes move when mail is
     emptied or arrives). Timers only re-check and give up after 3 lost tries.
   - Full bags, a mailbox error or the mailbox closing end it with the reason; a unique item you
     already carry or a refused take leaves that mail (skipped) and goes on.
   - **Result** (Inbox tab, kept until the next run, also after closing the window / reload, per
     character, and one chat line "Mailer: collected 125g 42s 10c, 47 items from 8 messages."):
     gold and items the game confirmed (units and stacks; never your money balance), messages fully /
     partly collected, skipped messages with reasons; interrupted runs say why.
   Collecting and Fill Mail never run at the same time.
7. **Send mode** (per profile, the buttons on top of the Ignored / Selected tab and under Recipients):
   *All except Ignored* sends every mailable item except the Ignored ones; *Selected items only* sends
   only the items on the profile's Selected list (drag an item from the bags onto **+**, or type /
   shift-click an item link or an item ID into the box). Both lists are kept when you switch; an empty
   Selected list sends nothing. Selected shows how many of each item are in your bags (0 = none now,
   red = cannot be mailed); its x removes the item (it does not go to Ignored).
8. On Items, the green **+** ("Add to selected") puts an item on the picked profile's Selected list
   and takes it off Ignored; the red **−** ("Add to ignored") the other way round. Saved, no
   duplicates, the send mode is not changed and a skip stays; dimmed when the item is already on that
   list. The item icon keeps its tooltip. **Ignored** (in the frame and on
   the settings page, same data) lists that profile's ignored items, also those not in your bags;
   **Restore** brings one back for that profile. Unrelated to NgcFarm's farm item exclusions.

9. **Inbox** tab: what Collect All / Collect from Alts would take, the progress, the last result, and
   **expiring mail** (less than 3 days: time left, sender, subject, deleted or returned then). With
   **Mark expiring mail** on (default) those mails get an orange bar and their time left in the
   game's inbox list. No popups.
10. **My characters** (module page tab, account-wide): a character is added when you log in to it
   with the addon enabled (and, once, the characters that sent mail with Mailer before); add others
   by name, remove any. Identity = name + realm (WoW Forever: "First Surname"); Collect from Alts
   never matches a first name alone or the same name on another realm. **Favorite recipients**: the
   button next to "To:" in Send Mail lists them, then your characters; a click only fills in "To:".
11. **Send rules** (module page tab): optional rules item / category (subcategory, e.g. Trade Goods:
   Herb) → recipient, each with on / off and "Keep" (units of each item left in the bags; whole
   stacks are mailed, so at least that many stay). The most specific rule wins (item, subcategory,
   category), then the higher rule; a stack is in one package only. The **preview** shows each
   package: recipient, items, units, stacks, mails, postage (estimate, 30c per item). **Prepare
   mail** fills Send Mail for one package with Fill Mail's checks; you press Send for each mail.

A click on the logo or "NgcFarm Mailer" at the top of the frame opens NgcFarm's main window on the
Mailer settings, for the recipient picked at "To:" (a drag there is not a click).

The module page has **Mailer** (Recipients, options), **Items** and **Ignored** (for the profile
selected under Recipients), **History** (mail sent to your recipients from all characters, per day;
a click on a day lists its mails; the red x deletes a day or a mail, both ask twice) and, with the
NgcFarm Finances module installed, a **Finances** button that opens its window.

`/ngcmailer` prints who Mailer thinks is logged in and the character key it uses; `/ngcmailer senders`
lists the senders in the open mailbox as the game writes them and whether they are on My characters.

Saved data (`NgcFarmDB.modules.mailer`, account-wide):
`recipients = {version, profiles = {[id] = {id, name, character, realm, mode ('ignored' | 'selected'), ignored = {[itemID] = {name, link, icon}}, selected = {…}, origin}},
order, default, nextId, migrated}`, `frameOpen` (1.3, read once), `windows["First-Surname"] = {open, x, y, locked, lastCollect}`,
`characters = {list = {[id] = {name, realm, source, added, seen}}, favorites = {{name, realm}}, seeded}`,
`sendRules = {list = {{id, enabled, kind, itemID | classID, subclassID, to = {name, realm}, keep}}, nextId}`,
`expiryHighlight`, `sort`, `refill`, `goldOnly`,
`history` (last 1000 mails to a recipient: time, from, to, profile, stacks, items, value, gold),
`finance` only on accounts that used Mailer before 1.0.0, until NgcFarm Finances imports it (it then removes
it and leaves `financeMoved`). `chars["Name-Realm"] = {banker, ignored}` is the pre-0.9.0 per-character data,
kept untouched after the migration. Never saved: bags, mail, the profile picked at the open mailbox,
a running Fill Mail or collection.

### Migration from 0.8 (per-character banker)

Versioned and idempotent. All old per-character settings are in the same account file, so they are
merged on the first load of 0.9.0, the logged-in character first: its banker becomes the account's
default (when there is none yet), then the 0.2.0 account settings and the other characters. The same
recipient with the same ignored items is one profile; the same recipient with other ignored items
gets its own profile named after its character ("Banker (Bram)"); ignored lists are never added
together. Each merged character is remembered in `recipients.migrated`: a profile you delete or
rename later is never recreated from old data, also when an older Mailer writes per-character data
again. The old data is not deleted.

## Finances (moved to NgcFarm Finances in 1.0.0)

Mailer no longer records money. Account gold, income, expenses, Auction House mail, transfers between
your characters and the savings goal are in the separate **NgcFarm Finances** module (its own window,
settings and SavedVariables). Its first login imports the old `finance` records from this module's
data once, without duplicates, and then removes them. Without NgcFarm Finances the Finances button is hidden
and Mailer works as before; it only asks NgcFarm Finances (when present) for a recipient's faction, and
only for an exact match on one of your characters.

## Installation

Copy `NgcFarm_Mailer.toc`, the Lua files (`Mailer.lua`, `Characters.lua`, `Collect.lua`, `Rules.lua`, `Panels.lua`) and the `Media/` folder (`mailer.tga`, `mailer_logo.tga`)
into `World of Warcraft/_forever_/Interface/AddOns/NgcFarm_Mailer/` (a release zip contains the
folder), next to `NgcFarm`, and restart the game. Updating from 0.5.1 or older: the old
`mailer.tga` and `mailer_logo.tga` next to the TOC can be deleted. Updating from 0.9.x or older:
`Finance.lua` and `FinanceUI.lua` are no longer used and can be deleted.

## Repository layout

```
NgcFarm_Mailer.toc, Mailer.lua   the module: data, mailbox frame, module page
Characters.lua                   My characters, favorite recipients
Collect.lua                      Collect All / from Alts (one queue, Stop), summaries, expiring mail
Rules.lua                        send rules and the package plan
Panels.lua                       Inbox tab, inbox marks, favorites button, My characters / Send rules pages
Media/                           textures: mailer.tga (icon), mailer_logo.tga (frame header)
tools/                           tests, texture maker, release builder (not shipped)
release/                         ready-to-install packages (NgcFarm_Mailer-<version>.zip)
```

## Development

- Module API: see NgcFarm's `Core/Modules.lua` (`NgcFarmAPI.RegisterModule`, `DB`, `Open`, `UI`).
- Tests (mocked WoW API): `tools/test_mailer.lua`, `tools/test_profiles.lua`, `tools/test_send_mode.lua`, `tools/test_temp_skip.lua`, `tools/test_groups.lua`, `tools/test_collect.lua`, run from the repository root with any Lua 5.3+ (e.g. Python `lupa`)
- Textures: `python tools/make_icon.py <NgcFarm>/curseforge/logo.png` (the NgcFarm logo with an envelope)
- Release zip: `python tools/build_release.py` → `release/NgcFarm_Mailer-<version>.zip`
