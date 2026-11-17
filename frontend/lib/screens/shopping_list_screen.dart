import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../constants/app_constants.dart';
import '../constants/app_styles.dart';
import '../l10n/l10n.dart';
import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/item.dart';
import '../models/item_entry.dart';
import '../models/profile.dart';
import '../models/shop_metadata.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/debug_service.dart';
import '../services/home_widgets.dart';
import '../services/locale_service.dart';
import '../services/location_source.dart';
import '../services/profile_service.dart';
import '../services/removed_items.dart';
import '../services/replica_repository.dart';
import '../services/shop_location_service.dart';
import '../services/shopping_lists.dart';
import '../services/sync_service.dart';
import '../services/whats_new_service.dart';
import '../widgets/amount_pill.dart';
import '../widgets/app_sheet.dart';
import 'account_screen.dart';
import '../widgets/bottom_action_bar.dart';
import '../widgets/coach_marks.dart';
import '../widgets/onboarding.dart';
import '../widgets/debug_sheet.dart';
import '../widgets/update_badge.dart';
import '../widgets/empty_state.dart';
import '../widgets/search_suggestions.dart';
import '../widgets/seldon_mark.dart';
import '../widgets/selection_sheet.dart';
import '../widgets/settings_panel.dart';
import '../widgets/morphing_fab.dart';
import '../widgets/pull_up_to_refresh.dart';
import '../widgets/recently_removed_sheet.dart';
import '../widgets/share_sheet.dart';
import '../widgets/shop_location_sheet.dart';
import '../widgets/shop_ordered_list.dart';
import '../widgets/shopping_item_card.dart';
import '../widgets/toast.dart';
import '../widgets/vertical_swipe_detector.dart';
import '../widgets/whats_new_sheet.dart';
import '../models/whats_new.dart';

class ShoppingListScreen extends StatefulWidget {
  final ApiService? api;
  final AuthService? auth;
  final SyncService? sync;
  final ShoppingLists? lists;
  final WhatsNewService? whatsNew;
  final Future<void> Function()? loadProfile;

  static const recommendationsDotKey = Key('recommendations-dot');

  const ShoppingListScreen({
    this.api,
    this.auth,
    this.sync,
    this.lists,
    this.whatsNew,
    this.loadProfile,
    super.key,
  });

  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen>
    with SingleTickerProviderStateMixin {
  late final ApiService _apiService = widget.api ?? ApiService();
  late final AuthService _authService = widget.auth ?? AuthService();
  late final SyncService _syncService = widget.sync ?? SyncService();
  final DebugService _debugService = DebugService();
  late final AppLifecycleListener _lifecycleListener;
  final _textController = AmountHighlightingController();
  final FocusNode _focusNode = FocusNode();
  StreamSubscription<void>? _dataRefreshSubscription;
  StreamSubscription<WidgetLaunch>? _widgetLaunchSubscription;
  late final Future<void> _firstLoad;
  StreamSubscription<SyncRejection>? _rejectionSubscription;
  StreamSubscription<void>? _authenticationFailureSubscription;

  late final ShoppingLists _lists = widget.lists ?? ShoppingLists();
  late final WhatsNewService _whatsNew = widget.whatsNew ?? WhatsNewService();
  late final Future<void> Function() _loadProfile =
      widget.loadProfile ?? refreshProfile;
  final LocationSource _locationSource = PlatformLocationSource();
  late final ShopLocationService _shopLocation = ShopLocationService(
    _lists,
    source: _locationSource,
  );
  Timer? _locationTimer;
  late final Onboarding _onboarding = Onboarding(
    language: () => Localizations.localeOf(context).languageCode,
  );
  bool isFabExpanded = false;
  BasketItem? _editing;
  bool _showingAmountExample = false;
  List<Item> suggestions = [];
  String _lastSearchQuery = '';
  final Set<String> consumedItems = {};
  final Set<String> slidingItems = {};
  final Set<String> deletingItems = {};
  final Set<String> _swipedAwayItems = {};
  final Set<String> _selectedItemIds = {};

  late AnimationController _fabAnimationController;
  late Animation<double> _fabAnimation;

  @override
  void initState() {
    super.initState();
    _firstLoad = _initialLoad();
    _widgetLaunchSubscription = widgetLaunches().listen(_openFromWidget);
    _textController.addListener(_onSearchChanged);
    _onboarding.addListener(_onOnboardingChanged);
    _focusNode.addListener(_onFocusChanged);
    _initializeAnimation();
    _setupSyncListener();
    _debugService.addListener(_onDebugChanged);
    _lists.addListener(_forgetVanishedSelection);
    _loadProfile();
    _lifecycleListener = AppLifecycleListener(
      onShow: () {
        // The widget's popups may have changed the lists meanwhile.
        _reload();
        _syncService.sync(force: true);
        _loadProfile();
        _startLocationChecks();
      },
      onHide: _stopLocationChecks,
    );
  }

  Future<void> _openFromWidget(WidgetLaunch launch) async {
    await _firstLoad;
    if (!mounted) return;
    _lists.openFromWidget(launch);
  }

  void _onDebugChanged() {
    if (mounted) setState(() {});
  }

  void _setupSyncListener() {
    _dataRefreshSubscription = _syncService.dataRefreshStream.listen((_) {
      if (mounted) _reload();
    });
    _rejectionSubscription = _syncService.rejectionStream.listen((rejection) {
      if (!mounted) return;
      showToast(
        context,
        context.l10n.changeNotSaved(
          context.l10n.rejectionReason(rejection.code),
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
    _stopLocationChecks();
    _lists.dispose();
    _whatsNew.dispose();
    _onboarding.dispose();
    _dataRefreshSubscription?.cancel();
    _widgetLaunchSubscription?.cancel();
    _rejectionSubscription?.cancel();
    _authenticationFailureSubscription?.cancel();
    _debugService.removeListener(_onDebugChanged);
    _lifecycleListener.dispose();
    _textController.removeListener(_onSearchChanged);
    _onboarding.removeListener(_onOnboardingChanged);
    _focusNode.removeListener(_onFocusChanged);
    _textController.dispose();
    _focusNode.dispose();
    _fabAnimationController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (_onboarding.showingAmountExample) return;
    _searchItems(ItemEntry.parse(_textController.text).name);
  }

  // Opened without focus, so no keyboard; the overlay keeps it from being used.
  void _onOnboardingChanged() {
    final show = _onboarding.showingAmountExample;
    if (show == _showingAmountExample) return;
    _showingAmountExample = show;
    if (!show) return _collapseFab();
    _textController.text = context.l10n.tutorialAmountExample;
    setState(() => isFabExpanded = true);
    _fabAnimationController.forward();
  }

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

    final basket = _lists.currentBasket;
    if (basket == null) {
      setState(() => suggestions = []);
      return;
    }

    try {
      final results = await _apiService.searchItems(query, basket.id);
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

  Future<void> _initialLoad() async {
    await _reload();
    if (mounted) _startLocationChecks();
    if (mounted) {
      _onboarding.onFirstLoad(hasBaskets: _lists.baskets.isNotEmpty);
      unawaited(
        _whatsNew.load(
          existingUser:
              _lists.baskets.isNotEmpty || Onboarding.tutorialSeen.isSet,
        ),
      );
    }
  }

  // Only while the app is open: no background location.
  void _startLocationChecks() {
    _locationTimer?.cancel();
    _shopLocation.check();
    _locationTimer = Timer.periodic(
      AppConstants.locationCheckInterval,
      (_) => _shopLocation.check(),
    );
  }

  void _stopLocationChecks() {
    _locationTimer?.cancel();
    _locationTimer = null;
  }

  Future<void> _reload() async {
    try {
      await _lists.reload();
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorLoadFailed);
    }
  }

  Future<void> _refresh() async {
    if (!ConnectivityService().isOnline) {
      showToast(context, context.l10n.offlineShowingLastSynced);
    }
    await _syncService.sync(force: true);
    if (!mounted) return;
    await _reload();
  }

  void _handleItemSelection(String itemName, {String? canonicalItemId}) async {
    final editing = _editing;
    if (editing != null) {
      final amount = ItemEntry.parse(_textController.text).amount;
      _collapseFab();
      return _saveEdit(
        editing,
        itemName,
        amount,
        canonicalItemId: canonicalItemId,
      );
    }
    // Keeps the keyboard open.
    if (!_focusNode.hasFocus) {
      _focusNode.requestFocus();
    }

    final amount = ItemEntry.parse(_textController.text).amount;
    _textController.clear();

    setState(() {
      suggestions = [];
    });

    await _addItemToBasket(itemName, amount, canonicalItemId: canonicalItemId);
  }

  Future<void> _toggleItemConsumption(BasketItem item) async {
    final itemId = item.itemId;
    if (consumedItems.contains(itemId)) return;

    final basket = _lists.currentBasket;
    final shop = _lists.currentShop;
    if (basket == null) return;
    if (shop == null) {
      showToast(context, context.l10n.selectShopBeforeConsuming);
      return;
    }

    setState(() => consumedItems.add(itemId));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;

    setState(() => slidingItems.add(itemId));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      if (item.recommended) {
        await _lists.buyRecommendation(
          item,
          basketId: basket.id,
          shopId: shop.id,
        );
      } else {
        await _lists.consumeItem(basket.id, itemId, shop.id);
      }
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
    if (!mounted) return;
    setState(() {
      consumedItems.remove(itemId);
      slidingItems.remove(itemId);
    });
  }

  Future<void> _deleteItem(BasketItem item) async {
    final itemId = item.itemId;
    final basket = _lists.currentBasket;
    if (basket == null || deletingItems.contains(itemId)) return;

    setState(() => deletingItems.add(itemId));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      await _remove(basket.id, item);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
    if (mounted) setState(() => deletingItems.remove(itemId));
  }

  // A dismissed Dismissible must leave the tree on the next frame.
  Future<void> _swipeDeleteItem(BasketItem item) async {
    final itemId = item.itemId;
    final basket = _lists.currentBasket;
    if (basket == null) return;
    setState(() => _swipedAwayItems.add(itemId));
    try {
      await _remove(basket.id, item);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
    if (mounted) setState(() => _swipedAwayItems.remove(itemId));
  }

  // Matched against the list on every build, so entries removed meanwhile drop out.
  List<BasketItem> get _selection => _lists.displayedItems
      .where(
        (item) => !item.recommended && _selectedItemIds.contains(item.itemId),
      )
      .toList();

  bool _isLeaving(BasketItem item) =>
      consumedItems.contains(item.itemId) ||
      slidingItems.contains(item.itemId) ||
      deletingItems.contains(item.itemId);

  // An id that left the list must not come back selected if the entry reappears.
  void _forgetVanishedSelection() {
    if (_selectedItemIds.isEmpty) return;
    final visible = {for (final item in _selection) item.itemId};
    if (visible.length == _selectedItemIds.length) return;
    setState(() => _selectedItemIds.retainAll(visible));
  }

  void _toggleSelection(BasketItem item) {
    if (_isLeaving(item)) return;
    if (isFabExpanded) _collapseFab();
    final selected = {for (final item in _selection) item.itemId};
    if (!selected.remove(item.itemId)) selected.add(item.itemId);
    setState(
      () => _selectedItemIds
        ..clear()
        ..addAll(selected),
    );
  }

  void _clearSelection() => setState(_selectedItemIds.clear);

  Future<void> _moveSelection() async {
    final basket = _lists.currentBasket;
    final itemIds = [for (final item in _selection) item.itemId];
    if (basket == null || itemIds.isEmpty) return;
    final target = await showAppSheet<BasketMetadata>(
      context,
      (sheetContext) => ListenableBuilder(
        listenable: _lists,
        builder: (sheetContext, _) => SelectionSheet<BasketMetadata>(
          title: sheetContext.l10n.moveItemsTo(itemIds.length),
          emptyText: sheetContext.l10n.noOtherBasket,
          createLabel: '',
          createHint: '',
          items: [
            for (final other in _lists.baskets)
              if (other.id != basket.id) other,
          ],
          isLoading: _lists.isLoadingLists,
          getLabel: (basket) => basket.name,
          getId: (basket) => basket.id,
          icon: Icons.shopping_basket,
          onSelect: (target) => Navigator.of(sheetContext).pop(target),
        ),
      ),
    );
    if (target == null || !mounted) return;
    try {
      await _lists.moveItems(basket.id, itemIds, target.id);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
      return;
    }
    if (!mounted) return;
    _clearSelection();
    showToast(
      context,
      context.l10n.itemsMoved(itemIds.length, target.name),
      actionLabel: context.l10n.show,
      onAction: () => _showMovedTo(target.id),
    );
  }

  Future<void> _deleteSelection() async {
    final basket = _lists.currentBasket;
    final itemIds = [for (final item in _selection) item.itemId];
    if (basket == null || itemIds.isEmpty) return;
    if (itemIds.length > removedItemsKept) {
      final confirmed = await _showConfirmDialog(
        context.l10n.deleteItems(itemIds.length),
        context.l10n.deleteItemsWarning(removedItemsKept),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      await _lists.removeItems(basket.id, itemIds);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
      return;
    }
    if (mounted) _clearSelection();
  }

  // A recommendation isn't on the list: deleting it only dismisses it.
  Future<void> _remove(String basketId, BasketItem item) => item.recommended
      ? _lists.dismissRecommendation(item, basketId: basketId)
      : _lists.removeItem(basketId, item.itemId);

  Future<void> _deleteSearchItem(String itemId) async {
    setState(() => suggestions.removeWhere((item) => item.id == itemId));
    try {
      await _apiService.deleteItem(itemId);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  Future<void> _addItemToBasket(
    String itemName,
    String amount, {
    String? canonicalItemId,
  }) async {
    if (_lists.currentBasket == null) {
      showToast(context, context.l10n.selectBasketBeforeAdding);
      return;
    }

    try {
      final replaced = await _lists.addItem(
        itemName,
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
    }
  }

  Future<void> _acceptRecommendation(BasketItem item) async {
    if (isFabExpanded) return _collapseFab();
    try {
      await _lists.acceptRecommendation(item);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  void _editItem(BasketItem item) {
    // A tap on the list closes an open field, as everywhere else on the list.
    if (isFabExpanded) return _collapseFab();
    final id = item.itemId;
    if (consumedItems.contains(id) || deletingItems.contains(id)) return;
    final text = '${item.name} #${item.amount}';
    _editing = item;
    _textController.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() => isFabExpanded = true);
    _fabAnimationController.forward();
    _focusNode.requestFocus();
  }

  Future<void> _saveEdit(
    BasketItem item,
    String name,
    String amount, {
    String? canonicalItemId,
  }) async {
    try {
      await _lists.editItem(
        item.itemId,
        name,
        amount: amount,
        canonicalItemId: canonicalItemId,
      );
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  void _expandFab() {
    if (_lists.currentBasket == null) {
      showToast(context, context.l10n.selectBasketBeforeAdding);
      return;
    }
    setState(() => isFabExpanded = true);
    _fabAnimationController.forward();
    _focusNode.requestFocus();
  }

  void _collapseFab() {
    _editing = null;
    setState(() {
      isFabExpanded = false;
      _textController.clear();
      suggestions = [];
    });
    _fabAnimationController.reverse();
    _focusNode.unfocus();
  }

  void _submitItem() {
    final itemName = ItemEntry.parse(_textController.text).name;
    if (itemName.isNotEmpty) {
      // Keeps the keyboard open.
      _focusNode.requestFocus();
      _handleItemSelection(
        itemName,
        canonicalItemId: suggestionNamed(suggestions, itemName)?.id,
      );
    } else if (_editing != null) {
      _collapseFab();
    }
  }

  void _switchBasket(BasketMetadata basket) {
    Navigator.of(context).pop();
    _lists.selectBasket(basket.id);
  }

  void _showMovedTo(String basketId) {
    _clearSelection();
    _lists.selectBasket(basketId);
  }

  void _switchShop(ShopMetadata shop) {
    Navigator.of(context).pop();
    _lists.selectShop(shop.id);
  }

  Future<void> _createBasket(String name) async {
    Navigator.of(context).pop();
    try {
      await _lists.createBasket(name);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  Future<void> _createShop(String name) async {
    Navigator.of(context).pop();
    try {
      await _lists.createShop(name);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  Future<void> _rename(Future<void> Function() rename) async {
    try {
      await rename();
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  Future<bool> _confirmDeleteBasket(BasketMetadata basket) => _confirmDelete(
    context.l10n.deleteBasket,
    basket.name,
    () => _lists.deleteBasket(basket.id),
  );

  Future<bool> _confirmDeleteShop(ShopMetadata shop) => _confirmDelete(
    context.l10n.deleteShop,
    shop.name,
    () => _lists.deleteShop(shop.id),
  );

  Future<bool> _confirmDelete(
    String title,
    String name,
    Future<void> Function() delete,
  ) async {
    final confirmed = await _showConfirmDialog(
      title,
      context.l10n.deleteConfirmation(name),
    );
    if (confirmed != true) return false;
    try {
      await delete();
      return true;
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
      return false;
    }
  }

  Future<bool?> _showConfirmDialog(String title, String message) async {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                context.l10n.cancel,
                style: const TextStyle(color: AppStyles.textGray),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(
                context.l10n.delete,
                style: const TextStyle(color: AppStyles.danger),
              ),
            ),
          ],
        );
      },
    );
  }

  String _getCurrentBasketName() {
    if (_lists.isLoadingLists) return context.l10n.loading;
    return _lists.currentBasket?.name ?? context.l10n.noBasket;
  }

  String _getCurrentShopName() {
    if (_lists.isLoadingLists) return context.l10n.loading;
    return _lists.currentShop?.name ?? context.l10n.noShop;
  }

  Future<void> _showBottomSheet(String type) async {
    final canShare = !(await _authService.cachedProfile()).isGuest;
    if (!mounted) return;
    unawaited(
      showAppSheet<void>(
        context,
        (context) => ListenableBuilder(
          listenable: _lists,
          builder: (context, _) => _buildSelectionSheet(type, canShare),
        ),
      ),
    );
  }

  Widget _buildSelectionSheet(String type, bool canShare) {
    if (type == 'basket') {
      return SelectionSheet<BasketMetadata>(
        title: context.l10n.selectBasket,
        emptyText: context.l10n.emptyNoBaskets,
        createLabel: context.l10n.createBasket,
        createHint: context.l10n.basketNameHint,
        items: _lists.baskets,
        isLoading: _lists.isLoadingLists,
        getLabel: (basket) => basket.name,
        getId: (basket) => basket.id,
        selectedId: _lists.currentBasket?.id,
        icon: Icons.shopping_basket,
        onSelect: _switchBasket,
        onDelete: _confirmDeleteBasket,
        onRename: (basket, name) =>
            _rename(() => _lists.renameBasket(basket.id, name)),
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
        createHint: context.l10n.shopNameHint,
        items: _lists.shops,
        isLoading: _lists.isLoadingLists,
        getLabel: (shop) => shop.name,
        getId: (shop) => shop.id,
        selectedId: _lists.currentShop?.id,
        icon: Icons.store,
        onSelect: _switchShop,
        onDelete: _confirmDeleteShop,
        onRename: (shop, name) =>
            _rename(() => _lists.renameShop(shop.id, name)),
        onShare: canShare
            ? (shop) => _showShareSheet('shops', shop.id, shop.name)
            : null,
        isShared: (shop) => shop.isShared,
        onLocation: _showLocationSheet,
        hasLocation: (shop) => shop.location != null,
        onCreate: _createShop,
      );
    }
  }

  void _showLocationSheet(ShopMetadata shop) {
    Navigator.of(context).pop();
    showAppSheet<void>(
      context,
      (context) => ListenableBuilder(
        listenable: _lists,
        builder: (context, _) {
          final current = _lists.shops
              .where((s) => s.id == shop.id)
              .firstOrNull;
          return ShopLocationSheet(
            shopName: current?.name ?? shop.name,
            location: current?.location,
            locationSource: _locationSource,
            onUseCurrent: (position) => _changeShopLocation(shop.id, position),
            onPick: (pin) => _changeShopLocation(shop.id, pin),
            onRemove: () => _changeShopLocation(shop.id, null),
          );
        },
      ),
    );
  }

  Future<void> _changeShopLocation(String shopId, GeoPoint? location) async {
    try {
      await _lists.setShopLocation(shopId, location);
    } catch (_) {
      if (mounted) showToast(context, context.l10n.errorGeneric);
    }
  }

  void _showShareSheet(String collection, String id, String name) {
    Navigator.of(context).pop();
    showAppSheet<void>(
      context,
      (context) => ShareSheet(collection: collection, id: id, name: name),
    );
  }

  void _showAccount(Profile profile) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => AccountScreen(
          profile: profile,
          onLoggedOut: () {
            if (mounted) _startOver();
          },
        ),
      ),
    );
  }

  Future<void> _showSettings() async {
    final profile = await _authService.cachedProfile();
    if (!mounted) return;
    showSettingsPanel(
      context,
      profile: profile,
      onAccount: () => _showAccount(profile),
      onTutorial: () {
        if (isFabExpanded) _collapseFab();
        _onboarding.startTutorial();
      },
      onWhatsNew: _whatsNew.all.isEmpty
          ? null
          : () => _showWhatsNew(_whatsNew.all),
      onServerChanged: _startOver,
    );
  }

  Future<void> _showWhatsNew(List<WhatsNewRelease> releases) {
    return showAppSheet<void>(
      context,
      (sheetContext) => WhatsNewSheet(
        releases: releases,
        canRun: (action) =>
            action != WhatsNewAction.recentlyRemoved ||
            _lists.recentlyRemoved.isNotEmpty,
        onAction: (action) {
          Navigator.of(sheetContext).pop();
          _runWhatsNewAction(action);
        },
      ),
    );
  }

  void _runWhatsNewAction(WhatsNewAction action) {
    switch (action) {
      case WhatsNewAction.none:
        break;
      case WhatsNewAction.basketSheet:
        _showBottomSheet('basket');
      case WhatsNewAction.shopSheet:
        _showBottomSheet('shop');
      case WhatsNewAction.recentlyRemoved:
        _showRecentlyRemoved();
      case WhatsNewAction.settings:
        _showSettings();
      case WhatsNewAction.tutorial:
        if (isFabExpanded) _collapseFab();
        _onboarding.startTutorial();
    }
  }

  void _showRecentlyRemoved() {
    showAppSheet<void>(
      context,
      (context) => RecentlyRemovedSheet(
        listenable: _lists,
        items: () => _lists.recentlyRemoved,
        onRestore: _lists.restoreRemovedItem,
      ),
    );
  }

  void _showDebugSheet() {
    showAppSheet<void>(
      context,
      (context) => DebugSheet(
        shopId: _lists.currentShop?.id ?? '',
        basketId: _lists.currentBasket?.id ?? '',
        shops: _lists.shops,
      ),
    );
  }

  String _debugCaption(BasketItem item) {
    final position = _lists.shopOrder.indexOf(item.canonicalItemId);
    final id = item.canonicalItemId.isEmpty
        ? 'unresolved'
        : item.canonicalItemId.substring(0, 8);
    return '${position < 0 ? 'unordered' : 'pos $position'} · $id';
  }

  @override
  Widget build(BuildContext context) {
    // Back closes the open "add item" field or ends selecting instead of leaving the app.
    return PopScope(
      canPop: !isFabExpanded && _selection.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (isFabExpanded) _collapseFab();
        _clearSelection();
      },
      child: Stack(
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([_lists, _onboarding]),
            builder: (context, _) => _buildScaffold(),
          ),
          Positioned.fill(
            child: ListenableBuilder(
              listenable: _onboarding,
              builder: (context, _) => _onboarding.tutorialShowing
                  ? CoachMarks(
                      steps: _onboarding.tutorialSteps(context.l10n),
                      onDone: _onboarding.endTutorial,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }

  // Header, list and bottom bar don't fit below this, e.g. in landscape with
  // the keyboard open.
  static const _compactHeight = 260.0;

  Widget _buildScaffold() {
    return Scaffold(
      backgroundColor: AppStyles.backgroundWhite,
      body: SafeArea(
        left: false,
        right: false,
        child: LayoutBuilder(
          builder: (safeAreaContext, constraints) {
            final compact = constraints.maxHeight < _compactHeight;
            final selectedCount = _selection.length;
            final inputCenter = BottomActionBar.inputCenterFromBottom(
              safeAreaContext,
              compact: compact,
            );
            return Column(
              children: [
                if (!compact) _buildTopBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, area) => Stack(
                      children: [
                        Column(
                          children: [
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
                                  if (_onboarding.privacyNoticeUrl
                                      case final url?)
                                    Positioned(
                                      top: AppStyles.spacingSmall,
                                      left: AppStyles.spacingLarge,
                                      right: AppStyles.spacingLarge,
                                      child: PrivacyNoticeCard(
                                        privacyUrl: url,
                                        onDismiss:
                                            _onboarding.dismissPrivacyNotice,
                                      ),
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
                              compact: compact,
                              selectedCount: selectedCount,
                              onCancelSelection: _clearSelection,
                              onMoveSelection: _moveSelection,
                              onDeleteSelection: _deleteSelection,
                              basketKey: _onboarding.targets.basketButton,
                              shopKey: _onboarding.targets.shopButton,
                              fabKey: _onboarding.targets.addButton,
                            ),
                          ],
                        ),
                        if (isFabExpanded && suggestions.isNotEmpty)
                          Positioned(
                            bottom: inputCenter,
                            left: AppStyles.spacingLarge,
                            right: AppStyles.spacingLarge,
                            child: SearchSuggestions(
                              items: suggestions,
                              availableHeight:
                                  area.maxHeight -
                                  inputCenter -
                                  MorphingFab.expandedHeight / 2 -
                                  AppStyles.spacingSmall,
                              onSelect: (item) => _handleItemSelection(
                                item.name,
                                canonicalItemId: item.id,
                              ),
                              onDelete: _deleteSearchItem,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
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
        Positioned(
          left: 12,
          top: 12,
          child: Row(
            children: [
              if (_lists.recentlyRemoved.isNotEmpty)
                RecentlyRemovedButton(
                  count: _lists.recentlyRemoved.length,
                  onPressed: _showRecentlyRemoved,
                ),
              if (_debugService.isDebugUser) _buildDebugButtons(),
            ],
          ),
        ),
        Positioned(
          right: 12,
          top: 12,
          child: Row(
            children: [
              WhatsNewButton(service: _whatsNew, onOpen: _showWhatsNew),
              _buildRecommendationsToggle(),
            ],
          ),
        ),
      ],
    );
  }

  // Switched on with nothing to show, the empty list would look broken.
  Future<void> _toggleRecommendations(bool on) async {
    await _lists.setRecommendationsOn(on);
    if (!on || !mounted || _lists.hasRecommendations) return;
    showToast(
      context,
      _lists.currentShop == null
          ? context.l10n.recommendationsNeedShop
          : _lists.hasRecommendationStats
          ? context.l10n.recommendationsNoneYet
          : context.l10n.recommendationsUnavailable,
    );
  }

  // While off, a dot says there would be something: found when it's useful.
  Widget _buildRecommendationsToggle() {
    final on = _lists.recommendationsOn;
    final toggle = FloatingActionButton.small(
      heroTag: 'recommendations',
      elevation: 0,
      backgroundColor: on ? AppStyles.primaryBlack : AppStyles.lightGray,
      foregroundColor: on ? Colors.white : AppStyles.primaryBlack,
      tooltip: context.l10n.recommendations,
      onPressed: () => _toggleRecommendations(!on),
      child: Icon(on ? Icons.auto_awesome : Icons.auto_awesome_outlined),
    );
    if (on || !_lists.hasRecommendations) return toggle;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        toggle,
        const Positioned(
          right: 6,
          top: 6,
          child: SizedBox.square(
            key: ShoppingListScreen.recommendationsDotKey,
            dimension: 7,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppStyles.primaryBlack,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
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
    return VerticalSwipeDetector(
      key: _onboarding.targets.header,
      behavior: HitTestBehavior.opaque,
      onTap: _showSettings,
      onSwipeDown: _showSettings,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Column(
              children: [
                UpdateBadge(
                  child: Text(
                    AppConstants.appName,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Icon(
                  Icons.keyboard_arrow_down,
                  size: 24,
                  color: AppStyles.textGray,
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 20),
            height: 1,
            color: AppStyles.lineGray,
          ),
        ],
      ),
    );
  }

  Widget _buildItemsList() =>
      PullUpToRefresh(onRefresh: _refresh, child: _buildItemsContent());

  Widget _scrollableFill(Widget child) => LayoutBuilder(
    builder: (context, constraints) => ListView(
      reverse: true,
      physics: PullUpToRefresh.physics,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(child: child),
        ),
      ],
    ),
  );

  Widget _buildItemsContent() {
    if (_onboarding.tutorialShowing) return const SizedBox.expand();
    if (_lists.isLoadingLists) return _scrollableFill(_loadingIndicator);

    if (_lists.currentBasket == null) {
      return _scrollableFill(
        EmptyState.graphic(
          graphic: SeldonMark(size: 96, color: AppStyles.lineGray),
          text: context.l10n.emptyNoBasket,
        ),
      );
    }

    final contents = _lists.contents;
    if (contents == null) {
      if (!_lists.contentsFailed) return _scrollableFill(_loadingIndicator);
      return _scrollableFill(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(AppStyles.spacingLarge),
            child: Text(
              context.l10n.errorLoadFailed,
              style: TextStyle(color: AppStyles.danger),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final items = _lists.displayedItems
        .where((item) => !_swipedAwayItems.contains(item.itemId))
        .toList();
    if (items.isEmpty) {
      return _scrollableFill(
        EmptyState.graphic(
          graphic: SeldonMark(size: 96, color: AppStyles.lineGray),
          text: context.l10n.emptyNothingToBuy,
        ),
      );
    }

    final selecting = _selection.isNotEmpty;
    return ShopOrderedList(
      padding: const EdgeInsets.only(bottom: 0, top: AppStyles.spacingSmall),
      physics: PullUpToRefresh.physics,
      itemCount: items.length,
      sortedCount: countInShopOrder(items, _lists.shopOrder),
      itemBuilder: (context, index, aboveDivider) {
        final item = items[index];
        return ShoppingItemCard(
          hasBottomBorder: !aboveDivider,
          item: item,
          isConsumed: consumedItems.contains(item.itemId),
          isSliding: slidingItems.contains(item.itemId),
          isDeleting: deletingItems.contains(item.itemId),
          onConsume: () => _toggleItemConsumption(item),
          onDelete: () => _deleteItem(item),
          onSwipeDelete: () => _swipeDeleteItem(item),
          onEdit: () =>
              item.recommended ? _acceptRecommendation(item) : _editItem(item),
          debugCaption: _debugService.enabled ? _debugCaption(item) : null,
          selecting: selecting,
          isSelected: _selectedItemIds.contains(item.itemId),
          onToggleSelection: item.recommended || _isLeaving(item)
              ? null
              : () => _toggleSelection(item),
        );
      },
    );
  }

  static const _loadingIndicator = Center(
    child: CircularProgressIndicator(color: AppStyles.primaryBlack),
  );
}
