// Shared by every function here. Vercel does not serve files starting with _.
//
// Only this site's own pages may use these functions. Browsers label every
// request with where it came from (Sec-Fetch-Site, Origin) and a page cannot
// forge either, so another website cannot spend our TMDB key or use us as its
// YouTube proxy through its visitors' browsers.
// shortcut: a script outside a browser can still send any headers it likes;
// if that is ever seen in the logs, add a Vercel Firewall rate-limit rule.

module.exports = function sameSite(req, res) {
  const h = req.headers || {};
  const site = h['sec-fetch-site'];
  const origin = h['origin'];
  const host = h['x-forwarded-host'] || h['host'];
  let originHost = null;
  try { originHost = origin === undefined ? host : new URL(origin).host; } catch (_) {}
  const ok =
    (site === undefined || site === 'same-origin') && !!host && originHost === host;
  if (!ok) {
    res.setHeader('Cache-Control', 'no-store');
    res.status(403).json({ error: 'Forbidden' });
  }
  return ok;
};
