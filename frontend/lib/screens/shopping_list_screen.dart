import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../constants/app_styles.dart';
import '../models/basket.dart';
import '../models/basket_metadata.dart';
import '../models/item.dart';
import '../models/shop_metadata.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../services/connectivity_service.dart';
import '../services/debug_service.dart';
import '../services/sync_events_service.dart';
import '../services/sync_service.dart';
import '../widgets/bottom_action_bar.dart';
import '../widgets/empty_state.dart';
import '../widgets/debug_sheet.dart';
import '../widgets/selection_sheet.dart';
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
  // Selected shop's learned order, only used for debug captions.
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
    _debugService.refresh();
    _syncEvents.start();
    // Live updates only while visible: the OS suspends backgrounded apps
    // anyway, and coming back must not show stale data until the next poll.
    _lifecycleListener = AppLifecycleListener(
      onShow: () {
        _syncService.sync(force: true);
        _syncEvents.start();
      },
      onHide: _syncEvents.stop,
    );
  }

  void _onDebugChanged() {
    if (mounted) setState(() {});
  }

  void _setupSyncListener() {
    debugPrint('[ShoppingListScreen] Setting up data refresh listener...');
    _dataRefreshSubscription = _syncService.dataRefreshStream.listen((_) {
      debugPrint('[ShoppingListScreen] Cache updated by sync — refreshing UI');
      if (mounted) {
        // _loadBaskets reloads the selected basket itself, after
        // re-validating the selection; a separate _loadData here could still
        // carry the id of a basket this sync just deleted.
        _loadBaskets();
        _loadShops();
      }
    });
    _rejectionSubscription = _syncService.rejectionStream.listen((rejection) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Change could not be saved: ${rejection.message}'),
          duration: const Duration(seconds: 4),
        ),
      );
    });
    _authenticationFailureSubscription = _syncService
        .authenticationFailureStream
        .listen((_) {
          if (mounted) _navigateToAuth();
        });
  }

  void _navigateToAuth() {
    Navigator.of(context).pushReplacementNamed('/auth');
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
    _lifecycleListener.dispose();
    _syncEvents.stop();
    _textController.removeListener(_onSearchChanged);
    _focusNode.removeListener(_onFocusChanged);
    _textController.dispose();
    _focusNode.dispose();
    _fabAnimationController.dispose();
    super.dispose();
  }

  // ==================== Data Loading ====================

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

    // Can't search without a basket
    if (currentBasketId.isEmpty) {
      setState(() => suggestions = []);
      return;
    }

    try {
      final results = await _apiService.searchItems(query, currentBasketId);
      // Discard stale results if the user has typed more since this call started
      if (_lastSearchQuery != query || !mounted) return;
      setState(() {
        suggestions = results.take(AppConstants.maxSearchSuggestions).toList();
      });
    } on UnauthorizedException {
      await _authService.invalidateSession();
      if (mounted) _navigateToAuth();
    } catch (e) {
      if (_lastSearchQuery != query || !mounted) return;
      setState(() => suggestions = []);
    }
  }

  Future<void> _loadBaskets() async {
    setState(() => isLoadingBaskets = true);

    try {
      final loadedBaskets = await _apiService.listBaskets();
      // The selected basket may have been deleted on another device since
      // the last load — if so, fall back the same way a local delete does
      // (_confirmDeleteBasket) instead of silently showing a stale, blank
      // basket for an id that no longer resolves to anything.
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
      // Also when there's no basket at all (e.g. a fresh account):
      // _loadData then just ends the initial loading state.
      await _loadData();
    } on UnauthorizedException {
      setState(() => isLoadingBaskets = false);
      await _authService.invalidateSession();
      if (mounted) _navigateToAuth();
    } catch (e) {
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
      // The selected shop may have been deleted on another device since the
      // last load — if so, fall back the same way a local delete does
      // (_confirmDeleteShop) instead of leaving a stale, now-invalid
      // currentShopId wired up internally (it would just get silently
      // rejected as shop_not_found the next time it's used to consume an
      // item, instead of the friendly "select a shop" prompt).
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
      setState(() => isLoadingShops = false);
      await _authService.invalidateSession();
      if (mounted) _navigateToAuth();
    } catch (e) {
      setState(() => isLoadingShops = false);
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
      // The selection changed while loading (e.g. the basket was deleted and
      // another one selected): this result is stale, the newer load wins.
      if (!mounted || basketId != currentBasketId) return;
      setState(() {
        basket = loadedBasket;
        shopOrder = loadedShopOrder;
        isLoading = false;
      });
    } on UnauthorizedException {
      setState(() => isLoading = false);
      await _authService.invalidateSession();
      if (mounted) _navigateToAuth();
    } catch (e) {
      setState(() {
        errorMessage = 'Failed to load data: $e';
        isLoading = false;
      });
    }
  }

  /// Syncs with the server right away (past any failure backoff), then
  /// reloads everything from the replica.
  Future<void> _refresh() async {
    if (!ConnectivityService().isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Offline — showing the last synced data')),
      );
    }
    await _syncService.sync(force: true);
    if (!mounted) return;
    await Future.wait([_loadBaskets(), _loadShops()]);
  }

  // ==================== Item Actions ====================

  void _handleItemSelection(String itemName) async {
    // Keep focus to prevent keyboard from closing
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
        const SnackBar(
          content: Text(
            'Create or select a shop before marking items as bought',
          ),
        ),
      );
      return;
    }

    setState(() => consumedItems[itemId] = true);

    await Future.delayed(const Duration(milliseconds: 800));

    setState(() => slidingItems[itemId] = true);

    await Future.delayed(const Duration(milliseconds: 300));

    try {
      await _apiService.consumeItem(currentBasketId, itemId, currentShopId);
      if (mounted && basket != null) {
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

    setState(() => deletingItems[itemId] = true);

    await Future.delayed(const Duration(milliseconds: 300));

    try {
      await _apiService.removeItemFromBasket(currentBasketId, itemId);
      if (mounted && basket != null) {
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
    try {
      await _apiService.removeItemFromBasket(currentBasketId, itemId);
      if (mounted && basket != null) {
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
      // On error, reload to restore actual state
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
    } catch (e) {
      // Silent fail
    }
  }

  Future<void> _addItemToBasket(String itemName) async {
    if (currentBasketId.isEmpty) return;

    try {
      await _apiService.addItemToBasket(currentBasketId, itemName);
      await _loadData();
    } catch (e) {
      // Silent fail
    }
  }

  // ==================== FAB Actions ====================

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
      // Request focus immediately to prevent keyboard from closing
      _focusNode.requestFocus();
      _handleItemSelection(itemName);
    }
  }

  // ==================== Selection Actions ====================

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
      'Create Basket',
      'Enter basket name',
    );
    if (name != null && name.isNotEmpty) {
      try {
        final newBasketId = await _apiService.createBasket(name);
        await _loadBaskets();
        setState(() {
          currentBasketId = newBasketId;
          consumedItems.clear();
        });
        await _loadData();
      } catch (e) {
        // Silent fail
      }
    }
  }

  Future<void> _createShop() async {
    Navigator.of(context).pop();
    final name = await _showNameInputDialog('Create Shop', 'Enter shop name');
    if (name != null && name.isNotEmpty) {
      try {
        final newShopId = await _apiService.createShop(name);
        await _loadShops();
        setState(() => currentShopId = newShopId);
      } catch (e) {
        // Silent fail
      }
    }
  }

  Future<bool> _confirmDeleteBasket(BasketMetadata basket) async {
    final confirmed = await _showConfirmDialog(
      'Delete Basket',
      'Are you sure you want to delete "${basket.name}"?',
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
      'Delete Shop',
      'Are you sure you want to delete "${shop.name}"?',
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
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete', style: TextStyle(color: Colors.red)),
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
            decoration: InputDecoration(
              hintText: hint,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text(
                'Create',
                style: TextStyle(color: Colors.black),
              ),
            ),
          ],
        );
      },
    );

    await Future.delayed(const Duration(milliseconds: 100));
    controller.dispose();
    return result;
  }

  // ==================== Helper Methods ====================

  String _getCurrentBasketName() {
    if (currentBasketId.isEmpty) {
      return isLoadingBaskets ? 'Loading...' : 'No Basket';
    }
    if (basket?.id == currentBasketId) return basket!.name;
    if (isLoadingBaskets) return 'Loading...';

    return baskets
        .firstWhere(
          (b) => b.id == currentBasketId,
          orElse: () => BasketMetadata(id: '', name: 'No Basket'),
        )
        .name;
  }

  String _getCurrentShopName() {
    if (isLoadingShops) return 'Loading...';
    if (currentShopId.isEmpty) return 'No Shop';

    return shops
        .firstWhere(
          (s) => s.id == currentShopId,
          orElse: () => ShopMetadata(id: '', name: 'Select Shop'),
        )
        .name;
  }

  // ==================== Sheet Builders ====================

  void _showBottomSheet(String type) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) {
        if (type == 'basket') {
          return SelectionSheet<BasketMetadata>(
            title: 'Select Basket',
            items: baskets,
            isLoading: isLoadingBaskets,
            getLabel: (basket) => basket.name,
            getId: (basket) => basket.id,
            selectedId: currentBasketId,
            icon: Icons.shopping_basket,
            onSelect: _switchBasket,
            onDelete: _confirmDeleteBasket,
            onShare: (basket) =>
                _showShareSheet('baskets', 'basket', basket.id, basket.name),
            isShared: (basket) => basket.isShared,
            onCreate: _createBasket,
          );
        } else {
          return SelectionSheet<ShopMetadata>(
            title: 'Select Shop',
            items: shops,
            isLoading: isLoadingShops,
            getLabel: (shop) => shop.name,
            getId: (shop) => shop.id,
            selectedId: currentShopId,
            icon: Icons.store,
            onSelect: _switchShop,
            onDelete: _confirmDeleteShop,
            onShare: (shop) =>
                _showShareSheet('shops', 'shop', shop.id, shop.name),
            isShared: (shop) => shop.isShared,
            onCreate: _createShop,
          );
        }
      },
    );
  }

  void _showShareSheet(String collection, String noun, String id, String name) {
    Navigator.of(context).pop();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: AppConstants.maxContentWidth),
      builder: (context) =>
          ShareSheet(collection: collection, noun: noun, id: id, name: name),
    );
  }

  void _showSettings() {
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
              child: _buildSettingsSheet(animation),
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
    showModalBottomSheet(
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

  // ==================== UI Builders ====================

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
                  'Shopping',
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
      return const EmptyState(
        icon: Icons.shopping_basket_outlined,
        text: 'No basket yet',
      );
    }

    if (basket == null || basket!.items.isEmpty) {
      return const EmptyState(
        icon: Icons.shopping_cart_outlined,
        text: 'Nothing to buy',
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

  Widget _buildSettingsSheet(Animation<double> animation) {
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
          const Text('Settings', style: AppStyles.sheetTitleStyle),
          const SizedBox(height: 8),
          const SheetHandle(),
          const SizedBox(height: AppStyles.spacingLarge),
          ListTile(
            leading: const Icon(Icons.refresh, color: AppStyles.primaryBlack),
            title: const Text('Refresh'),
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
            title: const Text('About'),
            onTap: () => Navigator.pop(context),
          ),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text('Logout', style: TextStyle(color: Colors.red)),
            onTap: () async {
              Navigator.pop(context);
              await _authService.logout();
              if (mounted) {
                Navigator.of(context).pushReplacementNamed('/auth');
              }
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
