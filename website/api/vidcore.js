// GET /api/vidcore  ->  {"base": "https://4565565.edgeone.dev/embed"}
//
// vidcore.org/embed/... is only a wrapper: it frames VidCore's real player on
// another host. The web build embeds that inner player directly, because only
// the inner one tells the page it is playing (VIDEO_PROGRESS messages) — the
// signal the app uses to switch source automatically when VidCore is down.
// The host is read from the wrapper, not hard-coded, so a move on their side
// is followed. Browsers cannot read the wrapper themselves (no CORS).

module.exports = async (req, res) => {
  try {
    const r = await fetch('https://vidcore.org/embed/movie/550', {
      headers: { 'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/140 Safari/537.36' },
      signal: AbortSignal.timeout(8000),
    });
    const html = await r.text();
    const m = html.match(/<iframe[^>]+src="(https:\/\/[^"\/]+)\/embed\//i);
    if (!m) throw new Error('inner player not found');
    res.setHeader('Cache-Control', 'public, max-age=600, s-maxage=3600, stale-while-revalidate=86400');
    return res.status(200).json({ base: `${m[1]}/embed` });
  } catch (e) {
    res.setHeader('Cache-Control', 'no-store');
    return res.status(502).json({ error: String(e.message || e) });
  }
};
