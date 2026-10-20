import 'package:web/web.dart' as web;

/// noopener: the opened site gets no handle back to this page.
void openInNewTab(String url) => web.window.open(url, '_blank', 'noopener');
