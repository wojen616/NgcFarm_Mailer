# NgcFarm Mailer changelog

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
- Banker names may have spaces (WoW Forever, e.g. "Ngc Bank"); repeated spaces become one.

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
