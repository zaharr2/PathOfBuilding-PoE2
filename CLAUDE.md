@AGENTS.md

## Local build-helper notes (personal use, keep out of upstream pull requests)

- Gear search on the PoE2 trade site: follow `.claude/skills/poe2-trade-search/SKILL.md`. Do not conclude from one page of results; sort, search in classes, verify in PoB, respect the rate limits.
- Before you recommend a purchase, a rune, a gem or an irreversible step, check that the PoB number is real. Read the text of the main skill in `src/Data/Skills/` and the calc code for the stat that gives the gain. If PoB does not model the mechanic, say so before the recommendation and do not count that gain. Check what the top builds use in the same slot. On 2026-12-25 the user paid 5 divine for a dagger and bought Idol of Thruldana because PoB showed +9.4%. The gain came only from the poison stack limit (4 to 5). Viper's Bite turns regular Poison into Necrotic Poison, which has no stack limit, and PoB does not model that.
- Helper scripts: `tools/headless/` (PoB without a window), `tools/live/` (commands to the open PoB window), `tools/trade/` (trade site helpers).
