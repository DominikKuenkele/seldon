import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}
