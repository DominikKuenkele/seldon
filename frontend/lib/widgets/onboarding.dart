import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../screens/legal_page.dart';
import '../services/key_value_store.dart';
import '../services/legal_service.dart';
import 'coach_marks.dart';

class OnboardingTargets {
  final basketButton = GlobalKey();
  final shopButton = GlobalKey();
  final addButton = GlobalKey();
  final header = GlobalKey();
}

/// The first-start hints, one at a time: the tutorial, then the privacy card.
class Onboarding extends ChangeNotifier {
  static final tutorialSeen = OnceFlag('tutorial_seen');

  final String Function() language;
  final targets = OnboardingTargets();
  bool _firstLoadDone = false;
  bool _tutorialShowing = false;
  bool _showingAmountExample = false;
  String? _privacyNoticeUrl;

  Onboarding({required this.language}) {
    LegalService().addListener(_maybeShowPrivacyNotice);
  }

  bool get tutorialShowing => _tutorialShowing;
  bool get showingAmountExample => _showingAmountExample;
  String? get privacyNoticeUrl => _privacyNoticeUrl;

  /// Only a fresh start gets the tutorial; an existing user never sees it.
  void onFirstLoad({required bool hasBaskets}) {
    if (!tutorialSeen.isSet) {
      if (hasBaskets) {
        unawaited(tutorialSeen.set());
      } else {
        _tutorialShowing = true;
      }
    }
    _firstLoadDone = true;
    notifyListeners();
    _maybeShowPrivacyNotice();
  }

  void startTutorial() {
    _tutorialShowing = true;
    notifyListeners();
  }

  void endTutorial() {
    _tutorialShowing = false;
    _showingAmountExample = false;
    unawaited(tutorialSeen.set());
    notifyListeners();
    _maybeShowPrivacyNotice();
  }

  void _showAmountExample(bool show) {
    if (show == _showingAmountExample) return;
    _showingAmountExample = show;
    notifyListeners();
  }

  void dismissPrivacyNotice() {
    _privacyNoticeUrl = null;
    notifyListeners();
  }

  void _maybeShowPrivacyNotice() {
    final legal = LegalService();
    if (!_firstLoadDone || _tutorialShowing || legal.privacyNoticeSeen.isSet) {
      return;
    }
    final url = pickLegalUrl(legal.privacyUrls, language());
    if (url == null) return;
    unawaited(legal.privacyNoticeSeen.set());
    _privacyNoticeUrl = url;
    notifyListeners();
  }

  List<CoachStep> tutorialSteps(AppLocalizations l10n) => [
    CoachStep(
      targets.basketButton,
      l10n.tutorialBasketTitle,
      l10n.tutorialBasket,
      AppStyles.brandCoral,
      avoid: targets.addButton,
    ),
    CoachStep(
      targets.shopButton,
      l10n.tutorialShopTitle,
      l10n.tutorialShop,
      AppStyles.brandTealDeep,
      avoid: targets.addButton,
    ),
    CoachStep(
      targets.addButton,
      l10n.tutorialAddTitle,
      l10n.tutorialAdd,
      AppStyles.brandPink,
      circle: true,
      onShow: () => _showAmountExample(false),
    ),
    CoachStep(
      targets.addButton,
      l10n.tutorialAmountTitle,
      l10n.tutorialAmount,
      AppStyles.brandTeal,
      onShow: () => _showAmountExample(true),
    ),
    CoachStep(
      targets.header,
      l10n.tutorialSettingsTitle,
      l10n.tutorialSettings,
      AppStyles.brandAmberDeep,
      onShow: () => _showAmountExample(false),
    ),
  ];

  @override
  void dispose() {
    LegalService().removeListener(_maybeShowPrivacyNotice);
    super.dispose();
  }
}

/// Guests are created silently on first start, so this is where they first
/// learn that their lists are stored on the server.
class PrivacyNoticeCard extends StatelessWidget {
  final String privacyUrl;
  final VoidCallback onDismiss;

  const PrivacyNoticeCard({
    required this.privacyUrl,
    required this.onDismiss,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Material(
      elevation: 3,
      color: AppStyles.backgroundWhite,
      borderRadius: BorderRadius.circular(AppStyles.sheetRadius),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(l10n.privacyNotice),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () =>
                      openLegalPage(context, privacyUrl, l10n.legalPrivacy),
                  child: Text(l10n.legalPrivacy),
                ),
                TextButton(onPressed: onDismiss, child: Text(l10n.ok)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
