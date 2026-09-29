import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../services/legal_service.dart';

class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});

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
          alignment: WrapAlignment.center,
          children: [
            if (imprint != null) _link(context.l10n.legalImprint, imprint),
            if (privacy != null) _link(context.l10n.legalPrivacy, privacy),
          ],
        );
      },
    );
  }

  Widget _link(String label, String url) => TextButton(
    onPressed: () => launchUrl(Uri.parse(url)),
    child: Text(label),
  );
}
