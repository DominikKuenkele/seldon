import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/item.dart';
import '../models/profile.dart';
import '../models/shop_metadata.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/debug_service.dart';
import '../services/legal_service.dart';
import '../services/locale_service.dart';
import '../services/profile_service.dart';
import '../services/server_config.dart';
import '../services/sync_events_service.dart';
import '../services/sync_service.dart';
import '../widgets/account_sheet.dart';
import '../widgets/bottom_action_bar.dart';
import '../widgets/debug_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/seldon_mark.dart';
import '../widgets/selection_sheet.dart';
import '../widgets/legal_links.dart';
import 'legal_page.dart';
import '../widgets/share_sheet.dart';
import '../widgets/sheet_handle.dart';
import '../widgets/shopping_item_card.dart';

class ShoppingListScreen extends StatefulWidget {
  const ShoppingListScreen({super.key});

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();
  final AuthService _authService = AuthService();
  final SyncService _syncService = SyncService();
  final DebugService _debugService = DebugService();
  final SyncEventsService _syncEvents = SyncEventsService();
  late final AppLifecycleListener _lifecycleListener;
  final TextEditingController _textController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  StreamSubscription<void>? _dataRefreshSubscription;
  StreamSubscription<SyncRejection>? _rejectionSubscription;
  StreamSubscription<void>? _authenticationFailureSubscription;

  Basket? basket;
  List<BasketMetadata> baskets = [];
  String currentBasketId = '';
  List<ShopMetadata> shops = [];
  String currentShopId = '';
  bool isLoading = true;
  bool isLoadingBaskets = true;
  bool isLoadingShops = true;
  String? errorMessage;
  bool isFabExpanded = false;
  List<Item> suggestions = [];
  String _lastSearchQuery = '';
  Map<String, bool> consumedItems = {};
  Map<String, bool> slidingItems = {};
  Map<String, bool> deletingItems = {};
  List<String> shopOrder = [];

  late AnimationController _fabAnimationController;
  late Animation<double> _fabAnimation;

  @override
  void initState() {
    super.initState();
    _loadBaskets();
    _loadShops();
    _textController.addListener(_onSearchChanged);
    _focusNode.addListener(_onFocusChanged);
    _initializeAnimation();
    _setupSyncListener();
    _debugService.addListener(_onDebugChanged);
    LegalService().addListener(_showPrivacyNoticeOnce);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _showPrivacyNoticeOnce(),
    );
    refreshProfile();
    _syncEvents.start();
    // Only while visible: the OS suspends backgrounded apps anyway.
    _lifecycleListener = AppLifecycleListener(
      onShow: () {
        _syncService.sync(force: true);
        _syncEvents.start();
        refreshProfile();
      },
      onHide: _syncEvents.stop,
    );
  }

  void _onDebugChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _changeServer() async {
    final url = await showDialog<String>(
      context: context,
      builder: (context) => const _ServerDialog(),
    );
    if (url == null || url == ServerConfig.url || !mounted) return;
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.server),
        content: Text(l10n.serverSwitchWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.serverSwitch),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await AuthService().logout();
    await ServerConfig.choose(url);
    await LegalService().forget();
    unawaited(LegalService().refresh());
    if (mounted) _startOver();
  }

  /// Guests are created silently on first start, so this is where they first learn
  /// that their lists are stored on the server.
  void _showPrivacyNoticeOnce() {
    final legal = LegalService();
    if (!mounted || legal.privacyNoticeSeen) return;
    final language = Localizations.localeOf(context).languageCode;
    final privacyUrl = pickLegalUrl(legal.privacyUrls, language);
    if (privacyUrl == null) return;
    unawaited(legal.markPrivacyNoticeSeen());
    final messenger = ScaffoldMessenger.of(context);
    messenger.showMaterialBanner(
      MaterialBanner(
        content: Text(context.l10n.privacyNotice),
        actions: [
          TextButton(
            onPressed: () =>
                openLegalPage(context, privacyUrl, context.l10n.legalPrivacy),
            child: Text(context.l10n.legalPrivacy),
          ),
          TextButton(
            onPressed: messenger.hideCurrentMaterialBanner,
            child: Text(context.l10n.ok),
          ),
        ],
      ),
    );
  }

  void _setupSyncListener() {
    _dataRefreshSubscription = _syncService.dataRefreshStream.listen((_) {
      if (mounted) {
        // Not _loadData directly: it could still carry the id of a basket this sync deleted.
        _loadBaskets();
        _loadShops();
      }
    });
    _rejectionSubscription = _syncService.rejectionStream.listen((rejection) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.changeNotSaved(
              context.l10n.rejectionReason(rejection.code),
            ),
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    });
    _authenticationFailureSubscription = _syncService
        .authenticationFailureStream
        .listen((_) {
          if (mounted) _startOver();
        });
  }

  void _startOver() {
    LocaleService().applyAccountLanguage(null);
    Navigator.of(context).pushReplacementNamed('/');
  }

  void _initializeAnimation() {
    _fabAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _fabAnimation = CurvedAnimation(
      parent: _fabAnimationController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _dataRefreshSubscription?.cancel();
    _rejectionSubscription?.cancel();
    _authenticationFailureSubscription?.cancel();
    _debugService.removeListener(_onDebugChanged);
    LegalService().removeListener(_showPrivacyNoticeOnce);
    _lifecycleListener.dispose();
    _syncEvents.stop();
    _textController.removeListener(_onSearchChanged);
    _focusNode.removeListener(_onFocusChanged);
    _textController.dispose();
    _focusNode.dispose();
    _fabAnimationController.dispose();
    super.dispose();
  }

  void _onSearchChanged() => _searchItems(_textController.text);

  void _onFocusChanged() {
    if (!_focusNode.hasFocus && isFabExpanded) {
      _collapseFab();
    }
  }

  Future<void> _searchItems(String query) async {
    _lastSearchQuery = query;

    if (query.trim().isEmpty) {
      setState(() => suggestions = []);
      return;
    }

    if (currentBasketId.isEmpty) {
      setState(() => suggestions = []);
      return;
    }

    try {
      final results = await _apiService.searchItems(query, currentBasketId);
      if (_lastSearchQuery != query || !mounted) return;
      setState(() {
        suggestions = results.take(AppConstants.maxSearchSuggestions).toList();
      });
    } on UnauthorizedException {
      await _authService.invalidateSession();
      if (mounted) _startOver();
    } catch (e) {
      if (_lastSearchQuery != query || !mounted) return;
      setState(() => suggestions = []);
    }
  }

  Future<void> _loadBaskets() async {
    setState(() => isLoadingBaskets = true);

    try {
      final loadedBaskets = await _apiService.listBaskets();
      if (!mounted) return;
      final selectedBasketGone =
          currentBasketId.isNotEmpty &&
          !loadedBaskets.any((b) => b.id == currentBasketId);
      setState(() {
        baskets = loadedBaskets;
        isLoadingBaskets = false;
        if (baskets.isNotEmpty &&
            (currentBasketId.isEmpty || selectedBasketGone)) {
          currentBasketId = baskets.first.id;
          consumedItems.clear();
        } else if (selectedBasketGone) {
          currentBasketId = '';
          basket = null;
          isLoading = false;
          consumedItems.clear();
        }
      });
      // Also without any basket, so the initial loading state ends.
      await _loadData();
    } on UnauthorizedException {
      if (mounted) setState(() => isLoadingBaskets = false);
      await _authService.invalidateSession();
      if (mounted) _startOver();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        isLoadingBaskets = false;
        isLoading = false;
      });
    }
  }

  Future<void> _loadShops() async {
    setState(() => isLoadingShops = true);

    try {
      final loadedShops = await _apiService.listShops();
      if (!mounted) return;
      final selectedShopGone =
          currentShopId.isNotEmpty &&
          !loadedShops.any((s) => s.id == currentShopId);
      setState(() {
        shops = loadedShops;
        isLoadingShops = false;
        if (shops.isNotEmpty && (currentShopId.isEmpty || selectedShopGone)) {
          currentShopId = shops.first.id;
        } else if (selectedShopGone) {
          currentShopId = '';
        }
      });
    } on UnauthorizedException {
      if (mounted) setState(() => isLoadingShops = false);
      await _authService.invalidateSession();
      if (mounted) _startOver();
    } catch (_) {
      if (mounted) setState(() => isLoadingShops = false);
    }
  }

  Future<void> _loadData() async {
    final basketId = currentBasketId;
    if (basketId.isEmpty) {
      setState(() => isLoading = false);
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final loadedBasket = await _apiService.getBasket(
        basketId,
        shopId: currentShopId.isEmpty ? null : currentShopId,
      );
      final loadedShopOrder = currentShopId.isEmpty
          ? <String>[]
          : await _apiService.shopItemOrder(currentShopId);
      // The selection changed while loading, so this result is stale.
      if (!mounted || basketId != currentBasketId) return;
      setState(() {
        basket = loadedBasket;
        shopOrder = loadedShopOrder;
        isLoading = false;
      });
    } on UnauthorizedException {
      setState(() => isLoading = false);
      await _authService.invalidateSession();
      if (mounted) _startOver();
    } catch (e) {
      setState(() {
        errorMessage = context.l10n.errorLoadFailed;
        isLoading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (!ConnectivityService().isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.offlineShowingLastSynced)),
      );
    }
    await _syncService.sync(force: true);
    if (!mounted) return;
    await Future.wait([_loadBaskets(), _loadShops()]);
  }

  void _handleItemSelection(String itemName) async {
    // Keeps the keyboard open.
    if (!_focusNode.hasFocus) {
      _focusNode.requestFocus();
    }

    _textController.clear();

    setState(() {
      suggestions = [];
    });

    await _addItemToBasket(itemName);
  }

  Future<void> _toggleItemConsumption(String itemId) async {
    if (consumedItems[itemId] ?? false) return;

    if (currentShopId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.selectShopBeforeConsuming)),
      );
      return;
    }

    final basketId = currentBasketId;
    final shopId = currentShopId;

    setState(() => consumedItems[itemId] = true);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;

    setState(() => slidingItems[itemId] = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      await _apiService.consumeItem(basketId, itemId, shopId);
      if (mounted && basket?.id == basketId) {
        setState(() {
          consumedItems.remove(itemId);
          slidingItems.remove(itemId);
          basket = Basket(
            id: basket!.id,
            name: basket!.name,
            items: basket!.items
                .where((item) => item.itemId != itemId)
                .toList(),
          );
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          consumedItems[itemId] = false;
          slidingItems[itemId] = false;
        });
        await _loadData();
      }
    }
  }

  Future<void> _deleteItem(String itemId) async {
    if (deletingItems[itemId] ?? false) return;

    final basketId = currentBasketId;
    setState(() => deletingItems[itemId] = true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      await _apiService.removeItemFromBasket(basketId, itemId);
      if (mounted && basket?.id == basketId) {
        setState(() {
          deletingItems.remove(itemId);
          basket = Basket(
            id: basket!.id,
            name: basket!.name,
            items: basket!.items
                .where((item) => item.itemId != itemId)
                .toList(),
          );
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => deletingItems[itemId] = false);
        await _loadData();
      }
    }
  }

  Future<void> _swipeDeleteItem(String itemId) async {
    final basketId = currentBasketId;
    try {
      await _apiService.removeItemFromBasket(basketId, itemId);
      if (mounted && basket?.id == basketId) {
        setState(() {
          basket = Basket(
            id: basket!.id,
            name: basket!.name,
            items: basket!.items
                .where((item) => item.itemId != itemId)
                .toList(),
          );
        });
      }
    } catch (e) {
      if (mounted) {
        await _loadData();
      }
    }
  }

  Future<void> _deleteSearchItem(String itemId) async {
    try {
      await _apiService.deleteItem(itemId);
      if (mounted) {
        setState(() {
          suggestions.removeWhere((item) => item.id == itemId);
        });
      }
    } catch (_) {}
  }

  Future<void> _addItemToBasket(String itemName) async {
    if (currentBasketId.isEmpty) return;

    try {
      await _apiService.addItemToBasket(currentBasketId, itemName);
      await _loadData();
    } catch (_) {}
  }

  void _expandFab() {
    setState(() => isFabExpanded = true);
    _fabAnimationController.forward();
    _focusNode.requestFocus();
  }

  void _collapseFab() {
    setState(() {
      isFabExpanded = false;
      _textController.clear();
      suggestions = [];
    });
    _fabAnimationController.reverse();
    _focusNode.unfocus();
  }

  void _submitItem() {
    final itemName = _textController.text.trim();
    if (itemName.isNotEmpty) {
      // Keeps the keyboard open.
      _focusNode.requestFocus();
      _handleItemSelection(itemName);
    }
  }

  void _switchBasket(BasketMetadata basketMeta) {
    Navigator.of(context).pop();
    if (basketMeta.id != currentBasketId) {
      setState(() {
        currentBasketId = basketMeta.id;
        consumedItems.clear();
      });
      _loadData();
    }
  }

  void _switchShop(ShopMetadata shopMeta) {
    Navigator.of(context).pop();
    if (shopMeta.id != currentShopId) {
      setState(() => currentShopId = shopMeta.id);
      _loadData();
    }
  }

  Future<void> _createBasket() async {
    Navigator.of(context).pop();
    final name = await _showNameInputDialog(
      context.l10n.createBasket,
      context.l10n.basketNameHint,
    );
    if (name != null && name.isNotEmpty) {
      try {
        final newBasketId = await _apiService.createBasket(name);
        await _loadBaskets();
        if (!mounted) return;
        setState(() {
          currentBasketId = newBasketId;
          consumedItems.clear();
        });
        await _loadData();
      } catch (_) {}
    }
  }

  Future<void> _createShop() async {
    Navigator.of(context).pop();
    final name = await _showNameInputDialog(
      context.l10n.createShop,
      context.l10n.shopNameHint,
    );
    if (name != null && name.isNotEmpty) {
      try {
        final newShopId = await _apiService.createShop(name);
        await _loadShops();
        if (!mounted) return;
        setState(() => currentShopId = newShopId);
      } catch (_) {}
    }
  }

  Future<bool> _confirmDeleteBasket(BasketMetadata basket) async {
    final confirmed = await _showConfirmDialog(
      context.l10n.deleteBasket,
      context.l10n.deleteConfirmation(basket.name),
    );

    if (confirmed == true) {
      try {
        await _apiService.deleteBasket(basket.id);
        await _loadBaskets();
        if (basket.id == currentBasketId) {
          setState(() {
            currentBasketId = baskets.isNotEmpty ? baskets.first.id : '';
            consumedItems.clear();
          });
          await _loadData();
        }
        return true;
      } catch (e) {
        return false;
      }
    }
    return false;
  }

  Future<bool> _confirmDeleteShop(ShopMetadata shop) async {
    final confirmed = await _showConfirmDialog(
      context.l10n.deleteShop,
      context.l10n.deleteConfirmation(shop.name),
    );

    if (confirmed == true) {
      try {
        await _apiService.deleteShop(shop.id);
        await _loadShops();
        if (shop.id == currentShopId) {
          setState(
            () => currentShopId = shops.isNotEmpty ? shops.first.id : '',
          );
        }
        return true;
      } catch (e) {
        return false;
      }
    }
    return false;
  }

  Future<bool?> _showConfirmDialog(String title, String message) async {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                context.l10n.cancel,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                context.l10n.delete,
                style: const TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<String?> _showNameInputDialog(String title, String hint) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: true,
            inputFormatters: [
              LengthLimitingTextInputFormatter(AppConstants.maxNameLength),
            ],
            decoration: InputDecoration(
              hintText: hint,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                context.l10n.cancel,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: Text(
                context.l10n.create,
                style: const TextStyle(color: Colors.black),
              ),
            ),
          ],
        );
      },
    );

    await Future<void>.delayed(const Duration(milliseconds: 100));
    controller.dispose();
    return result;
  }

  String _getCurrentBasketName() {
    if (currentBasketId.isEmpty) {
      return isLoadingBaskets ? context.l10n.loading : context.l10n.noBasket;
    }
    if (basket?.id == currentBasketId) return basket!.name;
    if (isLoadingBaskets) return context.l10n.loading;

    return baskets
        .firstWhere(
          (b) => b.id == currentBasketId,
          orElse: () => BasketMetadata(id: '', name: context.l10n.noBasket),
        )
        .name;
  }

  String _getCurrentShopName() {
    if (isLoadingShops) return context.l10n.loading;
    if (currentShopId.isEmpty) return context.l10n.noShop;

    return shops
        .firstWhere(
          (s) => s.id == currentShopId,
          orElse: () => ShopMetadata(id: '', name: context.l10n.noShop),
        )
        .name;
  }

  Future<void> _showBottomSheet(String type) async {
    final canShare = !(await _authService.cachedProfile()).isGuest;
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) {
        if (type == 'basket') {
          return SelectionSheet<BasketMetadata>(
            title: context.l10n.selectBasket,
            emptyText: context.l10n.emptyNoBaskets,
            createLabel: context.l10n.createBasket,
            items: baskets,
            isLoading: isLoadingBaskets,
            getLabel: (basket) => basket.name,
            getId: (basket) => basket.id,
            selectedId: currentBasketId,
            icon: Icons.shopping_basket,
            onSelect: _switchBasket,
            onDelete: _confirmDeleteBasket,
            onShare: canShare
                ? (basket) => _showShareSheet('baskets', basket.id, basket.name)
                : null,
            isShared: (basket) => basket.isShared,
            onCreate: _createBasket,
          );
        } else {
          return SelectionSheet<ShopMetadata>(
            title: context.l10n.selectShop,
            emptyText: context.l10n.emptyNoShops,
            createLabel: context.l10n.createShop,
            items: shops,
            isLoading: isLoadingShops,
            getLabel: (shop) => shop.name,
            getId: (shop) => shop.id,
            selectedId: currentShopId,
            icon: Icons.store,
            onSelect: _switchShop,
            onDelete: _confirmDeleteShop,
            onShare: canShare
                ? (shop) => _showShareSheet('shops', shop.id, shop.name)
                : null,
            isShared: (shop) => shop.isShared,
            onCreate: _createShop,
          );
        }
      },
    );
  }

  void _showShareSheet(String collection, String id, String name) {
    Navigator.of(context).pop();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) =>
          ShareSheet(collection: collection, id: id, name: name),
    );
  }

  String _languageLabel(String? language) {
    if (language == null) return context.l10n.languageSystemDefault;
    final locale = localeFromTag(language);
    return AppLocalizations.delegate.isSupported(locale)
        ? lookupAppLocalizations(locale).languageName
        : language;
  }

  Future<void> _showLanguagePicker() async {
    final current = LocaleService().language;
    final options = <String?>[
      null,
      ...AppLocalizations.supportedLocales.map((l) => l.toLanguageTag()),
    ];
    final chosen = await showDialog<({String? language})>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.language),
        children: [
          for (final option in options)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop((language: option)),
              child: Row(
                children: [
                  Expanded(child: Text(_languageLabel(option))),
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
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.languageNotSaved(context.l10n.authError(e.error)),
          ),
        ),
      );
    }
  }

  void _showAccountSheet(Profile profile) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) => AccountSheet(
        profile: profile,
        onLoggedOut: () {
          if (mounted) _startOver();
        },
      ),
    );
  }

  Future<void> _showSettings() async {
    final profile = await _authService.cachedProfile();
    if (!mounted) return;
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.maxContentWidth,
            ),
            child: Material(
              color: Colors.transparent,
              child: _buildSettingsSheet(animation, profile),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
          child: child,
        );
      },
    );
  }

  void _showDebugSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) => DebugSheet(
        shopId: currentShopId,
        basketId: currentBasketId,
        shops: shops,
      ),
    );
  }

  String _debugCaption(BasketItem item) {
    final position = shopOrder.indexOf(item.canonicalItemId);
    final id = item.canonicalItemId.isEmpty
        ? 'unresolved'
        : item.canonicalItemId.substring(0, 8);
    return '${position < 0 ? 'unordered' : 'pos $position'} · $id';
  }

  @override
  Widget build(BuildContext context) {
    // Back closes the open "add item" field first instead of leaving the app.
    return PopScope(
      canPop: !isFabExpanded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isFabExpanded) _collapseFab();
      },
      child: _buildScaffold(),
    );
  }

  Widget _buildScaffold() {
    return Scaffold(
      backgroundColor: AppStyles.backgroundWhite,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: Stack(
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      if (isFabExpanded) _collapseFab();
                    },
                    child: _buildItemsList(),
                  ),
                  if (isFabExpanded && suggestions.isNotEmpty)
                    Positioned(
                      bottom: 0,
                      left: 20,
                      right: 20,
                      child: _buildSearchResults(),
                    ),
                ],
              ),
            ),
            BottomActionBar(
              basketLabel: _getCurrentBasketName(),
              shopLabel: _getCurrentShopName(),
              isFabExpanded: isFabExpanded,
              fabAnimation: _fabAnimation,
              textController: _textController,
              focusNode: _focusNode,
              onBasketTap: () => _showBottomSheet('basket'),
              onShopTap: () => _showBottomSheet('shop'),
              onFabTap: _expandFab,
              onFabSubmit: _submitItem,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResults() {
    return TextFieldTapRegion(child: _buildSearchResultsContent());
  }

  Widget _buildSearchResultsContent() {
    return Container(
      constraints: const BoxConstraints(maxHeight: 300),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.black, width: 2),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: ListView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          itemCount: suggestions.length,
          itemBuilder: (context, index) {
            final item = suggestions[index];
            return Dismissible(
              key: ValueKey(item.id),
              direction: DismissDirection.startToEnd,
              onDismissed: (direction) => _deleteSearchItem(item.id),
              background: Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 20),
                color: Colors.red.withValues(alpha: 0.2),
                child: const Icon(Icons.delete, color: Colors.red, size: 24),
              ),
              child: InkWell(
                onTapDown: (_) => _handleItemSelection(item.name),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.search,
                            size: 20,
                            color: Colors.grey,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.name,
                              style: const TextStyle(
                                fontSize: 16,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (index < suggestions.length - 1)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFEEEEEE),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    return Stack(
      children: [
        _buildTitle(),
        if (_debugService.isDebugUser)
          Positioned(left: 12, top: 12, child: _buildDebugButtons()),
      ],
    );
  }

  Widget _buildDebugButtons() {
    return Row(
      children: [
        FloatingActionButton.small(
          heroTag: 'debug-toggle',
          elevation: 0,
          backgroundColor: _debugService.enabled
              ? AppStyles.primaryBlack
              : AppStyles.lightGray,
          foregroundColor: _debugService.enabled
              ? Colors.white
              : AppStyles.primaryBlack,
          tooltip: 'Debug mode',
          onPressed: _debugService.toggle,
          child: const Icon(Icons.bug_report_outlined),
        ),
        if (_debugService.enabled)
          FloatingActionButton.small(
            heroTag: 'debug-sheet',
            elevation: 0,
            backgroundColor: AppStyles.lightGray,
            foregroundColor: AppStyles.primaryBlack,
            tooltip: 'Ordering graph',
            onPressed: _showDebugSheet,
            child: const Icon(Icons.hub_outlined),
          ),
      ],
    );
  }

  Widget _buildTitle() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _showSettings,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Column(
              children: [
                Text(
                  AppConstants.appName,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: 24,
                  color: Colors.grey[600],
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            height: 1,
            color: AppStyles.borderGray,
          ),
        ],
      ),
    );
  }

  Widget _buildItemsList() {
    if (isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: AppStyles.primaryBlack),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppStyles.spacingLarge),
          child: Text(
            errorMessage!,
            style: TextStyle(color: Colors.red[700]),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (currentBasketId.isEmpty) {
      return EmptyState.graphic(
        graphic: SeldonMark(size: 96, color: Colors.grey[300]),
        text: context.l10n.emptyNoBasket,
      );
    }

    if (basket == null || basket!.items.isEmpty) {
      return EmptyState.graphic(
        graphic: SeldonMark(size: 96, color: Colors.grey[300]),
        text: context.l10n.emptyNothingToBuy,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 0, top: AppStyles.spacingSmall),
      reverse: true,
      itemCount: basket!.items.length,
      itemBuilder: (context, index) {
        final item = basket!.items[index];
        return ShoppingItemCard(
          item: item,
          isConsumed: consumedItems[item.itemId] ?? false,
          isSliding: slidingItems[item.itemId] ?? false,
          isDeleting: deletingItems[item.itemId] ?? false,
          onConsume: () => _toggleItemConsumption(item.itemId),
          onDelete: () => _deleteItem(item.itemId),
          onSwipeDelete: () => _swipeDeleteItem(item.itemId),
          debugCaption: _debugService.enabled ? _debugCaption(item) : null,
        );
      },
    );
  }

  Widget _buildSettingsSheet(Animation<double> animation, Profile profile) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppStyles.backgroundWhite,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppStyles.sheetRadius),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text(context.l10n.settings, style: AppStyles.sheetTitleStyle),
          const SizedBox(height: 8),
          const SheetHandle(),
          const SizedBox(height: AppStyles.spacingLarge),
          ListTile(
            leading: const Icon(Icons.refresh, color: AppStyles.primaryBlack),
            title: Text(context.l10n.refresh),
            onTap: () {
              Navigator.pop(context);
              _refresh();
            },
          ),
          ListTile(
            leading: const Icon(
              Icons.info_outline,
              color: AppStyles.primaryBlack,
            ),
            title: Text(context.l10n.about),
            onTap: () {
              Navigator.pop(context);
              showAboutDialog(
                context: context,
                applicationName: AppConstants.appName,
                applicationIcon: const SeldonMark(size: 32),
                applicationLegalese: AppConstants.legalese,
                children: const [SizedBox(height: 16), LegalLinks()],
              );
            },
          ),
          if (profile.isGuest)
            ListTile(
              leading: const Icon(
                Icons.person_outline,
                color: AppStyles.primaryBlack,
              ),
              title: Text(context.l10n.accountCreate),
              subtitle: Text(context.l10n.accountGuest),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context).pushNamed('/auth');
              },
            )
          else
            ListTile(
              leading: const Icon(
                Icons.person_outline,
                color: AppStyles.primaryBlack,
              ),
              title: Text(context.l10n.account),
              subtitle: Text(profile.email ?? ''),
              onTap: () {
                Navigator.pop(context);
                _showAccountSheet(profile);
              },
            ),
          ListTile(
            leading: const Icon(Icons.language, color: AppStyles.primaryBlack),
            title: Text(context.l10n.language),
            subtitle: Text(_languageLabel(LocaleService().language)),
            onTap: () {
              Navigator.pop(context);
              _showLanguagePicker();
            },
          ),
          if (ServerConfig.isChoosable)
            ListTile(
              leading: const Icon(Icons.dns, color: AppStyles.primaryBlack),
              title: Text(context.l10n.server),
              subtitle: Text(ServerConfig.url),
              onTap: () {
                Navigator.pop(context);
                _changeServer();
              },
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog();

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _controller = TextEditingController(text: ServerConfig.url);
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = context.l10n;
    final url = ServerConfig.normalize(_controller.text);
    if (url == null) {
      setState(() => _error = l10n.serverInvalid);
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final reachable = await ServerConfig.isReachable(url);
    if (!mounted) return;
    if (reachable) {
      Navigator.of(context).pop(url);
    } else {
      setState(() {
        _checking = false;
        _error = l10n.serverUnreachable;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.server),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.serverHint),
          TextField(
            controller: _controller,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => _controller.text = ServerConfig.defaultUrl,
          child: Text(l10n.serverUseDefault),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: _checking ? null : _submit, child: Text(l10n.ok)),
      ],
    );
  }
}
