// GET /api/vidsrc?type=tv&tmdb=260875&season=1&episode=1
//
// The web build's "is this title on vidsrc?" check, which decides whether a
// title page offers the YouTube search (Pakistani dramas and the like).
// Asked from the server rather than the visitor's browser: Chrome reaches
// data.vidsrc.sh over HTTP/3 and was seen to time out there, and a failed
// check hides the button. Answers are cached on the CDN for everyone.

const sameSite = require('./_guard');

module.exports = async (req, res) => {
  if (!sameSite(req, res)) return;
  const p = new URL(req.url, 'http://local').searchParams;
  const type = p.get('type');
  const tmdb = p.get('tmdb') || '';
  const season = p.get('season') || '1';
  const episode = p.get('episode') || '1';
  if ((type !== 'movie' && type !== 'tv') || !/^\d+$/.test(tmdb) ||
      !/^\d+$/.test(season) || !/^\d+$/.test(episode)) {
    res.setHeader('Cache-Control', 'no-store');
    return res.status(400).json({ error: 'Bad request' });
  }
  const q = new URLSearchParams({ type, tmdb });
  if (type === 'tv') { q.set('season', season); q.set('episode', episode); }
  try {
    const r = await fetch(`https://data.vidsrc.sh/api.php?${q}`, { signal: AbortSignal.timeout(8000) });
    const body = await r.text();
    JSON.parse(body); // only cache a real answer
    res.setHeader('Cache-Control', 'public, max-age=300, s-maxage=21600, stale-while-revalidate=86400');
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.status(200).send(body);
  } catch (e) {
    res.setHeader('Cache-Control', 'no-store');
    return res.status(502).json({ error: 'vidsrc did not answer' });
  }
};
