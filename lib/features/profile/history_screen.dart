import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_segmented.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _role = 'buying';
  final List<Map<String, dynamic>> _rows = [];
  bool _loading = false;
  bool _more = true;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loading || !_more)) return;
    final generation = ++_generation;
    final offset = more ? _rows.length : 0;
    setState(() {
      _loading = true;
      _error = null;
      if (!more) _rows.clear();
    });
    try {
      final response = await context.read<UpcxApi>().send(
        '/me/history',
        query: {'role': _role, 'limit': '20', 'offset': '$offset'},
      );
      if (!mounted || generation != _generation) return;
      final rows = [
        for (final row in response.data as List)
          Map<String, dynamic>.from(row as Map),
      ];
      setState(() {
        _rows.addAll(rows);
        _more = rows.length == 20;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = userMessage(error));
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Historial')),
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(upcxGutter),
          children: [
            UpcxSegmented(
              labels: const ['Compras', 'Ventas'],
              selected: _role == 'buying' ? 0 : 1,
              onChanged: (index) {
                final role = index == 0 ? 'buying' : 'selling';
                if (role == _role) return;
                _role = role;
                _load();
              },
            ),
            const SizedBox(height: 16),
            if (_rows.isEmpty && !_loading && _error == null)
              const UiText('Todavía no hay operaciones completadas.'),
            for (final row in _rows)
              Card(
                child: ListTile(
                  title: Text(row['title'] as String),
                  subtitle: Text(
                    '${row['counterpart_name']} · ${formatDate(DateTime.parse(row['meeting_at'] as String))} · ${formatPrice(row['price'] as num)}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(
                    '/chats/${row['conversation_id']}/cierre?acuerdo=${row['deal_id']}',
                  ),
                ),
              ),
            if (_error != null) ...[
              UiText(_error!),
              TextButton(
                onPressed: () => _load(more: _rows.isNotEmpty),
                child: const UiText('Reintentar'),
              ),
            ],
            if (_loading) const Center(child: CircularProgressIndicator()),
            if (_more && !_loading && _rows.isNotEmpty)
              TextButton(
                onPressed: () => _load(more: true),
                child: const UiText('Cargar más'),
              ),
          ],
        ),
      ),
    ),
  );
}
