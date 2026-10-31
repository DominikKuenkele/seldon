import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/app_styles.dart';
import '../constants/app_theme.dart';
import '../l10n/l10n.dart';
import '../models/basket_metadata.dart';
import '../models/item.dart';
import '../models/item_entry.dart';
import '../models/shop_metadata.dart';
import '../services/api_service.dart';
import '../services/home_widgets.dart';
import '../services/key_value_store.dart';
import '../services/locale_service.dart';
import '../services/shopping_lists.dart';
import '../widgets/amount_pill.dart';
import '../widgets/morphing_fab.dart';
import '../widgets/search_suggestions.dart';
import '../widgets/selection_sheet.dart';
import '../widgets/toast.dart';

class WidgetPopupApp extends StatelessWidget {
  final WidgetPopupRequest request;

  const WidgetPopupApp({required this.request, super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppConstants.appName,
    color: Colors.transparent,
    locale: LocaleService().locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    localeResolutionCallback: resolveSupportedLocale,
    theme: appTheme,
    home: WidgetPopup(request: request),
  );
}

/// Over the home screen: the widget's own list, shop and add field, never the app's.
class WidgetPopup extends StatefulWidget {
  final WidgetPopupRequest request;
  final ApiService? api;
  final Future<ListWidgetConfig?> Function(int widgetId)? loadConfig;
  final Future<(String?, String?)> Function()? loadRememberedChoice;
  final Future<void> Function(ListWidgetConfig config)? onConfigured;
  final Future<void> Function()? afterAdd;
  final VoidCallback? onClose;

  const WidgetPopup({
    required this.request,
    this.api,
    this.loadConfig,
    this.loadRememberedChoice,
    this.onConfigured,
    this.afterAdd,
    this.onClose,
    super.key,
  });

  @override
  State<WidgetPopup> createState() => _WidgetPopupState();
}

class _WidgetPopupState extends State<WidgetPopup> {
  late final ApiService _api = widget.api ?? ApiService();
  late final ShoppingLists _lists = ShoppingLists(
    api: _api,
    storage: InMemoryKeyValueStore(),
  );
  late final Future<void> _ready = _load();
  final _textController = AmountHighlightingController();
  final _focusNode = FocusNode();
  var _config = const ListWidgetConfig(basketId: '', shopId: '');
  List<Item> _suggestions = [];
  String _lastSearchQuery = '';
  bool _closing = false;
  AppLifecycleListener? _lifecycle;

  // Adding to a deleted list would land in whichever list comes first.
  WidgetPopupKind get _kind =>
      widget.request.kind == WidgetPopupKind.add &&
          !_lists.baskets.any((basket) => basket.id == _config.basketId)
      ? WidgetPopupKind.basket
      : widget.request.kind;

  // MorphingFab is 86 px tall, its suggestions start at its middle.
  static const _inputCenter = 43.0;

  @override
  void initState() {
    super.initState();
    _textController.addListener(_onTextChanged);
    _ready.then(
      (_) {
        if (_kind == WidgetPopupKind.add) _focusOnceShown();
      },
      onError: (Object error) {
        debugPrint('[WidgetPopup] loading failed: $error');
        if (mounted) _close();
      },
    );
  }

  // Android ignores the keyboard until the window has focus, which a release build's
  // first frames come before; the app is resumed once it has.
  void _focusOnceShown() {
    if (!mounted) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      _lifecycle ??= AppLifecycleListener(
        onResume: () {
          _lifecycle?.dispose();
          _lifecycle = null;
          if (mounted) _focusNode.requestFocus();
        },
      );
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    _lists.dispose();
    _textController.removeListener(_onTextChanged);
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final config =
        await (widget.loadConfig ?? listWidgetConfig)(
          widget.request.widgetId,
        ) ??
        await _defaultConfig();
    if (config != null) {
      _config = config;
      _lists.openFromWidget(
        WidgetLaunch(basketId: config.basketId, shopId: config.shopId),
      );
    }
    await _lists.reload();
  }

  // The same choice publishing makes for this widget, so an item added before that
  // lands in the list the widget then shows.
  Future<ListWidgetConfig?> _defaultConfig() async {
    final (baskets, shops) = await (_api.listBaskets(), _api.listShops()).wait;
    final (basketId, shopId) =
        await (widget.loadRememberedChoice ?? ShoppingLists.rememberedChoice)();
    return defaultListWidgetConfig(
      baskets: baskets,
      shops: shops,
      rememberedBasketId: basketId,
      rememberedShopId: shopId,
    );
  }

  // Faded out before the window closes, so Android's closing animation has nothing to show.
  void _close() {
    if (_closing) return;
    _focusNode.unfocus();
    setState(() => _closing = true);
  }

  Future<void> _configure(ListWidgetConfig config) async {
    await (widget.onConfigured ?? _saveConfig)(config);
    _close();
  }

  Future<void> _saveConfig(ListWidgetConfig config) =>
      configureListWidget(widget.request.widgetId, config);

  void _onTextChanged() => _search(ItemEntry.parse(_textController.text).name);

  Future<void> _search(String query) async {
    _lastSearchQuery = query;
    final basketId = _lists.currentBasket?.id;
    if (query.trim().isEmpty || basketId == null) {
      setState(() => _suggestions = []);
      return;
    }
    try {
      final results = await _api.searchItems(query, basketId);
      if (_lastSearchQuery != query || !mounted) return;
      setState(() {
        _suggestions = results.take(AppConstants.maxSearchSuggestions).toList();
      });
    } catch (_) {
      if (_lastSearchQuery != query || !mounted) return;
      setState(() => _suggestions = []);
    }
  }

  void _submit() {
    final name = ItemEntry.parse(_textController.text).name;
    if (name.isEmpty) return;
    _add(name, canonicalItemId: suggestionNamed(_suggestions, name)?.id);
  }

  Future<void> _add(String name, {String? canonicalItemId}) async {
    final amount = ItemEntry.parse(_textController.text).amount;
    _textController.clear();
    _focusNode.requestFocus();
    try {
      final replaced = await _lists.addItem(
        name,
        amount: amount,
        canonicalItemId: canonicalItemId,
      );
      if (replaced != null && replaced.amount != amount && mounted) {
        showToast(
          context,
          replaced.amount.isEmpty
              ? context.l10n.amountSet(replaced.name, amount)
              : context.l10n.amountReplaced(
                  replaced.name,
                  replaced.amount,
                  amount,
                ),
        );
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
      return;
    }
    unawaited((widget.afterAdd ?? syncFromWidget)());
  }

  Future<void> _deleteSuggestion(String itemId) async {
    setState(() => _suggestions.removeWhere((item) => item.id == itemId));
    try {
      await _api.deleteItem(itemId);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AnimatedOpacity(
        opacity: _closing ? 0 : 1,
        duration: const Duration(milliseconds: 150),
        onEnd: () {
          if (_closing) (widget.onClose ?? SystemNavigator.pop)();
        },
        child: _buildPopup(),
      ),
    );
  }

  Widget _buildPopup() {
    return Scaffold(
      backgroundColor: Colors.black38,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _close,
            ),
          ),
          FutureBuilder(
            future: _ready,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done ||
                  snapshot.hasError) {
                return const SizedBox.shrink();
              }
              return ListenableBuilder(
                listenable: _lists,
                builder: (context, _) =>
                    _kind == WidgetPopupKind.add ? _buildAdd() : _buildChoice(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAdd() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppStyles.spacingLarge),
        child: LayoutBuilder(
          builder: (context, area) => Stack(
            children: [
              // In the app the page is white beside the field's rounded top,
              // where the suggestions' sides end.
              if (_suggestions.isNotEmpty)
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: _inputCenter,
                  height: MorphingFab.expandedHeight / 2,
                  child: ColoredBox(color: Colors.white),
                ),
              // Keyed, or the strip above appearing would rebuild the field and close
              // the keyboard.
              Positioned(
                key: const ValueKey('input'),
                left: 0,
                right: 0,
                bottom: 0,
                child: MorphingFab(
                  isExpanded: true,
                  animation: kAlwaysCompleteAnimation,
                  controller: _textController,
                  focusNode: _focusNode,
                  onTap: () {},
                  onSubmit: _submit,
                ),
              ),
              if (_suggestions.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: _inputCenter,
                  child: SearchSuggestions(
                    items: _suggestions,
                    availableHeight:
                        area.maxHeight -
                        _inputCenter -
                        MorphingFab.expandedHeight / 2 -
                        AppStyles.spacingSmall,
                    onSelect: (item) =>
                        _add(item.name, canonicalItemId: item.id),
                    onDelete: _deleteSuggestion,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChoice() {
    final l10n = context.l10n;
    final config = _config;
    final Widget sheet;
    if (_kind == WidgetPopupKind.basket) {
      sheet = SelectionSheet<BasketMetadata>(
        key: const ValueKey('baskets'),
        title: l10n.selectBasket,
        emptyText: l10n.emptyNoBaskets,
        createLabel: l10n.createBasket,
        createHint: l10n.basketNameHint,
        items: _lists.baskets,
        isLoading: _lists.isLoadingLists,
        getLabel: (basket) => basket.name,
        getId: (basket) => basket.id,
        selectedId: config.basketId,
        icon: Icons.shopping_basket,
        onSelect: (basket) => _configure(
          ListWidgetConfig(basketId: basket.id, shopId: config.shopId),
        ),
      );
    } else {
      sheet = SelectionSheet<ShopMetadata>(
        key: const ValueKey('shops'),
        title: l10n.selectShop,
        emptyText: l10n.emptyNoShops,
        createLabel: l10n.createShop,
        createHint: l10n.shopNameHint,
        items: _lists.shops,
        isLoading: _lists.isLoadingLists,
        getLabel: (shop) => shop.name,
        getId: (shop) => shop.id,
        selectedId: config.shopId,
        icon: Icons.store,
        onSelect: (shop) => _configure(
          ListWidgetConfig(basketId: config.basketId, shopId: shop.id),
        ),
      );
    }
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppConstants.maxContentWidth,
        ),
        child: sheet,
      ),
    );
  }
}
