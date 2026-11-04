import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/l10n/locale_controller.dart';
import '../../core/models/models.dart';
import '../../core/theme/upcx_theme.dart';

/// The people this student blocked, each with its way back.
class BlocksScreen extends StatefulWidget {
  const BlocksScreen({super.key});

  @override
  State<BlocksScreen> createState() => _BlocksScreenState();
}

class _BlocksScreenState extends State<BlocksScreen> {
  final List<BlockedStudent> _rows = [];
  int _total = 0;
  bool _loading = false;
  bool _unblocking = false;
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
      final response = await context.read<UpcxApi>().send(
        '/me/blocks',
        query: {'limit': '20', 'offset': '${more ? _rows.length : 0}'},
      );
      if (!mounted) return;
      final rows = [
        for (final row in response.data as List)
          BlockedStudent.fromJson(Map<String, dynamic>.from(row as Map)),
      ];
      setState(() {
        if (!more) _rows.clear();
        _rows.addAll(rows);
        _total =
            int.tryParse(response.header('X-Total-Count') ?? '') ??
            _rows.length;
      });
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unblock(BlockedStudent student) async {
    setState(() {
      _unblocking = true;
      _error = null;
    });
    try {
      await context.read<UpcxApi>().setBlocked(student.id, blocked: false);
      if (mounted) {
        setState(() {
          _rows.remove(student);
          _total--;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = userMessage(error));
    } finally {
      if (mounted) setState(() => _unblocking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const UiText('Personas bloqueadas')),
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(upcxGutter),
          children: [
            const UiText(
              'Ni tú ni estas personas pueden contactarse. No les avisamos que las bloqueaste.',
              style: TextStyle(color: upcxMuted, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (_rows.isEmpty && !_loading && _error == null)
              const UiText('No has bloqueado a nadie.'),
            for (final student in _rows)
              Card(
                color: Colors.white,
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                  // The button moves below a name that leaves it no room.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(student.name),
                          UiText(
                            'Desde el ${formatDate(student.since)}',
                            style: const TextStyle(
                              color: upcxMuted,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: _unblocking ? null : () => _unblock(student),
                        child: const UiText('Desbloquear'),
                      ),
                    ],
                  ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              UiText(_error!),
              TextButton(onPressed: _load, child: const UiText('Reintentar')),
            ],
            if (_loading) const Center(child: CircularProgressIndicator()),
            if (_rows.length < _total && !_loading)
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
