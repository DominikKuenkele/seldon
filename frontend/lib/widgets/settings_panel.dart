import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/profile.dart';
import '../services/app_update.dart';
import '../services/auth_service.dart';
import '../services/locale_service.dart';
import '../services/server_config.dart';
import 'legal_links.dart';
import 'seldon_mark.dart';
import 'server_dialog.dart';
import 'sheet_handle.dart';
import 'toast.dart';
import 'vertical_swipe_detector.dart';

void showSettingsPanel(
  BuildContext context, {
  required Profile profile,
  required VoidCallback onAccount,
  required VoidCallback onTutorial,
  required VoidCallback? onWhatsNew,
  required VoidCallback onServerChanged,
}) {
  void closeThen(BuildContext panelContext, VoidCallback action) {
    Navigator.pop(panelContext);
    action();
  }

  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 300),
    pageBuilder: (panelContext, animation, secondaryAnimation) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.maxContentWidth,
        ),
        child: Material(
          color: Colors.transparent,
          child: _SettingsPanel(
            profile: profile,
            onClose: () => Navigator.pop(panelContext),
            onCreateAccount: () => closeThen(
              panelContext,
              () => Navigator.of(context).pushNamed('/auth'),
            ),
            onAccount: () => closeThen(panelContext, onAccount),
            onLanguage: () =>
                closeThen(panelContext, () => _showLanguagePicker(context)),
            onServer: () => closeThen(
              panelContext,
              () => changeServer(context, onSwitched: onServerChanged),
            ),
            onTutorial: () => closeThen(panelContext, onTutorial),
            onWhatsNew: onWhatsNew == null
                ? null
                : () => closeThen(panelContext, onWhatsNew),
            onAbout: () => closeThen(panelContext, () => _showAbout(context)),
          ),
        ),
      ),
    ),
    transitionBuilder: (context, animation, secondaryAnimation, child) =>
        SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        ),
  );
}

class _SettingsPanel extends StatelessWidget {
  final Profile profile;
  final VoidCallback onClose;
  final VoidCallback onCreateAccount;
  final VoidCallback onAccount;
  final VoidCallback onLanguage;
  final VoidCallback onServer;
  final VoidCallback onTutorial;
  final VoidCallback? onWhatsNew;
  final VoidCallback onAbout;

  const _SettingsPanel({
    required this.profile,
    required this.onClose,
    required this.onCreateAccount,
    required this.onAccount,
    required this.onLanguage,
    required this.onServer,
    required this.onTutorial,
    required this.onWhatsNew,
    required this.onAbout,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tiles = [
      ?_updateTile(context),
      if (profile.isGuest)
        _tile(
          Icons.person_outline,
          l10n.accountCreate,
          onCreateAccount,
          subtitle: l10n.accountGuest,
        )
      else
        _tile(
          Icons.person_outline,
          l10n.account,
          onAccount,
          subtitle: profile.email ?? '',
        ),
      _tile(
        Icons.language,
        l10n.language,
        onLanguage,
        subtitle: _languageLabel(context, LocaleService().language),
      ),
      if (ServerConfig.isChoosable)
        _tile(Icons.dns, l10n.server, onServer, subtitle: ServerConfig.url),
      _tile(Icons.help_outline, l10n.tutorial, onTutorial),
      if (onWhatsNew case final onWhatsNew?)
        _tile(Icons.new_releases_outlined, l10n.whatsNew, onWhatsNew),
      _tile(Icons.info_outline, l10n.about, onAbout),
    ];
    final twoColumns =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return VerticalSwipeDetector(
      onSwipeUp: onClose,
      child: Material(
        color: AppStyles.backgroundWhite,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(AppStyles.sheetRadius),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(height: MediaQuery.paddingOf(context).top + 16),
            Text(l10n.settings, style: AppStyles.sheetTitleStyle),
            const SizedBox(height: 8),
            const SheetHandle(),
            SizedBox(
              height: twoColumns
                  ? AppStyles.spacingSmall
                  : AppStyles.spacingLarge,
            ),
            if (twoColumns)
              LayoutBuilder(
                builder: (context, constraints) => Wrap(
                  children: [
                    for (final tile in tiles)
                      SizedBox(width: constraints.maxWidth / 2, child: tile),
                  ],
                ),
              )
            else
              ...tiles,
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget? _updateTile(BuildContext context) {
    final l10n = context.l10n;
    final url = AppUpdateService().updateUrl;
    final openUpdate = kIsWeb || url == null ? null : () => launchUrl(url);
    return switch (AppUpdateService().value) {
      AppUpdate.none => null,
      AppUpdate.recommended => _tile(
        Icons.system_update,
        l10n.updateRecommended,
        openUpdate,
        subtitle: kIsWeb
            ? l10n.updateRecommendedWeb
            : l10n.updateRecommendedApp,
      ),
      AppUpdate.required => _tile(
        Icons.system_update,
        l10n.updateRequired,
        openUpdate,
        subtitle: l10n.updateRequiredHint,
        color: AppStyles.danger,
      ),
    };
  }

  Widget _tile(
    IconData icon,
    String title,
    VoidCallback? onTap, {
    String? subtitle,
    Color color = AppStyles.primaryBlack,
  }) => ListTile(
    leading: Icon(icon, color: color),
    title: Text(title, style: TextStyle(color: color)),
    subtitle: subtitle == null ? null : Text(subtitle),
    onTap: onTap,
  );
}

String _languageLabel(BuildContext context, String? language) {
  if (language == null) return context.l10n.languageSystemDefault;
  final locale = localeFromTag(language);
  return AppLocalizations.delegate.isSupported(locale)
      ? lookupAppLocalizations(locale).languageName
      : language;
}

Future<void> _showLanguagePicker(BuildContext context) async {
  final current = LocaleService().language;
  final options = <String?>[
    null,
    ...AppLocalizations.supportedLocales.map((l) => l.toLanguageTag()),
  ];
  final chosen = await showDialog<({String? language})>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(dialogContext.l10n.language),
      children: [
        for (final option in options)
          SimpleDialogOption(
            onPressed: () =>
                Navigator.of(dialogContext).pop((language: option)),
            child: Row(
              children: [
                Expanded(child: Text(_languageLabel(dialogContext, option))),
                if (option == current) const Icon(Icons.check),
              ],
            ),
          ),
      ],
    ),
  );
  if (chosen == null || chosen.language == current) return;
  try {
    await LocaleService().setLanguage(chosen.language);
  } on AuthException catch (e) {
    if (!context.mounted) return;
    showToast(
      context,
      context.l10n.languageNotSaved(context.l10n.authError(e.error)),
    );
  }
}

void _showAbout(BuildContext context) => showAboutDialog(
  context: context,
  applicationName: AppConstants.appName,
  applicationIcon: const SeldonMark(size: 32),
  applicationLegalese: AppConstants.legalese,
  children: [
    const SizedBox(height: 16),
    Center(
      child: TextButton.icon(
        icon: SvgPicture.asset(
          'assets/gitlab-logo-500-rgb.svg',
          width: 20,
          height: 20,
        ),
        label: Text(context.l10n.sourceCode),
        onPressed: () => launchUrl(Uri.parse(AppConstants.sourceCodeUrl)),
      ),
    ),
    const LegalLinks(),
  ],
);
