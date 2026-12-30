# NgcFarm Mailer changelog

## 1.6.2 — Tooltips (2026-12-30)
- Total distinguishes item types, units, stacks and available attachment slots. Shift refreshes current amounts. Fill Mail explains draft restrictions before a click.

## 1.6.1 — Escape no longer keeps the window closed (2026-12-27)
- Leaving the mailbox with Escape was saved as closing the Mailer window, so it did not come back at
  the next mailbox. Escape now only hides it for this visit; the x and the NgcFarm tab still close
  it for good (per character). A window saved as closed before has to be opened once with the tab.

## 1.6.0 — No food/drink, No buff consumables (2026-12-27)
- Two switches per recipient profile (Mailer → Recipients), off by default: **No food/drink** and
  **No buff consumables**. Fill Mail never attaches those kinds for that profile, whatever the send
  mode, also when the item is on Selected. The lists themselves are not changed.
- Buff consumables: elixirs, flasks, scrolls, potions other than healing / mana / rage, buff food
  (Well Fed), poisons, sharpening stones, weightstones, weapon oils, lures, Juju and similar buffs.
- Items kept back are left out of Items and Total; the summary says how many. Send rules (Prepare
  mail) do not use profiles and are not changed.

## 1.5.2 — Clearer texts (2026-12-21)
- Consistent list names: *Add to Selected* / *Add to Ignored*, *All except Ignored*; the tooltips
  say what the + / - do to the other list.
- One path style: *NgcFarm → Mailer → My characters* (was also *Mailer → ...* and *NgcFarm → Modules → ...*).
- Shorter help text, History note and lock note on the Mailer page; empty History says *Nothing sent
  yet* (not only to the banker). TOC note names collecting mail. No behaviour changes.

## 1.5.1 — NgcFarm Finances name (2026-12-20)
- The finances module is now called **NgcFarm Finances** (folder `NgcFarm_Finances`, 1.3.0): the
  Finances button tooltip and the TOC note use the new name. Nothing else changes (it is found
  through `NgcFinancesAPI`, as before).
- MIT license (LICENSE) and a GitHub release built for every commit on main.

## 1.5.0 — Shorter tooltips (2026-12-10)
- **Total**: items and stacks, AH, Vendor, Gold and missing prices at once; units, price sources,
  "before the AH cut" and what Gold means **under Shift** ("Shift: details"; Shift redraws it).
- **Collect All / from Alts**: what it collects and the summary at once; skipped mail (COD, GM),
  mail still on the server, My characters and "COD is never paid" under Shift. The units line is
  gone (the summary already counts items).
- Shorter: Stop, + / - (Add to selected / ignored), Sort, Finances.

## 1.4.2 — Total with AH, Vendor and Gold (2026-12-07)
- The Items **Total** line shows two sums for the same items as before (what Fill Mail would attach,
  skipped items left out): **AH** and **Vendor**, each unit price x count. AH prices come from
  NgcFarm's price mechanism (the source chosen in its Options, with its AH fallback); a missing AH
  price is never replaced by the vendor price. Vendor prices: the item's sell price from item data.
  An item without a price is not counted as 0: the sum is marked "(partial)", or "no price" when
  nothing is priced. **Gold** typed into the Send Mail letter is shown apart, never added to AH or
  Vendor. Hover the line: units and stacks, items without an AH / vendor price, the AH source.
  The line stays left of "Sort: value" (its width measured by the client); when it does not fit
  (narrow window, wider font) the parts move to a second line and the panel grows. Collecting and
  sending are unchanged.

## 1.4.1 — Gold only switch layout (2026-12-07)
- The **Gold only** switch no longer covers its label and the label no longer wraps or gets cut: the
  label sits right of the switch with a gap, on one line, as wide as the client measures the text
  (font and UI scale included). Without room in the Collect row (narrow mail window, wider font) the
  switch moves, with its label, to a row of its own below the buttons; the bottom panel grows and
  "To:" / Fill Mail move down. The Collect buttons grow when their text (Stopping…) needs it, and
  "To:" is measured the same way. The **Mark expiring** switch on the Inbox tab is placed the same
  way (label measured, the first text line ends before the switch). Presentation only: the filter
  and its saved setting are unchanged.

## 1.4.0 — Collect All / from Alts, window memory, My characters, send rules (2026-12-07)
- **Window per character**: open / closed, position and **Lock window** are remembered for each
  character (`windows[key]`) and restored at the next mailbox, after /reload and a new login. Only a
  close you chose counts: the x, the NgcFarm tab, or **Escape** (the first Escape closes the Mailer
  window, the second the mailbox; out of combat). The mailbox closing or logging out never saves
  "closed". Drag the logo / title to move it (unlocked; locked: the mail window moves as before).
  **Reset position** puts it back beside the mail window; the position is kept on the screen after a
  resolution / UI scale change (the saved value stays). The 1.3 account-wide `frameOpen` is the
  starting value for each character.
- **Collect All** (replaces Take All: every mail that can be collected, not only NgcFarm subjects)
  and **Collect from Alts** (only mail whose sender is exactly one of My characters). One queue:
  while either runs, Collect All is **Stop** and Collect from Alts is disabled; the status line shows
  mode and progress ("Collecting from alts: 3/12"). Stop: no new request; the one on its way is
  waited for ("Stopping…", not clickable), then both buttons are idle again. One request at a time,
  confirmed only when the inbox shows that money / attachment gone (and `C_Mail.IsCommandPending` is
  idle); each step reads the inbox again from the last mail (index changes, new mail, server
  updates). Timers re-check and give up (3 lost tries), they never decide what was collected.
  COD and GM mail are skipped, nothing is deleted. Full bags, a mailbox error and the mailbox closing
  end the run with the reason; a unique item you already carry or a refused take skips that mail.
  Gold only still applies (both modes).
- **Summaries before collecting** in the button tooltips: "12 messages · 34 items · 18g", items =
  units (stacks in the next line), COD / GM not counted, "Loading the mailbox…" instead of a zero.
- **Result after collecting**: Inbox tab (and the status line): mode, gold and items the game
  confirmed (units across stacks; never the money balance), messages fully / partly collected,
  skipped messages with reasons, interrupted runs with the reason; empty lines left out. Kept until
  the next run (also after closing the window and /reload, per character). One chat line:
  "Mailer: collected 125g 42s 10c, 47 items from 8 messages." No popup.
- **My characters** (page tab): this character on login (and, once, the characters that sent mail
  with Mailer, from the history), add / remove by hand; account-wide; identity = name + realm.
  **Favorite recipients** and the favorites button next to "To:" in Send Mail (favorites, then your
  characters; a click only fills in the recipient). `/ngcmailer senders` shows how the game writes
  the senders in your mailbox.
- **Expiring mail**: under 3 days, listed on the Inbox tab with time left and count; marked in the
  game's inbox list (orange bar, time left) with **Mark expiring mail** (Options / Inbox tab, on by
  default). No popups.
- **Send rules** (page tab): item / category / subcategory → recipient, on / off, Keep (units per
  item, whole stacks only). Deterministic: item before subcategory before category, then list order;
  a stack goes to one package only. Preview per recipient (items, units, stacks, mails, postage
  estimate); **Prepare mail** fills Send Mail with Fill Mail's checks; you press Send.
- Code split: `Characters.lua`, `Collect.lua`, `Rules.lua`, `Panels.lua`. Tests: `tools/test_collect.lua`
  (18); Take All tests in `test_mailer.lua` rewritten for Collect All.

## 1.3.0 — Item groups, settings from the header (2026-12-05)
- **Groups by item class** on every item list: Items, Ignored / Selected (frame and page) and the
  recipient's list under Recipients. Class and name come from the game (`C_Item.GetItemInfoInstant`
  and `C_Item.GetItemClassInfo` in WoW Forever, the old globals as fallback); grouped by class id,
  shown by its localized name; stable order (class id, "Other" last); the current sort inside each
  group. No item data yet: "Other", the data is requested and the item moves to its class when it
  arrives (no choice is reset). Empty groups are not shown.
- **Collapsible headers**: arrow, class name, number of different items. A click folds / opens the
  group; open by default; remembered per recipient profile and list type (`groups` in the account
  settings), kept through bag, price and item-data refreshes. Folding is only the view: skips,
  Selected / Ignored, Fill Mail, counts and Total stay as they are. Scroll range follows the rows.
  Headers carry no item controls; row clicks, + / −, x / Restore and icons never fold a group.
- **Logo and "NgcFarm Mailer"** at the top of the frame: one button opening NgcFarm's main window on
  the Mailer settings (Recipients) for the profile picked at "To:"; soft highlight, tooltip "Open
  Mailer settings". A drag there moves the mail window when it can be moved and never counts as a
  click. The close button is unchanged.

## 1.2.0 — Skip for now, + / − on Items (2026-12-05)
- **Temporary skip**: on Items, a click on an item's name or row skips that item id (every stack)
  for the current recipient profile. It stays listed, grey and struck through; a second click
  includes it again. Tooltips: "Click to skip until this window is closed." / "Click to include
  again." Each profile keeps its own skips; tab switches, bag refreshes, Fill Mail and switching
  recipients keep them. Closing the Mailer (the window at the mailbox, and the Mailer page when it
  is open) drops all of them. Never saved (no SavedVariables, not on Selected / Ignored).
- **Green + / red −** at the right of each Items row replace the red x: "Add to selected" puts the
  item id on Selected and takes it off Ignored, "Add to ignored" the other way round; saved for the
  profile, no duplicates, the send mode is not changed, a skip stays. Already on that list: the
  pictogram is dimmed and does nothing. The x on Selected and Restore on Ignored are unchanged.
- Clicks are separate: row/name = skip only, + / − = list only, the icon keeps its tooltip and does
  nothing on click.
- Item count, stacks and Total count only what Fill Mail would attach (skipped items left out).
- **Fill Mail**: skips are left out in both send modes. Its profile's lists may now change while it
  runs (before: locked): the waiting queue is made again, and right before each attachment the
  recipient, send mode, live lists, skips and slot are checked again. Stacks already in the mail
  are never removed. A send mode change still stops it.
- Reused list rows reset their look (no strike or grey carried over to another item).

## 1.1.0 — Session window shortcut (2026-12-04)
- **Shortcut** for NgcFarm 3.4's session window ("Mailer — Open mailer"): at a mailbox it opens the
  Mailer window beside it, elsewhere the Mailer page (recipients, items, history); it never fills or
  sends mail. TOC fields `X-NgcFarm-Module: mailer`, `X-NgcFarm-Name`, `X-NgcFarm-Action`. Older NgcFarm
  versions ignore both.

## 1.0.0 — Finances moved to NgcFinances (2026-12-04)
- **Finances removed from Mailer**: the Finances tab (mailbox frame and module page), its recording
  (`Finance.lua`) and panel (`FinanceUI.lua`) are gone; Mailer records no money, so one gold change is
  never recorded twice. The new **NgcFinances** module owns account-wide finances and imports the old
  `finance` records once on its first login (then removes them).
- A small **Finances** button (frame and page) opens the NgcFinances window; it is hidden when
  NgcFinances is not installed. An error inside NgcFinances never breaks Mailer.
- The frame keeps the mail window's size on every tab (the Finances size and placement code is gone).
- Recipient faction check: from `NgcFinancesAPI.FindCharacter` (optional), only for an exact match.
  Includes 0.10.0 (send mode), which was never released on its own.

## 0.10.0 — Send mode: selected items only (2026-12-04)
- **Send mode** per recipient profile: *All except ignored* (as before: every mailable item except
  Ignored) or *Selected items only* (only the item ids on the profile's Selected list). Profiles from
  0.9.0 keep *All except ignored*. Settings stay account-wide.
- Each profile has two independent lists, **Ignored** and **Selected**, by item id without duplicates.
  Switching the mode changes neither list; only the list of the mode works.
- The rule tab follows the mode: **Ignored (N)** or **Selected (N)**, with the two mode buttons on
  top (mailbox frame: for the profile at "To:"; settings → Recipients: for the profile selected
  there). In Selected mode: add an item by dragging it from the bags onto **+** (or onto the box), or by
  an item link (shift-click into the box) or an item ID. The list shows icon, name and how many are in
  the bags now (0 when none: it stays on the list and goes again once you have it; red: in the bags
  but cannot be mailed). The x removes it from Selected; it does not go to Ignored.
- Items stays the preview of what Fill Mail sends. Its x ignores the item (All except ignored) or takes
  it off Selected (Selected items only); the tooltip says which. An empty Selected list sends nothing:
  "Add items to choose what to send."
- **Fill Mail** uses the picked profile's mode. Before each attachment it checks the slot again (same
  item, not locked, allowed by the rule, mailable). Changing the mode of the profile Fill Mail is
  working for stops it; changing its mode or lists drops a planned refill. Count, stacks and value
  follow the active rule. Take All and Gold only are unchanged.

## 0.9.0 — Recipient profiles, account-wide settings (2026-12-04)
- **Recipient profiles** instead of one banker: each has a lasting id (`p1`, `p2`…, never reused and
  independent of its name and place), a name ("Banker", "Alchemy"…), a recipient character and its
  own ignored items. Several profiles may name the same character. One profile is the default.
- **Account-wide**: profiles, recipients, ignored items, the default, Gold only and the other options
  live once in `NgcFarmDB.modules.mailer` (NgcFarm's account SavedVariables) and are the same on every
  character of this WoW account on this computer (no sync between computers or clients running at
  the same time). Not saved: bags, mail, the profile picked at the open mailbox, running Fill Mail /
  Take All. Settings page: "Settings are shared across characters on this account."
- **Mailer frame**: tabs Items / Ignored (n) / Finances right under the header; a fixed bottom panel
  (item and stack count, Total and Sort on Items; Take All + Gold only; "To:" with the recipient
  dropdown; Fill Mail). The list ends above the panel. The dropdown shows "Profile — Character",
  cut to its width, the full text in its tooltip. Every mailbox visit starts with the default; the pick
  stays while the mailbox is open (also when the frame is hidden). Switching refreshes Items, Ignored,
  the count and the sums at once. Finances keeps its big size and gives it back on the other tabs.
- **Settings → Recipients**: profile tabs (paged with < > past six) and **+** (new profiles "Alt 1",
  "Alt 2"…), Profile name, Character, Set as default, Delete profile (click twice; never the last one;
  the default deleted: the first profile becomes the default), "Ignored items for this recipient".
- **Ignored per profile**: the red x and Restore change only the picked profile (by item id, also for
  items not in the bags). The Ignored tab and the settings list are the same data. Not related to
  NgcFarm's farm item exclusions.
- **Fill Mail** uses the picked profile's recipient and ignored items, as a snapshot: while it runs
  the profile cannot be switched and its recipient, ignored items or the profile itself cannot be
  changed or deleted; a delayed step of an older run does nothing; closing the mailbox stops it.
  Short messages for no recipient, an invalid name, this character, another realm the client does
  not connect to (`GetAutoCompleteRealms`), or a recipient Mailer knows is of the other faction.
  A mail started for someone else, gold or COD: it stops and changes nothing (as before). The refill
  after a send runs only for the profile it was prepared for.
- **Recipients are unambiguous**: a name without a realm keeps the realm it was entered on (never the
  realm of whoever is logged in later). WoW Forever has no realms: "First Surname" (or "First-Surname")
  is the full name. A profile naming the logged-in character stays, is marked "This character" and
  Fill Mail explains why it does nothing; the default is not changed.
- **Character key** (history, finances): "First-Surname" on WoW Forever (from `UnitFullName` /
  `UnitName` / the player GUID), "Name-Realm" on realm servers. Before, WoW Forever gave "Ada-" to
  both "Ada Stone" and "Ada Bank". `/ngcmailer` prints the key Mailer uses.
- **Migration** (versioned, idempotent): every old per-character banker + ignored list (and the 0.2.0
  account one) is merged once: the logged-in character first (its banker becomes the default when the
  account has none), then the others. The same recipient with the same ignored items merges; the same
  recipient with other ignored items becomes its own profile, named after its character ("Banker
  (Bram)"); ignored lists are never added together. Each merged character is remembered, so old
  data never brings back a deleted or renamed profile. The old data stays untouched in `chars`.
- **Finances** stays per character and is never assigned to a recipient profile. An old record under
  a key like "Ada-" moves to the new key of one character only: the first to log in with that first
  name, unless a profile names another character with that first name (then only that one, usually
  the banker). Old operations are never split or copied. No new account-wide view.
- Take All and Gold only work on the logged-in character's mailbox whatever profile is picked; Gold
  only stays one setting, not per profile.

## 0.8.2 — Gold only tooltip (2026-11-29)
- The Gold only tooltip reads "Collect gold. Leave items in the mailbox." (same wording as NgcFarm 2.18.0).

## 0.8.1 — Finances fixes (2026-11-29)
- The Mailer frame always gets its compact size and place beside the mailbox back when you leave
  Finances: on Items / Ignored, when you close the frame and when the mailbox closes (it then reopens
  compact on Items). One function sets the frame's size and place from the open tab alone, on every
  switch; nothing about the size is saved. An error inside the Finances panel can no longer stop it.
  The compact size ignores a mail window that reports an odd size.
- Finances is taller (1000 x 790, less on a small screen, measured in the frame's own units so the UI
  scale counts), so the Recent card fits; it never reaches past the bottom (it shrinks, or hides
  below its header). The status line sits inside the frame.
- Item icons in Top sales / Auctions back: an auction invoice only names the item, and the game
  resolves names only for cached items. Mailer now learns name -> item id from your bags, mail
  attachments, items sent to the banker and ignored items (asking the server for their data and
  refreshing when it arrives), keeps it in `finance.names`, and shows icons by item id.
- No data: one short line ("Take mail to start collecting statistics."); the longer note moved to
  "About this data".

## 0.8.0 — Finances (2026-11-29)
- New tab **Finances** (mailbox frame and module page) for the banker: money taken from mail, Auction
  House sales, auctions that came back, a forecast and a revenue goal. The mailbox frame widens to
  1000 x 660 for it (less on a small screen, centred when there is no room beside the mailbox) and
  goes back to the mail window's size on Items / Ignored. Below 820 px the panel shows charts or
  details with a switch instead of squeezing two columns.
- **Recording** (`Finance.lua`): every take through the game's functions (`TakeInboxMoney`,
  `AutoLootMailItem`, `TakeInboxItem`; so Take All, Gold only, the game's mail window and other addons)
  is read before the mail can change and recorded only when confirmed: the character's money went up
  by its amount **and** one mail with exactly the same sender, subject, money and attachments left the
  inbox (money alone only while the inbox cannot be read). Unconfirmed takes are dropped after 30 s.
  A second click / retry on the same mail is dropped; identical real sales each count. Mail indexes
  are never used as identities; reading the inbox records nothing; old mail is never imported.
- **Kinds**: AH sale (auction invoice, or Auction House system mail with the client's own
  "Auction successful" subject), transfer (mail from your own characters that used Mailer on this
  account), other inflows (AH bid refund, COD payment, returned mail, system mail, other players),
  unknown source, expired and cancelled auctions (counted when their items are taken). Unknown,
  player and system mail can be marked as transfer or other income; the original kind stays and the
  marking can be undone.
- AH amounts are what the mail paid (sale price minus the AH cut plus the deposit back, settled by the
  game); with an invoice the sale price, cut and deposit are kept too. Item and quantity only from the
  invoice or an exact item-name subject; otherwise "not assigned to an item". Revenue, never "profit".
- **Panel**: Today (by hour) / 7 days / 30 days (rolling, today included) / Range (by day, by week
  above 62 days); this character or all characters of the realm and faction; five tiles (gold taken,
  AH sales, units sold, AH per full day, vs the same span before cut at the same time of day); chart
  (AH or all money stacked by source, bars or running total, compare with the previous period;
  faint columns before data collection, a dimmed bar for today); top items (units, total, weighted
  price per unit, share; sort by amount or units) and auctions back; summary, forecast (needs 7 full
  days, average of up to 28 full days, AH only), goal (calendar week or month), recent operations and a
  full history with filters (kind, item, period) and details with the data source.
- Realm (server) time for days and hours (game clock against the server clock); local time only when
  the client has no game clock. Data starts at the first login with 0.8.0 ("data since").
- Saved in `NgcFarmDB.modules.mailer.finance` (schema 1; copper as integers): per character the
  operations (90 days), daily totals (400 days) and the goal; panel options account-wide. Banker,
  ignored items, Gold only, the send history and the other options are not touched.
- Fill Mail, Take All, Gold only and ignored items are unchanged. No change in NgcFarm needed.

## 0.7.0 — Take All: Gold only (2026-11-29)
- The two Auction House filters of 0.6.0 (never released) are gone, with their mail recognition
  and settings (`takeAH`, `takeExpired`, `ahSenders` are cleared; they do not turn Gold only on).
- New switch **Gold only** next to Take All (mailbox frame and module page, same account-wide
  setting `goldOnly`, off by default). On: Take All takes only the money (`TakeInboxMoney`) from
  every mail that has money, any sender; items stay in the mailbox, mails without money are
  skipped, COD is never paid, full bags do not stop it. Off: Take All as before (NgcFarm mail,
  items and gold). Tooltip: "Collect money only. Leave items in the mailbox."
- The count on Take All and next to the switch follows the mode ("No mail with money." when there
  is none). Every take checks its mail again (indexes move); a closed mailbox stops it; money that
  does not come stops after 3 tries. The switch is locked while Take All runs.
- Fill Mail, the item list and ignored items are unchanged. No change in NgcFarm needed.

## 0.6.0 — Take All: Auction House filters (2026-11-29, not released; replaced by 0.7.0)
- Two switches next to Take All (mailbox frame and module page, same account-wide setting, both
  off by default, so nothing changes until you turn one on):
  - **AH mail only**: Take All takes recognised mail from the Alliance and Horde Auction House
    (sold, bought, outbid, expired, cancelled) instead of NgcFarm mail;
  - **Expired auctions only**: only the items of auctions that expired unsold, from a recognised
    Auction House (cancelled auctions, purchases, sale gold and player mail stay);
  - both: expired auctions from the Alliance or Horde Auction House only.
- Recognition uses the client's own (localised) AH subject strings, system-mail flags (no Reply,
  not returned, not GM), the sender (English AH names, or names learned from auction invoices on
  other languages) and whether the contents fit (expired = items, no gold, no invoice). Mail that
  is not recognised for sure stays in the inbox; nothing is deleted and COD is never paid.
- The Take All count follows the filters; with no match the frame says "No mail matches the
  filters." Every take checks its mail again (indexes move when mail is emptied or arrives);
  full bags, a closed mailbox and no answer stop it as before. The switches are locked while
  Take All runs.
- Fill Mail, the item list and ignored items are unchanged. No change in NgcFarm needed.

## 0.5.3 — performance (2026-11-25)
- Bag and item-data events (BAG_UPDATE comes with every loot while farming) refresh the Mailer
  only while its mailbox window or its NgcFarm page is on screen. Before, once the module page had
  been opened, every burst of bag changes rebuilt its lists in the background. The page catches up
  when it is shown again. Works with NgcFarm 2.11.0 and newer.

## 0.5.2 (2026-11-25)
- Folder structure: the textures (mailer.tga, mailer_logo.tga) moved to `Media/`; the TOC icon,
  the module/tab icon and the frame header point there. Same as NgcFarm 2.11.1 (Core/, Data/,
  UI/, Media/); works with NgcFarm 2.11.0 and 2.11.1. Nothing else changed.
- Updating: the old mailer.tga and mailer_logo.tga next to the TOC can be deleted.

## 0.5.1 — bugfix (2026-11-25)
- Fill Mail and Take All were slow since 0.3.0: each stack waited for a confirming event and
  often for the 2 s timeout. Fill Mail now attaches stack after stack with a short pause (an
  attachment counts when the cursor is empty after the click; used slots are remembered, so a slot
  is never clicked twice). Take All moves on at the first event or a short re-check of the inbox
  (every 0.15 s); only 2 s without any change counts as no answer.
- No full bag rescan on every event while Fill Mail / Take All run; a slot's tooltip (bound or not)
  is read once per slot content instead of on every refresh.

## 0.5.0 — milestone (2026-11-25)
First milestone release, for NgcFarm 2.11.0. Everything from 0.1–0.4.3: the Mailer frame at the
mailbox (Items with NgcFarm values, Ignored, Fill Mail with refill after send, Take All on the
banker), the module page (banker per character, options, Items, Ignored, History with per-day
and per-mail deletion), subject "NgcFarm <date>", mail value in the summary.

## 0.4.3 (2026-11-25)
- History: a click on a day lists its mails (time, sender, stacks, value; tooltip with the items);
  each mail has its own red x (click twice).

## 0.4.2 (2026-11-25)
- History: delete a day (red x, click twice) or the whole history (Clear history, click twice);
  more than 16 days scroll with the mouse wheel.

## 0.4.1 (2026-11-25)
- Banker names may have spaces (WoW Forever, e.g. "Nix Bank"); repeated spaces become one.

## 0.4.0 (2026-11-25)
- Fill the next mail after a send: when stacks are left, Fill Mail runs again after you send a
  Mailer mail (option on the module page, on by default). It still never sends.
- Take All (on the banker): items and gold from mail whose subject starts with "NgcFarm", one take
  per confirmation (inbox / bag / money events); COD mail is never touched; stops on full bags, a
  closed mailbox or no answer.
- Values: NgcFarm value per item row (and in the tooltip), the total under the list, sort by value
  (default; Fill Mail takes the most valuable first) or by name.
- Module page: Items tab (the bag list, values and red x away from a mailbox) and History tab
  (today / 7 days / all, one row per day: mails, stacks, value incl. gold), from every mail sent
  to the banker, all characters (last 1000 kept).

## 0.3.3 (2026-11-25)
- The Fill Mail summary shows the mail value: every attachment priced the way NgcFarm prices
  items (needs NgcFarm with NgcFarmAPI.ItemValue); items without a price are counted.

## 0.3.2 (2026-11-25)
- Fill Mail writes the subject "NgcFarm <dd.mm.yyyy>" when you have not typed one (empty, the
  game's item-name subject, or an earlier Mailer subject); a subject you typed stays.

## 0.3.1 (2026-11-25)
- Mailbox tab: the icon stays visible while the Mailer frame is open (the checked glow was drawn
  opaque over it).

## 0.3.0 (2026-11-25)
- Banker and ignored items per character (0.2.0 data moves to the first character); banker as
  `Name` or `Name-Realm`, checked, with a message for a bad name.
- Frame: the mailbox's current size on every opening; left of the mailbox when the right side has
  no room; clamped to the screen.
- Items: reagent bag when the client has one; quest items (bind type) and conjured items left out;
  locked slots left out; item data loaded on demand.
- Fill Mail: one stack at a time, confirmed by MAIL_SEND_INFO_UPDATE / ITEM_LOCK_CHANGED (timeout 2 s);
  keeps existing attachments; stops on another recipient, gold, COD, an item on the cursor, or when
  the mailbox closes. Never sends.
- Ignored tab: Restore button.

## 0.2.0 (2026-11-25)
- Mailer frame beside the mailbox (same size, NgcFarm look), opened by the mailbox tab.
- Items tab: mailable items from all bags incl. profession bags, grouped per item.
- Fill mail: Send Mail tab, banker as recipient, up to 12 stacks attached (no auto-send).
- Red x ignores an item; Ignored tab in the frame and on the module page, x there restores it.
- Module page: banker setting.
- New graphics: the NgcFarm logo with a small white envelope (tab, module and addon icon).

## 0.1.0 (2026-11-25)
- First version: the Mailer page in NgcFarm (Modules) and the NgcFarm tab on the mailbox.
