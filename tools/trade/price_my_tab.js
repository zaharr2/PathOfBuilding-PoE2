// Price every item that the user put into one public sale tab.
// The game does not give the backpack or the stash to any API. The way around: the user puts the items into a public
// tab with one high price for the whole tab (for example 1 mirror). The trade site then shows each item with its mods.
// The site needs some minutes to index a new tab: call P.reread() again when the count looks too small.
//
// How to use (Claude in Chrome, a trade2 tab where the user is logged in):
//   1. Paste this file into the page with javascript_tool. It defines window.P.
//   2. P.reread({ min: 1, option: 'mirror' })  -> starts to read the user's listings with that price. Poll P.status().
//   3. P.start()                               -> starts the price check of the items that have no price yet. Poll P.report().
//   4. P.report(from)                          -> one line for each item: class, the searches, the counts, the cheapest prices.
// Steps 2 and 3 run in the background and return at once. A second P.reread() + P.start() handles only the new items.
//
// The method for one item:
//   - unique item: the cheapest listings of the same unique;
//   - 1 to 3 mods: listings of the same item class with all the mods, each at 85% of its value or more;
//   - 4 or more mods: listings with at least n-1 of the n mods; with fewer than 5 results also n-2;
//     when the n-1 class is small (40 or fewer) or costs 10 exalted or more, also a search with all n mods.
// The cheapest prices are a ceiling: a listing with the same mods at that price competes with the user's item.
// The prices are listing prices, not sale prices. For an item that looks valuable, run a manual class search with its key
// mods (skill levels, the main damage mod) before you name a price. On 2026-12-26 a staff looked like 5 chaos until its
// class with "more Spell Damage" and "Decay" was searched: the real listings started at 3 divine.
//
// Rules: the account name stays in a variable of the page and is never returned. One search per 6 s
// (paste tools/trade/request_limiter.js first: it keeps the tab under 20 searches per 300 s). A job stops on the first rate-limit answer.
// A search with the account filter returns 50 ids at most, so a bigger tab is read class by class.
(() => {
  const LEAGUE = 'Conquerors%20of%20Wraeclast';
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const clean = (s) => String(s).replace(/\[([^\]|]*\|)?([^\]]*)\]/g, '$2').replace(/[=&?;]/g, ' ');
  const headers = { 'Content-Type': 'application/json', 'X-Requested-With': 'XMLHttpRequest' };
  const RATE = { exalted: 1, chaos: 14.7, divine: 365.8, mirror: 1e7 }; // rough, only to compare prices
  const toExalted = (price) => (price ? (price.amount || 0) * (RATE[price.currency] || 0.3) : 0);
  const CLASS_CATEGORY = {
    'Gloves': 'armour.gloves', 'Boots': 'armour.boots', 'Helmet': 'armour.helmet', 'Body Armour': 'armour.chest',
    'Shield': 'armour.shield', 'Buckler': 'armour.buckler', 'Focus': 'armour.focus', 'Quiver': 'armour.quiver',
    'Bow': 'weapon.bow', 'Crossbow': 'weapon.crossbow', 'Quarterstaff': 'weapon.warstaff', 'Staff': 'weapon.staff',
    'Wand': 'weapon.wand', 'Sceptre': 'weapon.sceptre', 'Dagger': 'weapon.dagger', 'Spear': 'weapon.spear',
    'One Hand Sword': 'weapon.onesword', 'Two Hand Sword': 'weapon.twosword', 'One Hand Mace': 'weapon.onemace',
    'Two Hand Mace': 'weapon.twomace', 'One Hand Axe': 'weapon.oneaxe', 'Two Hand Axe': 'weapon.twoaxe',
    'Claw': 'weapon.claw', 'Flail': 'weapon.flail', 'Talisman': 'weapon.talisman', 'Trap': 'weapon.trap',
    'Jewel': 'jewel',
  };
  const SUB_CATEGORIES = {
    accessory: ['accessory.ring', 'accessory.amulet', 'accessory.belt'],
    armour: ['armour.chest', 'armour.helmet', 'armour.gloves', 'armour.boots', 'armour.shield', 'armour.focus', 'armour.buckler', 'armour.quiver'],
    weapon: ['weapon.dagger', 'weapon.wand', 'weapon.sceptre', 'weapon.staff', 'weapon.warstaff', 'weapon.bow', 'weapon.crossbow', 'weapon.spear',
      'weapon.onesword', 'weapon.twosword', 'weapon.onemace', 'weapon.twomace', 'weapon.oneaxe', 'weapon.twoaxe', 'weapon.claw', 'weapon.flail', 'weapon.talisman'],
  };
  const P = { mine: [], ids: {}, fetched: {}, priced: {}, res: [], log: [], total: null, read: { done: true, err: null }, job: { done: true, err: null, at: 0, n: 0 } };

  const account = () => {
    const a = document.querySelector('a[href*="view-profile/"]');
    if (!a) throw new Error('no profile link: the user is not logged in');
    const name = decodeURIComponent(a.getAttribute('href').split('view-profile/')[1].split('/')[0]);
    return name.replace(/-(\d{4})$/, '#$1');
  };
  const search = async (query) => {
    const r = await fetch('/api/trade2/search/poe2/' + LEAGUE, { method: 'POST', headers, body: JSON.stringify(query) });
    const j = await r.json();
    return { status: r.status, total: j.total, id: j.id, ids: j.result || [], err: j.error && j.error.message };
  };
  const categoryOf = (item) => {
    const base = item.baseType || '';
    if (/Ring$/.test(base)) return 'accessory.ring';
    if (/Amulet$/.test(base)) return 'accessory.amulet';
    if (/Belt$/.test(base)) return 'accessory.belt';
    const itemClass = ((item.properties || [])[0] || {}).name ? clean(item.properties[0].name) : '';
    for (const name of Object.keys(CLASS_CATEGORY)) {
      if (itemClass === name || itemClass.endsWith(' ' + name)) return CLASS_CATEGORY[name]; // "Vaal Gloves" is a Gloves class
    }
    return null; // other classes: the search runs with no class filter, so read the results with care
  };
  // The explicit, fractured and desecrated mods of an item as stat filters. A fractured mod is searched as an explicit one.
  const modsOf = (item) => {
    const out = [];
    const hashes = (item.extended || {}).hashes || {};
    for (const [textKey, hashKey] of [['explicitMods', 'explicit'], ['fracturedMods', 'fractured'], ['desecratedMods', 'desecrated']]) {
      const texts = (item[textKey] || []).map((m) => clean(typeof m === 'string' ? m : (m.description || '')));
      const list = hashes[hashKey] || [];
      texts.forEach((text, i) => {
        if (!list[i]) return;
        const nums = (text.match(/\d+(\.\d+)?/g) || []).map(Number);
        const value = nums.length ? nums.reduce((a, b) => a + b, 0) / nums.length : null;
        const filter = { id: String(list[i][0]).replace(/^(fractured|desecrated)\./, 'explicit.') };
        if (value !== null && value > 0 && !/reduced|less/.test(text)) filter.value = { min: Math.floor(value * 0.85 * 10) / 10 };
        out.push({ text, filter });
      });
    }
    return out;
  };

  // price: { min, max, option } as in the trade filter. The default is { min: 1, option: 'mirror' }.
  P.reread = (price) => {
    P.read = { done: false, err: null };
    P.log = [];
    (async () => {
      try {
        const acc = account();
        const query = (category) => ({ query: { status: { option: 'any' }, stats: [{ type: 'and', filters: [] }],
          filters: Object.assign({ trade_filters: { filters: { account: { input: acc }, price: price || { min: 1, option: 'mirror' } } } },
            category ? { type_filters: { filters: { category: { option: category } } } } : {}) }, sort: { price: 'asc' } });
        const take = async (category) => {
          const found = await search(query(category));
          P.log.push((category || 'all') + ' total ' + found.total + ' ids ' + found.ids.length + ' ' + (found.err || ''));
          if (found.status === 429) throw new Error('rate limit');
          found.ids.forEach((id) => { P.ids[id] = 1; });
          await sleep(5500);
          return found;
        };
        const all = await take(null);
        P.total = all.total;
        if (all.total > all.ids.length) {
          for (const category of ['accessory', 'armour', 'weapon', 'jewel', 'flask']) {
            if (Object.keys(P.ids).length >= P.total) break;
            const found = await take(category);
            if ((found.total || 0) > found.ids.length && SUB_CATEGORIES[category]) {
              for (const sub of SUB_CATEGORIES[category]) {
                if (Object.keys(P.ids).length >= P.total) break;
                await take(sub);
              }
            }
          }
        }
        const ids = Object.keys(P.ids).filter((id) => !P.fetched[id]);
        for (let i = 0; i < ids.length; i += 10) {
          const chunk = ids.slice(i, i + 10);
          const r = await fetch('/api/trade2/fetch/' + chunk.join(',') + '?realm=poe2', { headers });
          if (r.status === 429) throw new Error('rate limit in fetch');
          ((await r.json()).result || []).forEach((x) => { if (x && x.item) P.mine.push(x.item); });
          chunk.forEach((id) => { P.fetched[id] = 1; });
          await sleep(3000);
        }
      } catch (e) {
        P.read.err = String(e).slice(0, 200);
      }
      P.read.done = true;
    })();
    return 'reread started';
  };
  P.status = () => ['read done ' + P.read.done + ' err ' + P.read.err + ' | listings ' + P.total + ', ids ' + Object.keys(P.ids).length + ', items ' + P.mine.length].concat(P.log);

  const attempt = async (level, stats, category, extra) => {
    const query = { query: Object.assign({ status: { option: 'securable' }, stats, filters: category ? { type_filters: { filters: { category: { option: category } } } } : {} }, extra || {}), sort: { price: 'asc' } };
    const found = await search(query);
    await sleep(6000);
    if (found.status === 429 || (found.err && /rate/i.test(found.err))) throw new Error('rate limit');
    const result = { level, total: found.total, err: found.err, prices: [], exalted: [] };
    if (found.ids.length) {
      const r = await fetch('/api/trade2/fetch/' + found.ids.slice(0, 6).join(',') + '?query=' + found.id + '&realm=poe2', { headers });
      ((await r.json()).result || []).forEach((x) => {
        const p = x.listing && x.listing.price;
        result.prices.push(p ? p.amount + ' ' + p.currency : '-');
        result.exalted.push(toExalted(p));
      });
      await sleep(1500);
    }
    return result;
  };

  P.start = () => {
    const todo = P.mine.filter((item) => !P.priced[item.id]);
    P.job = { done: false, err: null, at: 0, n: todo.length };
    (async () => {
      try {
        for (const item of todo) {
          const mods = modsOf(item);
          const n = mods.length;
          const category = categoryOf(item);
          const filters = mods.map((m) => m.filter);
          const rec = { name: clean((item.name || '') + ' ' + (item.typeLine || item.baseType)).trim(), rarity: item.rarity, category: category || '-', mods: mods.map((m) => m.text), tries: [] };
          P.res.push(rec);
          P.priced[item.id] = 1;
          if (item.rarity === 'Unique') {
            // A unique item has a name that the site can search.
            rec.tries.push(await attempt('unique', [{ type: 'and', filters: [] }], null, { name: item.name, type: item.baseType }));
          } else if (n === 0) {
            rec.tries.push({ level: 'no mods', total: 0, prices: [], exalted: [] });
          } else if (n <= 3) {
            const all = await attempt('all ' + n, [{ type: 'and', filters }], category);
            rec.tries.push(all);
            if ((all.total || 0) < 5 && n === 3) rec.tries.push(await attempt('2 of 3', [{ type: 'count', value: { min: 2 }, filters }], category));
          } else {
            const most = await attempt((n - 1) + ' of ' + n, [{ type: 'count', value: { min: n - 1 }, filters }], category);
            rec.tries.push(most);
            if ((most.total || 0) < 5) rec.tries.push(await attempt((n - 2) + ' of ' + n, [{ type: 'count', value: { min: n - 2 }, filters }], category));
            const sorted = most.exalted.slice().sort((a, b) => a - b);
            const median = sorted.length ? sorted[Math.floor(sorted.length / 2)] : 0;
            if ((most.total || 0) >= 1 && (median >= 10 || (most.total || 0) <= 40)) rec.tries.push(await attempt('all ' + n, [{ type: 'and', filters }], category));
          }
          P.job.at++;
        }
      } catch (e) {
        P.job.err = String(e).slice(0, 200);
      }
      P.job.done = true;
    })();
    return 'started, items ' + todo.length;
  };

  P.report = (from) => ['job done ' + P.job.done + ' at ' + P.job.at + '/' + P.job.n + ' err ' + P.job.err].concat(
    P.res.slice(from || 0).map((r, i) => (((from || 0) + i + 1) + ' ' + r.name + ' [' + r.category + '] | ' +
      r.tries.map((t) => t.level + ': ' + t.total + ' [' + t.prices.join(', ') + ']').join(' || ')).slice(0, 400)));

  window.P = P;
})();
