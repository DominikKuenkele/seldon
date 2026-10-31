import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

import '../l10n/l10n.dart';
import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/shop_metadata.dart';
import 'api_service.dart';
import 'connectivity_service.dart';
import 'locale_service.dart';
import 'replica_repository.dart';
import 'server_config.dart';
import 'shopping_lists.dart';
import 'sync_service.dart';

const _receiver = 'de.dominikkuenkele.seldon.widget.ListWidgetReceiver';
const _syncedAtKey = 'synced_at';

bool get homeWidgetsSupported => !kIsWeb && Platform.isAndroid;

class ListWidgetConfig {
  final String basketId;
  final String shopId;

  const ListWidgetConfig({required this.basketId, required this.shopId});

  static String key(int widgetId) => 'widget_config_$widgetId';

  String toJson() => jsonEncode({'basketId': basketId, 'shopId': shopId});

  static ListWidgetConfig? fromJson(String? raw) {
    if (raw == null) return null;
    final json = jsonDecode(raw) as Map<String, dynamic>;
    return ListWidgetConfig(
      basketId: json['basketId'] as String,
      shopId: json['shopId'] as String,
    );
  }
}

Map<String, Object> listWidgetContent({
  required AppLocalizations l10n,
  required String languageTag,
  required ListWidgetConfig config,
  required String? basketName,
  required String? shopName,
  required List<BasketItem> items,
  required List<String> shopOrder,
  required DateTime? syncedAt,
  DateTime? now,
}) {
  final exists = basketName != null && shopName != null;
  return {
    'basketId': basketName == null ? '' : config.basketId,
    'shopId': shopName == null ? '' : config.shopId,
    'basketName': basketName ?? l10n.noBasket,
    'shopName': shopName ?? l10n.noShop,
    'items': [
      if (exists)
        for (final item in items)
          {'id': item.itemId, 'name': item.name, 'amount': item.amount},
    ],
    'sortedCount': exists ? countInShopOrder(items, shopOrder) : 0,
    'emptyText': exists ? l10n.widgetAllDone : l10n.widgetListGone,
    'unsortedLabel': l10n.unsortedLabel,
    'asOf': syncedAt == null
        ? ''
        : l10n.widgetAsOf(
            _syncTime(syncedAt, now ?? DateTime.now(), languageTag),
          ),
  };
}

Map<String, Object> listWidgetPlaceholder(AppLocalizations l10n) => {
  'basketId': '',
  'shopId': '',
  'basketName': l10n.noBasket,
  'shopName': l10n.noShop,
  'items': <Object>[],
  'sortedCount': 0,
  'emptyText': l10n.widgetSetupNeedsData,
  'unsortedLabel': '',
  'asOf': '',
};

/// A new widget shows what the app last showed, so it needs no setup.
ListWidgetConfig? defaultListWidgetConfig({
  required List<BasketMetadata> baskets,
  required List<ShopMetadata> shops,
  required String? rememberedBasketId,
  required String? rememberedShopId,
}) {
  String? pick(List<String> ids, String? remembered) =>
      ids.contains(remembered) ? remembered : ids.firstOrNull;
  final basketId = pick([for (final b in baskets) b.id], rememberedBasketId);
  final shopId = pick([for (final s in shops) s.id], rememberedShopId);
  if (basketId == null || shopId == null) return null;
  return ListWidgetConfig(basketId: basketId, shopId: shopId);
}

Future<void> configureListWidget(int widgetId, ListWidgetConfig config) async {
  await HomeWidget.saveWidgetData(
    ListWidgetConfig.key(widgetId),
    config.toJson(),
  );
  await publishHomeWidgets();
}

// Without the day, a sync from days ago would look current.
String _syncTime(DateTime syncedAt, DateTime now, String languageTag) {
  final today = DateTime(now.year, now.month, now.day);
  final format = !syncedAt.isBefore(today)
      ? DateFormat.Hm(languageTag)
      : syncedAt.isAfter(today.subtract(const Duration(days: 6)))
      ? DateFormat.E(languageTag).add_Hm()
      : DateFormat.MMMd(languageTag).add_Hm();
  return format.format(syncedAt);
}

/// Runs one task at a time, and a task asked for while another waits joins that one:
/// each run reads the newest data, so an older run can't finish last with stale content.
class CoalescedRuns {
  Future<void> _last = Future.value();
  Future<void>? _waiting;

  Future<void> run(Future<void> Function() task) {
    final waiting = _waiting;
    if (waiting != null) return waiting;
    final next = _last.then((_) {
      _waiting = null;
      return task();
    });
    _waiting = next;
    _last = next.catchError((Object _) {});
    return next;
  }
}

final _publishing = CoalescedRuns();

Future<void> publishHomeWidgets({DateTime? syncedAt}) async {
  if (!homeWidgetsSupported) return;
  if (syncedAt != null) {
    await HomeWidget.saveWidgetData(
      _syncedAtKey,
      syncedAt.millisecondsSinceEpoch,
    );
  }
  try {
    await _publishing.run(_publish);
  } catch (error) {
    // Callers don't wait for it; the next local change or sync publishes again.
    debugPrint('[HomeWidgets] publish failed: $error');
  }
}

/// Saves a widget's content unless it is unchanged, which spares the redraw.
Future<bool> saveWidgetContent(
  int widgetId,
  Map<String, Object> content,
) async {
  final key = 'widget_$widgetId';
  final encoded = jsonEncode(content);
  if (await HomeWidget.getWidgetData<String>(key) == encoded) return false;
  await HomeWidget.saveWidgetData(key, encoded);
  return true;
}

Future<void> _publish() async {
  final widgets = await HomeWidget.getInstalledWidgets();
  if (widgets.isEmpty) return;
  final replica = ReplicaRepository();
  final shopList = await replica.listShops();
  final basketList = await replica.listBaskets();
  final shops = {for (final shop in shopList) shop.id: shop};
  final baskets = {for (final basket in basketList) basket.id: basket};
  final (rememberedBasketId, rememberedShopId) =
      await ShoppingLists.rememberedChoice();
  final languageTag = LocaleService().displayedLanguageTag;
  await initializeDateFormatting(languageTag);
  final l10n = lookupAppLocalizations(
    resolveSupportedLocale(
      Locale(languageTag.split('-').first),
      AppLocalizations.supportedLocales,
    ),
  );
  final syncedAtMs = await HomeWidget.getWidgetData<int>(_syncedAtKey);
  var changed = false;
  for (final widget in widgets) {
    final widgetId = widget.androidWidgetId;
    if (widgetId == null) continue;
    var config = await listWidgetConfig(widgetId);
    if (config == null) {
      config = defaultListWidgetConfig(
        baskets: basketList,
        shops: shopList,
        rememberedBasketId: rememberedBasketId,
        rememberedShopId: rememberedShopId,
      );
      if (config == null) {
        changed |= await saveWidgetContent(
          widgetId,
          listWidgetPlaceholder(l10n),
        );
        continue;
      }
      await HomeWidget.saveWidgetData(
        ListWidgetConfig.key(widgetId),
        config.toJson(),
      );
    }
    final basket = baskets[config.basketId];
    final shop = shops[config.shopId];
    final exists = basket != null && shop != null;
    final contents = exists
        ? await replica.getBasket(basket.id, shopId: shop.id)
        : null;
    final content = listWidgetContent(
      l10n: l10n,
      languageTag: languageTag,
      config: config,
      basketName: basket?.name,
      shopName: shop?.name,
      items: contents?.items ?? const [],
      shopOrder: exists ? await replica.shopItemOrder(shop.id) : const [],
      syncedAt: syncedAtMs == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(syncedAtMs),
    );
    changed |= await saveWidgetContent(widgetId, content);
  }
  if (changed) await HomeWidget.updateWidget(qualifiedAndroidName: _receiver);
}

Future<void> registerHomeWidgetCallback() async {
  if (!homeWidgetsSupported) return;
  await HomeWidget.registerInteractivityCallback(homeWidgetCallback);
}

/// Runs in a background engine, without the app: ticking off, deleting, a new widget's first
/// content and the periodic sync.
@pragma('vm:entry-point')
Future<void> homeWidgetCallback(Uri? uri) async {
  WidgetsFlutterBinding.ensureInitialized();
  await ServerConfig.load();
  await LocaleService().loadCached();
  switch (uri?.host) {
    case 'consume' || 'remove':
      final widgetId = int.tryParse(uri!.queryParameters['widget'] ?? '');
      final itemId = uri.queryParameters['item'];
      if (widgetId == null || itemId == null) return;
      final config = await listWidgetConfig(widgetId);
      if (config == null) return;
      if (uri.host == 'consume') {
        await ApiService().consumeItem(config.basketId, itemId, config.shopId);
      } else {
        await ApiService().removeItemFromBasket(config.basketId, itemId);
      }
      await publishHomeWidgets();
      await syncFromWidget();
    case 'publish':
      await publishHomeWidgets();
    case 'sync':
      await syncFromWidget();
    // Publishing even when the sync failed ends the widget's "updating".
    case 'refresh':
      await syncFromWidget();
      await publishHomeWidgets();
  }
}

Future<void> syncFromWidget() async {
  await ConnectivityService().forceCheck();
  await SyncService().sync(force: true);
}

/// `seldon-widget://open?basket=…&shop=…` from a tap on the widget.
class WidgetLaunch {
  final String basketId;
  final String shopId;

  const WidgetLaunch({required this.basketId, required this.shopId});

  static WidgetLaunch? parse(Uri? uri) {
    if (uri == null || uri.scheme != 'seldon-widget' || uri.host != 'open') {
      return null;
    }
    final basketId = uri.queryParameters['basket'] ?? '';
    if (basketId.isEmpty) return null;
    return WidgetLaunch(
      basketId: basketId,
      shopId: uri.queryParameters['shop'] ?? '',
    );
  }
}

// The launch intent stays the same for the whole process, so a later list screen (after
// signing in) must not apply it again.
bool _initialLaunchTaken = false;

Stream<WidgetLaunch> widgetLaunches() async* {
  if (!homeWidgetsSupported) return;
  if (!_initialLaunchTaken) {
    _initialLaunchTaken = true;
    final initial = WidgetLaunch.parse(
      await HomeWidget.initiallyLaunchedFromHomeWidget(),
    );
    if (initial != null) yield initial;
  }
  await for (final uri in HomeWidget.widgetClicked) {
    final launch = WidgetLaunch.parse(uri);
    if (launch != null) yield launch;
  }
}

enum WidgetPopupKind { add, basket, shop }

/// `seldon-widget://popup?widget=…&show=…`, from `WidgetPopupActivity`.
class WidgetPopupRequest {
  final int widgetId;
  final WidgetPopupKind kind;

  const WidgetPopupRequest({required this.widgetId, required this.kind});

  static WidgetPopupRequest? parse(Uri? uri) {
    if (uri == null || uri.scheme != 'seldon-widget' || uri.host != 'popup') {
      return null;
    }
    final widgetId = int.tryParse(uri.queryParameters['widget'] ?? '');
    final kind = WidgetPopupKind.values
        .where((kind) => kind.name == uri.queryParameters['show'])
        .firstOrNull;
    if (widgetId == null || kind == null) return null;
    return WidgetPopupRequest(widgetId: widgetId, kind: kind);
  }
}

Future<ListWidgetConfig?> listWidgetConfig(int widgetId) async =>
    ListWidgetConfig.fromJson(
      await HomeWidget.getWidgetData<String>(ListWidgetConfig.key(widgetId)),
    );
