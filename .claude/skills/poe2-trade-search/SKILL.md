---
name: poe2-trade-search
description: Find the best gear upgrade on the Path of Exile 2 trade site for the user's build and prove it with Path of Building numbers. Use when the user asks what item to buy, asks to look at trade, gives a budget, or asks for a dagger, jewel, ring or any other upgrade.
---

# PoE2 trade search for a build

The user plays the build in `src/Builds/zaharqw Assassin.xml`. The user wants one clear answer:
which listing to buy, for how much, and what it gives. The answer must hold when the user opens
the trade tab and sees thousands of listings.

## Rules that the user set (2026-12-21)

- Do not conclude from one page of results. A search returns 100 listings at most, and the market
  holds thousands. Say how many listings the search matched and how many you read.
- Always sort. Never read results in the default order.
- Use the user's current item as the lower bound: search for items that are stronger than it.
- Do not flood the site. On 2026-12-21 about 170 requests in 10 minutes triggered the rate limit,
  and the user saw it in their own tabs.

## Method

1. **Learn what matters, in PoB, before the first search.**
   Make synthetic items with one mod each and run
   `tools/headless/try_items.lua` on the user's build. Rank the mods by gain.
   Do not guess from game knowledge: on this build elemental flat damage counts for poison and
   "% elemental damage with attacks" gives nothing.
2. **Measure the user's current item** (for a weapon: average hit, not DPS, when speed matters little).
   This value is the minimum for the search filter.
3. **Note the mods that the slot must keep.** Example: Weapon 2 must keep
   "Trigger Toxic Pustule when you Poison an enemy". Note what the old item gives besides damage
   (attributes, leech, attack speed), because the user loses it.
4. **Search in classes, so that the sort key is honest inside each class.**
   One search sorts by one key only. Split the market so that the listings inside one class
   differ mainly by that key:
   - required mods as stat filters (the must-keep mod; each valuable mod that the sort cannot see,
     such as "+# to Level of all Attack Skills");
   - narrow price bands (for example 0-1, 2, 3-4, 5-7, 8-12, 13-18 divine);
   - requirement caps (level, Str, Dex, Int) from the user's character.
   Run both directions:
   - **strongest for the price**: price band, sort by the strength key, descending;
   - **cheapest for the strength**: minimum strength = 1.25x, 1.5x, 2x of the current item,
     sort by price, ascending.
5. **Read enough of each class.** Read 30-50 listings of each class. Stop a class when the
   strength key falls below the best candidate that you already have from a cheaper class.
6. **Score all listings with the PoB weights, then verify the top ones in PoB.**
   The score only picks candidates. The answer uses PoB numbers only
   (`try_items.lua` for one slot, `try_combos.lua` for pairs).
7. **Separate what the user can change alone.** Runes and quality are not part of the item's value:
   the user can add them. Compare items without that advantage, then report it as a bonus.
   The number of sockets is part of the value: the user cannot add the second socket of a
   one-hand weapon. Always search one more class with `equipment_filters.rune_sockets.min = 2`
   and calculate it in PoB with two runes. On 2026-12-22 the weighted score put a 2-socket dagger
   at +10.8% (one rune), but with its two runes it gave +19.6%, the best result of 410 listings.
   A rune in the old item stays there: add the price of a new rune when the listing has none.
   Read the rune lines of the listing in the page text (they are not in `explicitMods`).
8. **Check the whole swap.** Attributes against requirements after the swap, mana, speed,
   the triggered skills, and the other skill that the user cares about (the pustule).
9. **Before the answer, check that the chosen listings still exist** and open the exact search in
   the user's Chrome. Give name, base, price, slot.
   Pin each listing so that the search returns one or two results (exact price, its special mods,
   minimum damage just under its value). The page does not keep the API sort order: on 2026-12-21
   a tab with 28 results showed another dagger first, and the user called it a lie.
   After the tab loads, read the page text and confirm that the item name is on the page.
   Never say "it is first in the tab" from the API list alone.
   Before you add up a pair of items, check the rune limits in `src/Data/ModRunes.lua` (`limit = 1`,
   for example Fenumus' Rune of Agony and all Soul Cores). PoB only shows a warning and still counts
   both runes, so a pair with two limited runes looks stronger than it is. Recalculate with one rune.
   Rune prices: poe.ninja `poe2/api/economy/exchange/current/overview?league=<league>&type=Runes`.
   The bulk exchange on the trade site gives unreliable rune prices.
   Before you recommend a gem or a rune from PoB data, check that it exists in the league: search its
   type on the trade site with status `any`. On 2026-12-21 PoB ranked the support gem Poison II first,
   but Poison I-III had 0 listings in the whole league (Deadly Poison II had 538). The user could not
   find the gem. In `src/Data/Gems.lua` such gems have `Tier = 0` and no Lineage tag.
10. **Check that the gain is real before you recommend the purchase.** Find which stat gives the gain in PoB.
    Read the text of the main skill in `src/Data/Skills/` and check that PoB models the mechanic behind that stat.
    Viper's Bite turns all regular Poison on the target into Necrotic Poison, which has no stack limit.
    PoB counts the Strike poison as regular Poison with a stack limit (`PoisonStacksMax`), so
    "+1 of your Poisons at the same time" (Idol of Thruldana) shows +12% in PoB and gives about nothing in the game.
    On 2026-12-25 the user bought a dagger for 5 divine on that number. Gains from poison magnitude and hit damage
    do not depend on the limit. If the gain depends on a mechanic that PoB does not model, do not count it, and say so.
    Check what the top builds socket in the same slot (SkladicPervohod uses Perfect Storm Rune in the daggers).
11. **Report the coverage.** Example: "2 291 daggers with the pustule mod, 207 read, 13 checked in PoB".

## Tools

- Browser: the user's Chrome (Claude in Chrome). Open
  `https://www.pathofexile.com/trade2/search/poe2/<league>` and paste `tools/trade/trade_helpers.js`
  into the page with `javascript_tool`. Then set `T.state.league` and use `T.collect(...)`.
  The helpers are lost when the tab navigates.
- `javascript_tool` cuts each returned string at 1000 characters. Return an array of short strings.
  Strings that look like tokens come back as `[BLOCKED]`.
- Stat ids are in `src/Data/TradeSiteStats.lua` (search the mod text). A mod can be explicit,
  fractured or crafted: use `T.anyOf('explicit.stat_X', 'fractured.stat_X', 'crafted.stat_X')`.
- The trade API does not find rare items by name. To show a listing to the user, build a search
  that pins it (its special mods and price) and navigate the tab to
  `/trade2/search/poe2/<league>/<search id>`.
- PoB side: `python tools/headless/pob_headless.py tools/headless/try_items.lua ...` and
  `try_combos.lua`. Item text format: the same as the game's item copy.

## Rate limits (read from the response headers on 2026-12-21)

- **Paste `tools/trade/request_limiter.js` into the tab first.** It sends one search per 15 s and one item
  request per 4 s, and it stops before the limit of the site.
- Search: 8 per 10 s, 15 per 60 s, 60 per 300 s, 600 per 3 h; account: 3 per 5 s. **On 2026-12-27 the site
  locked the search for 30 minutes after 31 searches in 300 s**, so do not use these numbers as a target.
- Item details (`fetch`): 12 per 4 s, 16 per 12 s, **100 per 300 s (then 300 s lockout)**, 1000 per 3 h.
- Keep at least 1.5 s between requests and at most 70 detail requests in 5 minutes
  (`trade_helpers.js` enforces both). Plan the classes first, then spend the budget.
- An empty result list after a search that reported a total means the limit hit. Stop. Tell the user.
  Do not retry in a loop. The user's own trade tabs share the limit.

## Limits of the method

- Listings and prices change by the minute. Give the time of the check.
- The method reads the top of each class, not the whole market. A listing with an unusual mix of
  mods can stay outside. Say so.
- PoB default enemy is a Pinnacle boss. State the configuration with the numbers.
- Never buy, whisper or message a seller. The user trades in the game.
