import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../screens/legal_page.dart';
import '../services/legal_service.dart';

class LegalLinks extends StatelessWidget {
  final WrapAlignment alignment;

  const LegalLinks({this.alignment = WrapAlignment.center, super.key});

  @override
  Widget build(BuildContext context) {
    final legal = LegalService();
    final language = Localizations.localeOf(context).languageCode;
    return ListenableBuilder(
      listenable: legal,
      builder: (context, _) {
        final imprint = pickLegalUrl(legal.imprintUrls, language);
        final privacy = pickLegalUrl(legal.privacyUrls, language);
        return Wrap(
          alignment: alignment,
          children: [
            if (imprint != null)
              _link(context, context.l10n.legalImprint, imprint),
            if (privacy != null)
              _link(context, context.l10n.legalPrivacy, privacy),
          ],
        );
      },
    );
  }

  Widget _link(BuildContext context, String label, String url) => TextButton(
    onPressed: () => openLegalPage(context, url, label),
    child: Text(label),
  );
}
