// POST /api/innertube?endpoint=search
//
// The web build of the app sends its Innertube requests here, because a
// browser may not call youtube.com directly (CORS). The body is forwarded to
// YouTube unchanged and the answer returned unchanged, so the app's own
// InnertubeService parses it exactly as it does on Android.

const sameSite = require('./_guard');

const ALLOWED = new Set(['search', 'browse', 'next']);

module.exports = async (req, res) => {
  if (!sameSite(req, res)) return;
  res.setHeader('Cache-Control', 'no-store');
  const endpoint = new URL(req.url, 'http://local').searchParams.get('endpoint');
  if (req.method !== 'POST' || !ALLOWED.has(endpoint)) {
    return res.status(400).json({ error: 'Unsupported request' });
  }
  try {
    // Vercel parses JSON bodies into req.body; a plain Node server does not.
    let body;
    if (req.body !== undefined && req.body !== null) {
      body = typeof req.body === 'string' ? req.body : JSON.stringify(req.body);
    } else {
      const chunks = [];
      for await (const c of req) chunks.push(c);
      body = Buffer.concat(chunks).toString('utf8');
    }
    if (body.length > 20000) return res.status(413).json({ error: 'Too large' });

    const r = await fetch(`https://www.youtube.com/youtubei/v1/${endpoint}?prettyPrint=false`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body,
      signal: AbortSignal.timeout(12000),
    });
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    return res.status(r.status).send(await r.text());
  } catch (e) {
    return res.status(502).json({ error: 'YouTube did not respond' });
  }
};
