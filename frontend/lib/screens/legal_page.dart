import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../l10n/l10n.dart';
import '../services/legal_service.dart';
import '../widgets/markdown_view.dart';

/// The server's own pages open inside the app; an operator's own website opens
/// outside, since the app can't render arbitrary pages.
Future<void> openLegalPage(BuildContext context, String url, String title) {
  if (!isOwnLegalPage(url)) return launchUrl(legalPageUri(url));
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LegalPage(path: url, title: title),
    ),
  );
}

class LegalPage extends StatefulWidget {
  final String path;
  final String title;

  const LegalPage({required this.path, required this.title, super.key});

  @override
  State<LegalPage> createState() => _LegalPageState();
}

class _LegalPageState extends State<LegalPage> {
  late final Future<String?> _document = LegalService().document(widget.path);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: FutureBuilder<String?>(
        future: _document,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final markdown = snapshot.data;
          if (markdown == null) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.l10n.legalUnavailable,
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppConstants.maxContentWidth,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: SelectionArea(child: MarkdownView(markdown)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
