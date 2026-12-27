// Request limiter for the PoE2 trade site. Paste this file into the trade tab FIRST, before any other script.
// It wraps window.fetch, so every search and every item request of the tab waits for its turn, also from ad-hoc scripts.
//
// Why: on 2026-12-27 a shop audit sent 31 searches in 300 s. The site locked the search for 30 minutes,
// also in the user's own tabs. After the lock the headers named 60 searches per 300 s, so the site can lock a client
// before the number in the headers. The reason is not known. Keep far below that number.
//
// How it works:
//   - one search per 15 s and one item request per 4 s, also when a script sends many at once;
//   - at most `max` requests of one kind in 300 s;
//   - after each answer it reads the limits and the counters from the response headers. The counters include the
//     searches that the user makes in other tabs. At 80% of any limit it pauses for half of the period of that limit;
//   - after HTTP 429 it sends nothing until the lock ends;
//   - a pause of more than 10 minutes throws an error that starts with "LIMIT", so that a job stops and does not hang.
// 20 searches per 300 s is 4 per minute. The rest of the limit is for the user, who shares it.
// The official documentation (https://www.pathofexile.com/developer/docs, section Rate Limits) names no fixed number:
// the limits can change at any time, and a client must read them from the headers.
// The history is in localStorage: a reload or a second tab does not reset it.
// tradeLimiter.status() shows the counters.
(() => {
	if (window.tradeLimiter) return 'limiter is already on';
	const WINDOW = 300000;
	const LONG_PAUSE = 600000;
	const KINDS = {
		search: { path: '/api/trade2/search/', max: 20, gap: 15000 },
		fetch: { path: '/api/trade2/fetch/', max: 70, gap: 4000 },
	};
	const send = window.fetch.bind(window);
	const sleep = ms => new Promise(r => setTimeout(r, ms));
	const load = kind => Object.assign({ times: [], pauseUntil: 0, headers: '' }, JSON.parse(localStorage.getItem('tradeLimiter.' + kind) || '{}'));
	const save = (kind, state) => localStorage.setItem('tradeLimiter.' + kind, JSON.stringify(state));
	const queue = { search: Promise.resolve(), fetch: Promise.resolve() };

	async function waitForTurn(kind) {
		const { max, gap } = KINDS[kind];
		for (;;) {
			const now = Date.now();
			const state = load(kind);
			const times = state.times.filter(t => now - t < WINDOW);
			if (state.pauseUntil - now > LONG_PAUSE) throw new Error('LIMIT: ' + kind + ' is paused until ' + new Date(state.pauseUntil).toLocaleTimeString());
			const next = Math.max(
				state.pauseUntil,
				times.length ? times[times.length - 1] + gap : 0,
				times.length >= max ? times[times.length - max] + WINDOW : 0
			);
			if (next <= now) {
				save(kind, Object.assign(state, { times: times.concat(now) }));
				return;
			}
			await sleep(next - now);
		}
	}

	// Headers: x-rate-limit-rules "Account,Ip"; x-rate-limit-ip "max:period:lock,..."; x-rate-limit-ip-state "hits:period:active lock,...".
	function readAnswer(kind, response) {
		const now = Date.now();
		const state = load(kind);
		const seen = [];
		for (const rule of (response.headers.get('x-rate-limit-rules') || '').split(',').filter(Boolean)) {
			const name = 'x-rate-limit-' + rule.trim().toLowerCase();
			const limits = (response.headers.get(name) || '').split(',');
			const counters = (response.headers.get(name + '-state') || '').split(',');
			counters.forEach((counter, i) => {
				const [hits, period, lock] = counter.split(':').map(Number);
				const max = Number((limits[i] || '').split(':')[0]);
				if (!period) return;
				seen.push(rule.trim() + ' ' + hits + ' of ' + max + ' in ' + period + ' s');
				if (lock) state.pauseUntil = Math.max(state.pauseUntil, now + lock * 1000);
				else if (max && hits >= max * 0.8) state.pauseUntil = Math.max(state.pauseUntil, now + period * 500);
			});
		}
		if (response.status === 429) state.pauseUntil = Math.max(state.pauseUntil, now + (Number(response.headers.get('retry-after')) || 1800) * 1000);
		state.headers = seen.join(', ');
		save(kind, state);
	}

	window.fetch = (url, options) => {
		const address = typeof url === 'string' ? url : (url && url.url) || String(url);
		const kind = Object.keys(KINDS).find(k => address.includes(KINDS[k].path));
		if (!kind) return send(url, options);
		const turn = queue[kind].then(async () => {
			await waitForTurn(kind);
			const response = await send(url, options);
			readAnswer(kind, response);
			return response;
		});
		queue[kind] = turn.catch(() => {});
		return turn;
	};

	window.tradeLimiter = {
		status: () => Object.keys(KINDS).map(kind => {
			const state = load(kind);
			const used = state.times.filter(t => Date.now() - t < WINDOW).length;
			const pause = Math.max(0, Math.round((state.pauseUntil - Date.now()) / 1000));
			return kind + ': ' + used + ' of ' + KINDS[kind].max + ' in 300 s, pause ' + pause + ' s | site: ' + state.headers;
		}),
	};
	return 'limiter is on';
})();
