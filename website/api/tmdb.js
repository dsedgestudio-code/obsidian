// GET /api/tmdb?path=/trending/all/week&page=1
//
// The web build's only way to TMDB. The API key lives here, in the Vercel
// environment variable TMDB_API_KEY, and is added on the server; the site's
// code never contains it.
//
// Answers are the same for everyone, so the CDN keeps them: a thousand people
// opening Home cost TMDB one request, not a thousand, and stay well inside its
// per-IP rate limit.

const sameSite = require('./_guard');

// The catalogue endpoints the app reads. Anything else is refused, so the key
// can only ever be used to read the catalogue.
const PATH = /^\/(trending|discover|movie|tv|search|genre|watch|configuration)(\/[a-z0-9_]+)*$/;
const PARAM = /^[a-z_.]{1,40}$/;
// Any text a search box can hold, but no control characters.
const VALUE = /^[^\u0000-\u001f]{0,200}$/;

module.exports = async (req, res) => {
  if (!sameSite(req, res)) return;
  const q = new URL(req.url, 'http://local').searchParams;
  const path = q.get('path') || '';
  const key = process.env.TMDB_API_KEY;
  const fail = (code, error) => {
    res.setHeader('Cache-Control', 'no-store');
    return res.status(code).json({ status_message: error });
  };
  if (req.method !== 'GET' || !PATH.test(path)) return fail(400, 'Unsupported request');
  if (!key) return fail(500, 'TMDB_API_KEY is not set on the server');

  const out = new URLSearchParams();
  for (const [k, v] of q) {
    if (k === 'path' || k === 'api_key') continue;
    if (!PARAM.test(k) || !VALUE.test(v)) return fail(400, 'Unsupported request');
    out.append(k, v);
  }
  out.set('api_key', key);

  try {
    const r = await fetch(`https://api.themoviedb.org/3${path}?${out}`, {
      signal: AbortSignal.timeout(10000),
    });
    const body = await r.text();
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    // Search answers vary per keystroke and are cached briefly; catalogue
    // rows and title pages change slowly.
    res.setHeader('Cache-Control', r.ok
      ? (path.startsWith('/search')
          ? 'public, max-age=60, s-maxage=600'
          : 'public, max-age=300, s-maxage=3600, stale-while-revalidate=86400')
      : 'no-store');
    return res.status(r.status).send(body);
  } catch (e) {
    console.error('tmdb', path, e && (e.cause?.code || e.name));
    return fail(502, 'TMDB did not respond');
  }
};
