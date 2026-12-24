import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../data/item.dart';
import '../data/items_repository.dart';
import 'item_detail_screen.dart';
import 'item_widgets.dart';

/// Used for both Stock lookup and Price lookup.
class ItemLookupScreen extends ConsumerStatefulWidget {
  final String title;
  final bool priceFirst;

  const ItemLookupScreen({
    super.key,
    required this.title,
    this.priceFirst = false,
  });

  @override
  ConsumerState<ItemLookupScreen> createState() => _ItemLookupScreenState();
}

class _ItemLookupScreenState extends ConsumerState<ItemLookupScreen> {
  static const _debounceTime = Duration(milliseconds: 300);

  final _controller = TextEditingController();
  Timer? _debounce;
  CancelToken? _request;
  String _lastText = '';

  List<Item>? _items;
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _request?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    final q = text.trim();
    if (q == _lastText) return;
    _lastText = q;

    _debounce?.cancel();
    _request?.cancel();
    setState(() {
      _error = null;
      _loading = q.isNotEmpty;
      if (q.isEmpty) _items = null;
    });
    if (q.isNotEmpty) {
      _debounce = Timer(_debounceTime, () => _search(q));
    }
  }

  Future<void> _search(String q) async {
    final request = CancelToken();
    _request = request;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final items = await ref
          .read(itemsRepositoryProvider)
          .search(q, cancelToken: request);
      if (!mounted || request.isCancelled) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } on ItemsException catch (e) {
      if (!mounted || request.isCancelled) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } on DioException catch (e) {
      // Only cancelled requests arrive here; a newer search has taken over.
      if (!CancelToken.isCancel(e)) rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              inputFormatters: [LengthLimitingTextInputFormatter(60)],
              onChanged: _onChanged,
              decoration: const InputDecoration(
                hintText: 'Name, item code or barcode',
                prefixIcon: Icon(LucideIcons.search, size: 20),
              ),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(child: _buildResults()),
        ],
      ),
    );
  }

  Widget _buildResults() {
    if (_error != null) {
      return ErrorRetry(message: _error!, onRetry: () => _search(_lastText));
    }
    final items = _items;
    if (items == null) return const SizedBox.shrink();
    if (items.isEmpty) {
      return _loading
          ? const SizedBox.shrink()
          : const Center(child: Text('No items found.'));
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final item = items[index];
        return Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ItemDetailScreen(
                  itemId: item.itemId,
                  priceFirst: widget.priceFirst,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (itemCodeLine(item).isNotEmpty)
                    Text(
                      itemCodeLine(item),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  const SizedBox(height: 8),
                  ItemFigures(item: item, priceFirst: widget.priceFirst),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
