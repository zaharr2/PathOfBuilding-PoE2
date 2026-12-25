// Browser-side helpers for the PoE2 trade site. Paste this file into the page of
// https://www.pathofexile.com/trade2/search/poe2/<league> (javascript_tool), then call the functions.
// The helpers are lost when the tab navigates or reloads: paste again.
// Read .claude/skills/poe2-trade-search/SKILL.md first.

window.T = (() => {
	const sleep = ms => new Promise(r => setTimeout(r, ms));
	const clean = s => String(s).replace(/\[([^\]|]*\|)?([^\]]*)\]/g, '$2').replace(/\n/g, ' ');
	const headers = { 'Content-Type': 'application/json', 'X-Requested-With': 'XMLHttpRequest' };
	const state = { league: null, items: {}, searches: 0, fetches: [], stopped: null };

	// Hard budget: the site allows 100 detail requests per 300 s (then a 300 s lockout).
	async function throttle() {
		if (state.stopped) throw new Error('STOPPED: ' + state.stopped);
		const now = Date.now();
		state.fetches = state.fetches.filter(t => now - t < 300000);
		if (state.fetches.length >= 70) throw new Error('BUDGET: 70 detail requests in 5 minutes. Wait before the next call.');
		await sleep(1500);
	}
	function checkLimit(r, what) {
		if (r.status === 429) {
			state.stopped = what + ' got HTTP 429, retry-after ' + r.headers.get('retry-after') + ' s';
			throw new Error('STOPPED: ' + state.stopped);
		}
	}

	// One search. `sort` examples: { damage: 'desc' }, { price: 'asc' }. Returns up to 100 ids.
	async function search(query, sort) {
		await throttle();
		const r = await fetch('/api/trade2/search/poe2/' + encodeURIComponent(state.league), { method: 'POST', headers, body: JSON.stringify({ query, sort }) });
		checkLimit(r, 'search');
		const j = await r.json();
		state.searches++;
		return { http: r.status, id: j.id, total: j.total, ids: j.result || [], error: j.error && j.error.message };
	}

	// Item details for one page of 10 ids.
	async function details(s, page) {
		const ids = s.ids.slice(page * 10, page * 10 + 10);
		if (!ids.length) return [];
		await throttle();
		const r = await fetch('/api/trade2/fetch/' + ids.join(',') + '?query=' + s.id + '&realm=poe2', { headers });
		checkLimit(r, 'fetch');
		state.fetches.push(Date.now());
		const j = await r.json();
		if (!j.result) throw new Error('fetch failed: http ' + r.status + ' ' + JSON.stringify(j).slice(0, 200));
		return j.result.filter(x => x && x.item);
	}

	// Item text in the format that PoB reads (tools/headless/try_items.lua).
	function toText(x) {
		const it = x.item, L = [];
		L.push('Rarity: ' + String(it.rarity || 'Rare').toUpperCase(), it.name || it.typeLine, it.baseType, 'Item Level: ' + it.ilvl);
		const q = (it.properties || []).find(p => /Quality/.test(p.name));
		if (q && q.values[0]) L.push('Quality: ' + q.values[0][0].replace(/[+%]/g, ''));
		if (it.sockets && it.sockets.length) L.push('Sockets: ' + it.sockets.map(() => 'S').join(' '));
		const pre = [];
		(it.runeMods || []).forEach(m => pre.push('{enchant}{rune}' + clean(m.description)));
		(it.implicitMods || []).forEach(m => pre.push(clean(m.description)));
		(it.grantedSkills || []).forEach(g => pre.push('Grants Skill: ' + clean(g.values && g.values[0] ? g.values[0][0] : '')));
		L.push('Implicits: ' + pre.length, ...pre);
		(it.explicitMods || []).forEach(m => L.push(clean(m.description)));
		return L.join('\n');
	}

	// Search, read `pages` pages, keep every listing in state.items (deduplicated by listing id).
	async function collect(tag, query, sort, pages) {
		const s = await search(query, sort);
		if (!s.ids.length) return tag + ': total ' + s.total + ' ' + (s.error || '');
		let added = 0;
		for (let p = 0; p < pages; p++) {
			for (const x of await details(s, p)) {
				if (!state.items[x.id]) {
					const price = x.listing.price || {};
					state.items[x.id] = { tag, price: price.amount, currency: price.currency, name: (x.item.name || x.item.typeLine) + ', ' + x.item.baseType, text: toText(x), searchId: s.id };
					added++;
				}
			}
		}
		return tag + ': total ' + s.total + ', read ' + Math.min(pages * 10, s.ids.length) + ', new ' + added;
	}

	// Dagger query used on 2026-12-21. Change the category and the requirement caps for other gear.
	function daggerQuery(opt) {
		const price = {};
		if (opt.maxPrice) price.max = opt.maxPrice;
		if (opt.minPrice) price.min = opt.minPrice;
		if (opt.currency) price.option = opt.currency;
		const filters = {
			type_filters: { filters: { category: { option: 'weapon.dagger' } } },
			req_filters: { filters: { lvl: { max: opt.level }, dex: { max: opt.dex }, int: { max: opt.int }, str: { max: opt.str } } },
			trade_filters: { filters: { price } },
		};
		if (opt.minDamage) filters.equipment_filters = { filters: { damage: { min: opt.minDamage } } };
		return { status: { option: 'securable' }, stats: opt.stats || [{ type: 'and', filters: [] }], filters };
	}

	// A stat that may be explicit, fractured or crafted: one "count" group, at least one must match.
	const anyOf = (...ids) => ({ type: 'count', value: { min: 1 }, filters: ids.map(id => ({ id })) });

	return { state, sleep, search, details, collect, toText, daggerQuery, anyOf };
})();
