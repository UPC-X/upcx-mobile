import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';
import 'support_screen.dart';

class SupportRequestsScreen extends StatefulWidget {
  const SupportRequestsScreen({super.key});
  @override
  State<SupportRequestsScreen> createState() => _SupportRequestsScreenState();
}

class _SupportRequestsScreenState extends State<SupportRequestsScreen> {
  final List<Map<String, dynamic>> _tickets = [];
  int _total = 0;
  bool _loading = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final offset = more ? _tickets.length : 0;
      final response = await context.read<UpcxApi>().send(
        '/me/support',
        query: {'limit': '20', 'offset': '$offset'},
      );
      if (!mounted) return;
      final tickets = [
        for (final ticket in response.data as List)
          Map<String, dynamic>.from(ticket as Map),
      ];
      setState(() {
        if (!more) _tickets.clear();
        _tickets.addAll(tickets);
        _total =
            int.tryParse(response.header('X-Total-Count') ?? '') ??
            _tickets.length;
      });
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Mis consultas')),
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(upcxGutter),
          children: [
            FilledButton.icon(
              onPressed: () async {
                await context.push('/soporte');
                if (mounted) _load();
              },
              icon: const Icon(Icons.add),
              label: const UiText('Nueva consulta'),
            ),
            const SizedBox(height: 16),
            if (_tickets.isEmpty && !_loading && _error == null)
              const UiText('Todavía no has enviado consultas.'),
            for (final ticket in _tickets)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        ticket['subject'] as String,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(ticket['body'] as String),
                      const SizedBox(height: 8),
                      UiText(supportStatusLabel(ticket['status'] as String)),
                      UiText(
                        '${ticket['id']} · ${formatDate(DateTime.parse(ticket['created_at'] as String))}',
                      ),
                    ],
                  ),
                ),
              ),
            if (_error != null) ...[
              UiText(_error!),
              TextButton(
                onPressed: () => _load(more: _tickets.isNotEmpty),
                child: const UiText('Reintentar'),
              ),
            ],
            if (_loading) const Center(child: CircularProgressIndicator()),
            if (_tickets.length < _total && !_loading)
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
