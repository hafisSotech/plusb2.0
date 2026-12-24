import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/item.dart';
import '../data/items_repository.dart';
import 'item_widgets.dart';

class ItemDetailScreen extends ConsumerStatefulWidget {
  final String itemId;
  final bool priceFirst;

  const ItemDetailScreen({
    super.key,
    required this.itemId,
    this.priceFirst = false,
  });

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  final _request = CancelToken();
  Item? _item;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _request.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final item = await ref
          .read(itemsRepositoryProvider)
          .fetch(widget.itemId, cancelToken: _request);
      if (mounted) setState(() => _item = item);
    } on ItemsException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on DioException catch (e) {
      if (!CancelToken.isCancel(e)) rethrow;
    }
  }

  void _retry() {
    setState(() => _error = null);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Scaffold(
      appBar: AppBar(title: const Text('Item')),
      body: _error != null
          ? ErrorRetry(message: _error!, onRetry: _retry)
          : item == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(item.name, style: Theme.of(context).textTheme.titleLarge),
                if (itemCodeLine(item).isNotEmpty) Text(itemCodeLine(item)),
                const SizedBox(height: 16),
                ItemFigures(item: item, priceFirst: widget.priceFirst),
              ],
            ),
    );
  }
}
