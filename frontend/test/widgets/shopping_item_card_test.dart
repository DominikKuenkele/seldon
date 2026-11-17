import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seldon/l10n/l10n.dart';
import 'package:seldon/models/basket.dart';
import 'package:seldon/widgets/shopping_item_card.dart';

void main() {
  testWidgets('taps next to the consume circle consume the item', (
    tester,
  ) async {
    var consumed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShoppingItemCard(
            item: BasketItem(itemId: 'a', name: 'Milk', canonicalItemId: 'a'),
            isConsumed: false,
            isSliding: false,
            isDeleting: false,
            onConsume: () => consumed++,
            onDelete: () {},
            onSwipeDelete: () {},
          ),
        ),
      ),
    );

    final circle = tester.getCenter(find.byType(DecoratedBox).at(1));
    await tester.tapAt(circle + const Offset(-20, 0));
    await tester.tapAt(circle + const Offset(20, 0));
    await tester.tapAt(circle + const Offset(0, 20));
    expect(consumed, 3);
  });

  testWidgets('a tap on the name edits the item, not the circle', (
    tester,
  ) async {
    var edited = 0;
    var consumed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShoppingItemCard(
            item: BasketItem(
              itemId: 'a',
              name: 'Milk',
              amount: '1l',
              canonicalItemId: 'a',
            ),
            isConsumed: false,
            isSliding: false,
            isDeleting: false,
            onConsume: () => consumed++,
            onDelete: () {},
            onSwipeDelete: () {},
            onEdit: () => edited++,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Milk'));
    await tester.tap(find.text('1l'));
    await tester.tapAt(tester.getCenter(find.byType(DecoratedBox).at(1)));

    expect(edited, 2);
    expect(consumed, 1);
  });

  testWidgets('card keeps its height', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ShoppingItemCard(
                item: BasketItem(
                  itemId: 'a',
                  name: 'Milk',
                  canonicalItemId: 'a',
                ),
                isConsumed: false,
                isSliding: false,
                isDeleting: false,
                onConsume: () {},
                onDelete: () {},
                onSwipeDelete: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(tester.getSize(find.byType(DecoratedBox).first).height, 65);
  });

  testWidgets('the bottom line can be left out', (tester) async {
    BorderSide bottomLine() {
      final row = tester
          .widgetList<Container>(find.byType(Container))
          .map((container) => container.decoration)
          .whereType<BoxDecoration>()
          .map((decoration) => decoration.border)
          .whereType<Border>()
          .singleWhere((border) => border.top == BorderSide.none);
      return row.bottom;
    }

    Future<void> pumpCard({required bool hasBottomBorder}) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ShoppingItemCard(
            item: BasketItem(itemId: 'a', name: 'Milk', canonicalItemId: 'a'),
            isConsumed: false,
            isSliding: false,
            isDeleting: false,
            onConsume: () {},
            onDelete: () {},
            onSwipeDelete: () {},
            hasBottomBorder: hasBottomBorder,
          ),
        ),
      ),
    );

    await pumpCard(hasBottomBorder: true);
    expect(bottomLine().style, BorderStyle.solid);

    await pumpCard(hasBottomBorder: false);
    expect(bottomLine(), BorderSide.none);
  });

  group('while selecting', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      required BasketItem item,
      VoidCallback? onToggleSelection,
      VoidCallback? onEdit,
      VoidCallback? onConsume,
    }) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: ShoppingItemCard(
            item: item,
            isConsumed: false,
            isSliding: false,
            isDeleting: false,
            onConsume: onConsume ?? () {},
            onDelete: () {},
            onSwipeDelete: () {},
            onEdit: onEdit,
            selecting: true,
            onToggleSelection: onToggleSelection,
          ),
        ),
      ),
    );

    testWidgets('a tap toggles the item instead of editing or ticking it off', (
      tester,
    ) async {
      var toggled = 0;
      var edited = 0;
      var consumed = 0;
      await pumpCard(
        tester,
        item: BasketItem(itemId: 'a', name: 'Milk', canonicalItemId: 'a'),
        onToggleSelection: () => toggled++,
        onEdit: () => edited++,
        onConsume: () => consumed++,
      );

      await tester.tap(find.text('Milk'));
      await tester.tap(find.byKey(const ValueKey('selection-marker')));
      await tester.drag(find.text('Milk'), const Offset(-500, 0));
      await tester.pumpAndSettle();

      expect((toggled, edited, consumed), (2, 0, 0));
    });

    testWidgets('a recommendation has no marker', (tester) async {
      await pumpCard(
        tester,
        item: BasketItem(
          itemId: 'a',
          name: 'Eggs',
          canonicalItemId: 'a',
          recommended: true,
        ),
      );

      expect(find.byKey(const ValueKey('selection-marker')), findsNothing);
    });
  });
}
