import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/models.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import 'listing_repository.dart';

/// The student's own listings, with the status actions of M-06.
class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  late final ListingRepository _repo;
  final List<Listing> _items = [];
  bool _loading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _repo = ListingRepository(context.read<UpcxApi>());
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final items = await _repo.mine();
      if (mounted) {
        setState(() {
          _items
            ..clear()
            ..addAll(items);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = userMessage(e));
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _apply(
    Listing listing,
    Future<Listing> Function() action,
    String done,
  ) async {
    setState(() => _busyId = listing.id);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final updated = await action();
      if (mounted) {
        setState(() {
          final index = _items.indexWhere((item) => item.id == listing.id);
          if (index >= 0) {
            _items[index] = updated;
          }
        });
      }
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(userMessage(e))));
    } finally {
      if (mounted) {
        setState(() => _busyId = null);
      }
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<UpcxApi>();
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Volver',
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/perfil');
                      }
                    },
                    icon: const Icon(Icons.arrow_back),
                  ),
                ],
              ),
              Text('Mis avisos', style: displayStyle(size: 28)),
              const SizedBox(height: 4),
              const Text(
                'Pausa, marca como vendidos o retira tus avisos.',
                style: TextStyle(color: upcxMuted),
              ),
              const SizedBox(height: 20),
              ..._content(api),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _content(UpcxApi api) {
    if (_loading && _items.isEmpty) {
      return [
        for (var i = 0; i < 2; i++)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: SizedBox(height: 150, child: SkeletonBlock()),
          ),
      ];
    }
    if (_error != null && _items.isEmpty) {
      return [
        StateMessage(
          icon: Icons.cloud_off_outlined,
          title: 'No pudimos cargar tus avisos',
          message: _error!,
          actionLabel: 'Reintentar',
          onAction: () => unawaited(_load()),
        ),
      ];
    }
    if (_items.isEmpty) {
      return [
        StateMessage(
          icon: Icons.inventory_2_outlined,
          title: 'Aún no tienes avisos',
          message: 'Publica lo que ya no necesitas y los estudiantes UPC podrán verlo.',
          actionLabel: 'Publicar aviso',
          onAction: () => context.go('/publicar'),
        ),
      ];
    }
    return [
      for (final listing in _items)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: _row(api, listing),
        ),
    ];
  }

  Widget _row(UpcxApi api, Listing listing) {
    final busy = _busyId == listing.id;
    final active = listing.isAvailable || listing.isPaused;
    final note = switch (listing.status) {
      'reserved' => 'Tiene un acuerdo en curso. Gestiónalo desde Chats.',
      'sold' => 'Marcado como vendido.',
      'withdrawn' => 'Retirado del catálogo.',
      _ => null,
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 84,
                  height: 84,
                  child: ListingPhoto(url: api.image(listing.imageId)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatPrice(listing.price),
                      style: displayStyle(size: 18),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusChip(status: listing.status),
                        Text(
                          listing.campus,
                          style: const TextStyle(
                            color: upcxMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 10),
            Text(note, style: const TextStyle(color: upcxMuted, height: 1.4)),
          ],
          if (active) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _compact(
                  busy: busy,
                  label: 'Editar',
                  icon: Icons.edit_outlined,
                  onPressed: () async {
                    await context.push('/aviso/${listing.id}/editar');
                    unawaited(_load());
                  },
                ),
                // A continuous offer is never reserved nor sold.
                if (listing.isAvailable && !listing.continuous)
                  _compact(
                    busy: busy,
                    label: 'Reservar',
                    icon: Icons.lock_outline,
                    onPressed: () async {
                      await context.push('/aviso/${listing.id}/reservar');
                      unawaited(_load());
                    },
                  ),
                _compact(
                  busy: busy,
                  label: listing.isPaused ? 'Reactivar' : 'Pausar',
                  icon: listing.isPaused
                      ? Icons.play_arrow_outlined
                      : Icons.pause,
                  onPressed: () => _apply(
                    listing,
                    () => _repo.setStatus(
                      listing.id,
                      listing.isPaused ? 'available' : 'paused',
                    ),
                    listing.isPaused ? 'Aviso reactivado' : 'Aviso pausado',
                  ),
                ),
                if (!listing.continuous)
                  _compact(
                    busy: busy,
                    label: 'Marcar vendido',
                    icon: Icons.sell_outlined,
                    onPressed: () async {
                      final ok = await _confirm(
                        title: '¿Marcar como vendido?',
                        message: 'Un aviso vendido ya no se puede volver a publicar.',
                        action: 'Marcar vendido',
                      );
                      if (ok && mounted) {
                        await _apply(
                          listing,
                          () => _repo.setStatus(listing.id, 'sold'),
                          'Aviso marcado como vendido',
                        );
                      }
                    },
                  ),
                _compact(
                  busy: busy,
                  label: 'Retirar',
                  icon: Icons.delete_outline,
                  tone: upcxGranateDeep,
                  onPressed: () async {
                    final ok = await _confirm(
                      title: '¿Retirar este aviso?',
                      message: 'Dejará de verse en el catálogo y no podrás reactivarlo desde la app.',
                      action: 'Retirar',
                    );
                    if (ok && mounted) {
                      await _apply(
                        listing,
                        () => _repo.withdraw(listing.id),
                        'Aviso retirado',
                      );
                    }
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _compact({
    required bool busy,
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    Color tone = upcxGranate,
  }) => OutlinedButton.icon(
    onPressed: busy ? null : onPressed,
    icon: Icon(icon, size: 18),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      foregroundColor: tone,
      side: BorderSide(color: tone.withValues(alpha: 0.4)),
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
    ),
  );
}
