import 'dart:async';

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
import '../services/shopping_lists.dart';
import '../services/sync_events_service.dart';
import '../services/sync_service.dart';
import '../widgets/account_sheet.dart';
import '../widgets/bottom_action_bar.dart';
import '../widgets/debug_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/seldon_mark.dart';
import '../widgets/selection_sheet.dart';
import '../widgets/legal_links.dart';
import '../widgets/morphing_fab.dart';
import '../widgets/pull_up_to_refresh.dart';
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

  final ShoppingLists _lists = ShoppingLists();
  double _headerDragDistance = 0;
  double _settingsDragDistance = 0;
  String? _privacyNoticeUrl;
  bool isFabExpanded = false;
  List<Item> suggestions = [];
  String _lastSearchQuery = '';
  final Set<String> consumedItems = {};
  final Set<String> slidingItems = {};
  final Set<String> deletingItems = {};
  final Set<String> _swipedAwayItems = {};

  late AnimationController _fabAnimationController;
  late Animation<double> _fabAnimation;

  @override
  void initState() {
    super.initState();
    _reload();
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
        scrollable: true,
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
    setState(() => _privacyNoticeUrl = privacyUrl);
  }

  Widget _buildPrivacyNotice(String privacyUrl) {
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
              child: Text(context.l10n.privacyNotice),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => openLegalPage(
                    context,
                    privacyUrl,
                    context.l10n.legalPrivacy,
                  ),
                  child: Text(context.l10n.legalPrivacy),
                ),
                TextButton(
                  onPressed: () => setState(() => _privacyNoticeUrl = null),
                  child: Text(context.l10n.ok),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _setupSyncListener() {
    _dataRefreshSubscription = _syncService.dataRefreshStream.listen((_) {
      if (mounted) _reload();
    });
    _rejectionSubscription = _syncService.rejectionStream.listen((rejection) {
      if (!mounted) return;
      _showToast(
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

  void _showToast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
    );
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
    _lists.dispose();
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

  Future<void> _reload() async {
    try {
      await _lists.reload();
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorLoadFailed);
    }
  }

  Future<void> _refresh() async {
    if (!ConnectivityService().isOnline) {
      _showToast(context.l10n.offlineShowingLastSynced);
    }
    await _syncService.sync(force: true);
    if (!mounted) return;
    await _reload();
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
    if (consumedItems.contains(itemId)) return;

    final basket = _lists.currentBasket;
    final shop = _lists.currentShop;
    if (basket == null) return;
    if (shop == null) {
      _showToast(context.l10n.selectShopBeforeConsuming);
      return;
    }

    setState(() => consumedItems.add(itemId));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;

    setState(() => slidingItems.add(itemId));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      await _lists.consumeItem(basket.id, itemId, shop.id);
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
    }
    if (!mounted) return;
    setState(() {
      consumedItems.remove(itemId);
      slidingItems.remove(itemId);
    });
  }

  Future<void> _deleteItem(String itemId) async {
    final basket = _lists.currentBasket;
    if (basket == null || deletingItems.contains(itemId)) return;

    setState(() => deletingItems.add(itemId));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    try {
      await _lists.removeItem(basket.id, itemId);
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
    }
    if (mounted) setState(() => deletingItems.remove(itemId));
  }

  // A dismissed Dismissible must leave the tree on the next frame.
  Future<void> _swipeDeleteItem(String itemId) async {
    final basket = _lists.currentBasket;
    if (basket == null) return;
    setState(() => _swipedAwayItems.add(itemId));
    try {
      await _lists.removeItem(basket.id, itemId);
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
    }
    if (mounted) setState(() => _swipedAwayItems.remove(itemId));
  }

  Future<void> _deleteSearchItem(String itemId) async {
    setState(() => suggestions.removeWhere((item) => item.id == itemId));
    try {
      await _apiService.deleteItem(itemId);
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
    }
  }

  Future<void> _addItemToBasket(String itemName) async {
    if (_lists.currentBasket == null) {
      _showToast(context.l10n.selectBasketBeforeAdding);
      return;
    }

    try {
      await _lists.addItem(itemName);
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
    }
  }

  void _expandFab() {
    if (_lists.currentBasket == null) {
      _showToast(context.l10n.selectBasketBeforeAdding);
      return;
    }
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

  void _switchBasket(BasketMetadata basket) {
    Navigator.of(context).pop();
    _lists.selectBasket(basket.id);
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
      if (mounted) _showToast(context.l10n.errorGeneric);
    }
  }

  Future<void> _createShop(String name) async {
    Navigator.of(context).pop();
    try {
      await _lists.createShop(name);
    } catch (_) {
      if (mounted) _showToast(context.l10n.errorGeneric);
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
      if (mounted) _showToast(context.l10n.errorGeneric);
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
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) => ListenableBuilder(
        listenable: _lists,
        builder: (context, _) => _buildSelectionSheet(type, canShare),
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
        onShare: canShare
            ? (shop) => _showShareSheet('shops', shop.id, shop.name)
            : null,
        isShared: (shop) => shop.isShared,
        onCreate: _createShop,
      );
    }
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
      _showToast(
        context.l10n.languageNotSaved(context.l10n.authError(e.error)),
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
              child: _buildSettingsSheet(profile),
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
    // Back closes the open "add item" field first instead of leaving the app.
    return PopScope(
      canPop: !isFabExpanded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isFabExpanded) _collapseFab();
      },
      child: ListenableBuilder(
        listenable: _lists,
        builder: (context, _) => _buildScaffold(),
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
                                  if (_privacyNoticeUrl case final url?)
                                    Positioned(
                                      top: AppStyles.spacingSmall,
                                      left: AppStyles.spacingLarge,
                                      right: AppStyles.spacingLarge,
                                      child: _buildPrivacyNotice(url),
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
                            ),
                          ],
                        ),
                        if (isFabExpanded && suggestions.isNotEmpty)
                          Positioned(
                            bottom: inputCenter,
                            left: AppStyles.spacingLarge,
                            right: AppStyles.spacingLarge,
                            child: _buildSearchResults(
                              area.maxHeight -
                                  inputCenter -
                                  MorphingFab.expandedHeight / 2 -
                                  AppStyles.spacingSmall,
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

  static const _maxSuggestionsHeight = 300.0;

  Widget _buildSearchResults(double availableHeight) {
    return TextFieldTapRegion(
      child: _buildSearchResultsContent(
        availableHeight.clamp(0, _maxSuggestionsHeight),
      ),
    );
  }

  Widget _buildSearchResultsContent(double maxHeight) {
    const radius = MorphingFab.expandedHeight / 2;
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: radius),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(radius),
            ),
            child: ColoredBox(
              color: Colors.white,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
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
                        child: const Icon(
                          Icons.delete,
                          color: Colors.red,
                          size: 24,
                        ),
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
            ),
          ),
        ),
        const Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _OpenBottomOutline(radius)),
          ),
        ),
      ],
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
      onVerticalDragStart: (_) => _headerDragDistance = 0,
      onVerticalDragUpdate: (details) =>
          _headerDragDistance += details.primaryDelta ?? 0,
      onVerticalDragEnd: (details) {
        if (_headerDragDistance > 24 || (details.primaryVelocity ?? 0) > 300) {
          _showSettings();
        }
      },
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
    if (_lists.isLoadingLists) return _scrollableFill(_loadingIndicator);

    if (_lists.currentBasket == null) {
      return _scrollableFill(
        EmptyState.graphic(
          graphic: SeldonMark(size: 96, color: Colors.grey[300]),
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
              style: TextStyle(color: Colors.red[700]),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final items = contents.items
        .where((item) => !_swipedAwayItems.contains(item.itemId))
        .toList();
    if (items.isEmpty) {
      return _scrollableFill(
        EmptyState.graphic(
          graphic: SeldonMark(size: 96, color: Colors.grey[300]),
          text: context.l10n.emptyNothingToBuy,
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 0, top: AppStyles.spacingSmall),
      reverse: true,
      physics: PullUpToRefresh.physics,
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        return ShoppingItemCard(
          item: item,
          isConsumed: consumedItems.contains(item.itemId),
          isSliding: slidingItems.contains(item.itemId),
          isDeleting: deletingItems.contains(item.itemId),
          onConsume: () => _toggleItemConsumption(item.itemId),
          onDelete: () => _deleteItem(item.itemId),
          onSwipeDelete: () => _swipeDeleteItem(item.itemId),
          debugCaption: _debugService.enabled ? _debugCaption(item) : null,
        );
      },
    );
  }

  static const _loadingIndicator = Center(
    child: CircularProgressIndicator(color: AppStyles.primaryBlack),
  );

  Widget _buildSettingsSheet(Profile profile) {
    final tiles = [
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
      ListTile(
        leading: const Icon(Icons.info_outline, color: AppStyles.primaryBlack),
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
    ];
    final twoColumns =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return GestureDetector(
      onVerticalDragStart: (_) => _settingsDragDistance = 0,
      onVerticalDragUpdate: (details) =>
          _settingsDragDistance += details.primaryDelta ?? 0,
      onVerticalDragEnd: (details) {
        if (_settingsDragDistance < -24 ||
            (details.primaryVelocity ?? 0) < -300) {
          Navigator.pop(context);
        }
      },
      child: Container(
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
            SizedBox(height: MediaQuery.paddingOf(context).top + 16),
            Text(context.l10n.settings, style: AppStyles.sheetTitleStyle),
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
}

/// The input field below draws the bottom edge; the sides run down to the
/// middle of its rounded ends.
class _OpenBottomOutline extends CustomPainter {
  final double radius;

  const _OpenBottomOutline(this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 1.0;
    final arc = Radius.circular(radius - inset);
    final path = Path()
      ..moveTo(inset, size.height)
      ..lineTo(inset, radius)
      ..arcToPoint(Offset(radius, inset), radius: arc)
      ..lineTo(size.width - radius, inset)
      ..arcToPoint(Offset(size.width - inset, radius), radius: arc)
      ..lineTo(size.width - inset, size.height);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * inset
        ..color = Colors.black,
    );
  }

  @override
  bool shouldRepaint(_OpenBottomOutline oldDelegate) =>
      oldDelegate.radius != radius;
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
      scrollable: true,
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
