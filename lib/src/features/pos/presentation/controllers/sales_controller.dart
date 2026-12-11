import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/storage/local_storage_service.dart';
import '../../domain/models/sale.dart';
import 'cart_controller.dart';
import 'catalog_controller.dart';

class SalesNotifier extends StateNotifier<List<Sale>> {
  final Ref ref;
  static const _uuid = Uuid();

  SalesNotifier(this.ref) : super(LocalStorageService.loadSales());

  Map<String, int> _collectStockChanges(List<Sale> sales, {required int sign}) {
    final changes = <String, int>{};
    for (final sale in sales) {
      for (final item in sale.items) {
        changes[item.product.id] = (changes[item.product.id] ?? 0) + sign * item.quantity;
      }
    }
    return changes;
  }

  Future<Sale?> completeSale({
    required PaymentMethod paymentMethod,
    required double amountPaid,
  }) async {
    final cartState = ref.read(cartProvider);
    if (cartState.items.isEmpty) return null;

    final grandTotal = cartState.grandTotal;
    final change = (amountPaid - grandTotal).clamp(0.0, double.infinity);

    final newSale = Sale(
      id: 'SALE-${_uuid.v4().substring(0, 8).toUpperCase()}',
      date: DateTime.now(),
      items: List.from(cartState.items),
      subtotal: cartState.subtotal,
      discount: cartState.discountAmount,
      total: grandTotal,
      paymentMethod: paymentMethod,
      amountPaid: amountPaid,
      change: change,
      customerName: cartState.customerName,
      notes: cartState.orderNotes,
    );

    final productsNotifier = ref.read(productsProvider.notifier);
    final stockChanges = _collectStockChanges([newSale], sign: -1);
    final stockSaved = await productsNotifier.adjustStockBatch(stockChanges);
    if (!stockSaved) {
      return null;
    }

    final prevSales = state;
    state = [newSale, ...state];
    final saleSaved = await LocalStorageService.saveSales(state);
    if (!saleSaved) {
      state = prevSales;
      await productsNotifier.adjustStockBatch(_collectStockChanges([newSale], sign: 1));
      return null;
    }

    ref.read(cartProvider.notifier).clearCart();
    return newSale;
  }

  /// Elimina una venta/ticket por su ID.
  /// Si [restoreStock] es true (por defecto), reincorpora el stock de los productos vendidos al inventario.
  Future<bool> deleteSale(String saleId, {bool restoreStock = true}) async {
    final saleIndex = state.indexWhere((s) => s.id == saleId);
    if (saleIndex == -1) return false;

    final sale = state[saleIndex];
    final prevSales = state;
    state = state.where((s) => s.id != saleId).toList();
    final saved = await LocalStorageService.saveSales(state);
    if (!saved) {
      state = prevSales;
      return false;
    }

    if (restoreStock) {
      await ref
          .read(productsProvider.notifier)
          .adjustStockBatch(_collectStockChanges([sale], sign: 1));
    }

    return true;
  }

  /// Elimina todas las ventas/tickets del historial.
  /// Si [restoreStock] es true, reincorpora el stock de todos los productos de las ventas eliminadas.
  Future<bool> clearAllSales({bool restoreStock = false}) async {
    final prevSales = state;
    state = [];
    final saved = await LocalStorageService.saveSales(state);
    if (!saved) {
      state = prevSales;
      return false;
    }

    if (restoreStock && prevSales.isNotEmpty) {
      await ref
          .read(productsProvider.notifier)
          .adjustStockBatch(_collectStockChanges(prevSales, sign: 1));
    }

    return true;
  }
}

final salesProvider = StateNotifierProvider<SalesNotifier, List<Sale>>((ref) {
  return SalesNotifier(ref);
});

final todaySalesTotalProvider = Provider<double>((ref) {
  final sales = ref.watch(salesProvider);
  final now = DateTime.now();

  return sales.where((s) {
    return s.date.year == now.year &&
        s.date.month == now.month &&
        s.date.day == now.day;
  }).fold(0.0, (sum, s) => sum + s.total);
});

final todaySalesCountProvider = Provider<int>((ref) {
  final sales = ref.watch(salesProvider);
  final now = DateTime.now();

  return sales.where((s) {
    return s.date.year == now.year &&
        s.date.month == now.month &&
        s.date.day == now.day;
  }).length;
});
