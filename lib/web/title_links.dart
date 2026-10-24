import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Browser only: every title page has its own address (/title/tv/1399), so a
/// refresh lands back on it and a link to it can be sent to someone.
///
/// Plain Dart, no browser APIs: Android compiles it and never switches it on.
class TitleLinks {
  TitleLinks._();

  /// Set by main_web.dart before the app starts. Android leaves these alone.
  static bool enabled = false;

  /// The title the site was opened on, until the app has opened it.
  static (String type, int id)? pending;

  /// Skip the intro: this tab has already seen it, or arrived on a link.
  static bool skipIntro = false;

  static String path(String type, int id) => '/title/$type/$id';

  static (String, int)? parse(String path) {
    final p = path.split('/').where((s) => s.isNotEmpty).toList();
    if (p.length != 3 || p[0] != 'title' || (p[1] != 'movie' && p[1] != 'tv')) {
      return null;
    }
    final id = int.tryParse(p[2]);
    return id == null ? null : (p[1], id);
  }
}

/// Keeps the address bar on the title page being shown, and back on the site
/// root everywhere else. Navigator reports a named route by itself, but never
/// returns to the root when a title page is closed into an unnamed screen.
class TitleLinkObserver extends NavigatorObserver {
  void _show(Route<dynamic>? top) {
    final name = top?.settings.name;
    SystemNavigator.routeInformationUpdated(
      uri: Uri.parse(name != null && name.startsWith('/title/') ? name : '/'),
      replace: true,
    );
  }

  // A dialog over a title page leaves the address alone.
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _show(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PageRoute) _show(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _show(newRoute);
}
