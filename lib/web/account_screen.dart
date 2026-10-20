import 'package:flutter/material.dart';
import 'package:supabase/supabase.dart' show SignOutScope;

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';
import '../models/media_item.dart';
import '../screens/movies/detail_screen.dart';
import '../services/tmdb_service.dart';
import 'account.dart';
import 'account_config.dart';

/// The website's account screen, in the style of the app's own tool screens
/// (Diagnostics): sign in, what is saved, sessions, and privacy.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);
    final account = AccountService.instance;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter - 12, 8, gutter, 8),
              child: Row(children: [
                IconButton(
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back, color: AppColors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Text('Account',
                      style: AppText.heading(
                          size: Layout.sectionLabel(w), weight: 500)),
                ),
              ]),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: account,
                builder: (context, _) => ListView(
                  padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 40),
                  children: !accountsConfigured
                      ? [_notSetUp()]
                      : account.signedIn
                          ? _signedIn(context, account)
                          : _signedOut(account),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notSetUp() => _Card(
        child: Text(
          'Accounts are not set up on this site yet. Everything still works: '
          'My List is saved in this browser.',
          style: AppText.body(size: 13, height: 1.6),
        ),
      );

  List<Widget> _signedOut(AccountService account) => [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sign in to keep your things on every device',
                  style: AppText.heading(size: 18, weight: 500)),
              const SizedBox(height: 10),
              Text(
                'Without signing in, My List is saved only in this browser. '
                'Signed in, your My List, what you watched and the files you '
                'played in My Media are saved to your account, so they follow '
                'you to your phone, laptop or another browser.',
                style: AppText.body(size: 13, height: 1.6),
              ),
              const SizedBox(height: 18),
              _Button(
                label: 'Sign in with Google',
                icon: Icons.login_rounded,
                autofocus: true,
                onPressed: account.signInWithGoogle,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const _Privacy(),
      ];

  List<Widget> _signedIn(BuildContext context, AccountService account) => [
        _Card(
          child: Row(children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.surface45,
              backgroundImage: account.avatarUrl == null
                  ? null
                  : NetworkImage(account.avatarUrl!,
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback),
              child: account.avatarUrl == null
                  ? Text(account.name.isEmpty ? '?' : account.name[0],
                      style: AppText.heading(size: 20))
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(account.name,
                      style: AppText.body(
                          size: 15, weight: 700, color: AppColors.white)),
                  Text(account.email, style: AppText.body(size: 12.5)),
                  const SizedBox(height: 4),
                  Text('My List is synced to this account.',
                      style: AppText.body(size: 11.5)),
                ],
              ),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        _Section(
          title: 'Watch history',
          child: _HistoryList(account: account),
        ),
        const SizedBox(height: 14),
        _Section(
          title: 'My Media',
          subtitle: 'Names of files you played. The files stay on your device '
              'and are never uploaded, so they open only where they are.',
          child: _MediaList(account: account),
        ),
        const SizedBox(height: 14),
        _Section(
          title: 'Sessions',
          subtitle: 'Signed in on a device you no longer use, or one that is '
              'not yours? Sign it out from here.',
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            _Button(
              label: 'Sign out of this device',
              icon: Icons.logout_rounded,
              onPressed: () => account.signOut(SignOutScope.local),
            ),
            _Button(
              label: 'Sign out of all other devices',
              icon: Icons.devices_other_rounded,
              onPressed: () async {
                await account.signOut(SignOutScope.others);
                if (context.mounted) {
                  _toast(context, 'Every other device is signed out.');
                }
              },
            ),
            _Button(
              label: 'Sign out everywhere',
              icon: Icons.phonelink_erase_rounded,
              onPressed: () => account.signOut(SignOutScope.global),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        const _Privacy(),
        const SizedBox(height: 14),
        _Section(
          title: 'Delete my account',
          subtitle: 'Removes your account and everything saved to it: My List, '
              'history and the My Media list. This cannot be undone. What is '
              'saved in this browser stays until you clear it.',
          child: _Button(
            label: 'Delete my account and data',
            icon: Icons.delete_forever_rounded,
            danger: true,
            onPressed: () => _confirmDelete(context, account),
          ),
        ),
      ];

  static void _toast(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: AppColors.surface65,
        content: Text(text, style: AppText.body(size: 12, color: AppColors.white)),
      ));

  static Future<void> _confirmDelete(
      BuildContext context, AccountService account) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: Text('Delete your account?', style: AppText.heading(size: 18)),
        content: Text(
          'Your My List, watch history and My Media list will be deleted '
          'for good.',
          style: AppText.body(size: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(false),
            child: Text('Keep my account',
                style: AppText.body(size: 13, color: AppColors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.of(c).pop(true),
            child: Text('Delete',
                style: AppText.body(
                    size: 13, weight: 700, color: AppColors.red)),
          ),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await account.deleteAccount();
      if (context.mounted) _toast(context, 'Your account and data are deleted.');
    } catch (e) {
      if (context.mounted) {
        _toast(context, 'Could not delete the account. Try again in a minute.');
      }
    }
  }
}

class _HistoryList extends StatefulWidget {
  final AccountService account;
  const _HistoryList({required this.account});

  @override
  State<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends State<_HistoryList> {
  late Future<List<Watched>> _items = widget.account.history();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Watched>>(
        future: _items,
        builder: (context, snap) {
          if (snap.hasError) {
            return Text('History could not be loaded.',
                style: AppText.body(size: 12.5));
          }
          final items = snap.data;
          if (items == null) {
            return const LinearProgressIndicator(color: AppColors.red);
          }
          if (items.isEmpty) {
            return Text('Nothing yet. Films and episodes you play appear here.',
                style: AppText.body(size: 12.5));
          }
          return Column(children: [
            for (final w in items.take(30)) _HistoryRow(w: w),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  await widget.account.clearHistory();
                  setState(() => _items = widget.account.history());
                },
                child: Text('Clear watch history',
                    style: AppText.body(size: 12.5, color: AppColors.red)),
              ),
            ),
          ]);
        },
      );
}

class _HistoryRow extends StatelessWidget {
  final Watched w;
  const _HistoryRow({required this.w});

  @override
  Widget build(BuildContext context) => FutureBuilder<MediaDetail>(
        future: TmdbService.instance.detail(w.id, w.type),
        builder: (context, snap) {
          final item = snap.data?.item;
          final ep = w.type == 'tv' && w.season != null
              ? '  ·  S${w.season} E${w.episode}'
              : '';
          return ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            onTap: item == null
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => DetailScreen(item: item))),
            title: Text(item?.title ?? '…',
                style: AppText.body(size: 13.5, color: AppColors.white)),
            subtitle: Text('${_date(w.at)}$ep', style: AppText.body(size: 11.5)),
            trailing: const Icon(Icons.chevron_right_rounded,
                color: AppColors.textSecondary),
          );
        },
      );
}

class _MediaList extends StatefulWidget {
  final AccountService account;
  const _MediaList({required this.account});

  @override
  State<_MediaList> createState() => _MediaListState();
}

class _MediaListState extends State<_MediaList> {
  late Future<List<PlayedFile>> _items = widget.account.myMedia();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<PlayedFile>>(
        future: _items,
        builder: (context, snap) {
          final items = snap.data;
          if (snap.hasError) {
            return Text('Could not be loaded.', style: AppText.body(size: 12.5));
          }
          if (items == null) {
            return const LinearProgressIndicator(color: AppColors.red);
          }
          if (items.isEmpty) {
            return Text('Nothing yet.', style: AppText.body(size: 12.5));
          }
          return Column(children: [
            for (final f in items.take(30))
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.movie_outlined,
                    color: AppColors.textSecondary),
                title: Text(f.name,
                    style: AppText.body(size: 13, color: AppColors.white)),
                subtitle: Text(_date(f.at), style: AppText.body(size: 11.5)),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  await widget.account.clearMyMedia();
                  setState(() => _items = widget.account.myMedia());
                },
                child: Text('Clear this list',
                    style: AppText.body(size: 12.5, color: AppColors.red)),
              ),
            ),
          ]);
        },
      );
}

class _Privacy extends StatelessWidget {
  const _Privacy();

  @override
  Widget build(BuildContext context) => _Section(
        title: 'Your privacy',
        child: Text(
          'What is saved: your Google name, email and picture (from signing '
          'in), the titles in your My List, the films and episodes you played, '
          'and the names of files you played in My Media.\n'
          'What is not: your Google password (Obsidian never sees it), your '
          'files, your location, or anything about what you do outside this '
          'site. There are no ads and no tracking.\n'
          'Who can see it: only you. The database itself refuses to show one '
          'person\'s rows to anyone else.\n'
          'Your control: clear your history or My Media list above, sign out '
          'of any device, or delete the account and everything in it.',
          style: AppText.body(size: 12.5, height: 1.7),
        ),
      );
}

String _date(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

class _Section extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  const _Section({required this.title, this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) => _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(width: 18, height: 2, color: AppColors.red),
              const SizedBox(width: 10),
              Text(title, style: AppText.heading(size: 16, weight: 500)),
            ]),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(subtitle!, style: AppText.body(size: 12, height: 1.5)),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      );
}

/// Same card as the app's Diagnostics screen.
class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface45.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.white.withValues(alpha: 0.06)),
        ),
        child: child,
      );
}

/// Same outlined button as the app's Diagnostics screen: red on focus/hover.
class _Button extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool autofocus;
  final bool danger;

  const _Button({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.autofocus = false,
    this.danger = false,
  });

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final edge = widget.danger ? AppColors.red : AppColors.textSecondary;
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: _focused ? AppColors.red : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: _focused ? AppColors.red : edge, width: 2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(widget.icon, size: 18, color: AppColors.white),
            const SizedBox(width: 8),
            Text(widget.label,
                style: AppText.body(
                    size: 13, weight: 700, color: AppColors.white)),
          ]),
        ),
      ),
    );
  }
}
