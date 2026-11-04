import '../../core/l10n/locale_controller.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api/upcx_api.dart';
import '../../core/format.dart';
import '../../core/models/models.dart';
import '../../core/session/session_controller.dart';
import '../../core/theme/upcx_theme.dart';
import '../../core/widgets/upcx_widgets.dart';
import '../safety/student_safety_dialog.dart';

const _starColor = Color(0xffb7791f);

class PublicProfileScreen extends StatefulWidget {
  const PublicProfileScreen({super.key, required this.id, this.own = false});

  final String id;
  final bool own;

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  late Future<PublicProfile> _profile;
  final List<PublicReview> _extra = [];
  bool _loadingMore = false;
  String? _moreError;

  /// Nobody reports or blocks their own account.
  late final bool _isSelf;

  @override
  void initState() {
    super.initState();
    _isSelf =
        widget.own || widget.id == context.read<SessionController>().me?.id;
    _profile = _fetch();
  }

  Future<PublicProfile> _fetch() async {
    final data = await context.read<UpcxApi>().call('/students/${widget.id}');
    return PublicProfile.fromJson(Map<String, dynamic>.from(data as Map));
  }

  Future<void> _loadMore(PublicProfile profile) async {
    if (_loadingMore) return;
    setState(() {
      _loadingMore = true;
      _moreError = null;
    });
    try {
      final response = await context.read<UpcxApi>().send(
        '/students/${widget.id}',
        query: {
          'limit': '20',
          'offset': '${profile.reviews.length + _extra.length}',
        },
      );
      final next = PublicProfile.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
      if (mounted) setState(() => _extra.addAll(next.reviews));
    } catch (error) {
      if (mounted) setState(() => _moreError = userMessage(error));
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _retry() {
    setState(() {
      _extra.clear();
      _profile = _fetch();
    });
  }

  void _openSafety(PublicProfile profile) => unawaited(
    showStudentSafety(
      context,
      studentId: profile.id,
      name: profile.name,
      blocked: profile.blockedByMe,
      onBlockChanged: (_) {
        if (mounted) _retry();
      },
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: UiText(widget.own ? 'Mi reputación' : 'Perfil del estudiante'),
    ),
    body: SafeArea(
      child: FutureBuilder<PublicProfile>(
        future: _profile,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: StateMessage(
                icon: Icons.person_off_outlined,
                title: 'No pudimos abrir este perfil',
                message: userMessage(snapshot.error!),
                actionLabel: 'Reintentar',
                onAction: _retry,
              ),
            );
          }
          final profile = snapshot.data;
          if (profile == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return _ProfileBody(
            profile: profile,
            own: widget.own,
            reviews: [...profile.reviews, ..._extra],
            loadingMore: _loadingMore,
            moreError: _moreError,
            onMore: () => _loadMore(profile),
            onSafety: _isSelf ? null : () => _openSafety(profile),
          );
        },
      ),
    ),
  );
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({
    required this.profile,
    required this.own,
    required this.reviews,
    required this.loadingMore,
    required this.moreError,
    required this.onMore,
    required this.onSafety,
  });

  final PublicProfile profile;
  final bool own;
  final List<PublicReview> reviews;
  final bool loadingMore;
  final String? moreError;
  final VoidCallback onMore;
  final VoidCallback? onSafety;

  @override
  Widget build(BuildContext context) {
    final academic = [
      profile.campus,
      profile.career,
      profile.cycle,
    ].whereType<String>().where((part) => part.isNotEmpty).join(' · ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(upcxGutter, 12, upcxGutter, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(upcxGutter),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(upcxRadiusCard),
          ),
          child: Column(
            children: [
              InitialsAvatar(name: profile.name, radius: 32),
              const SizedBox(height: 8),
              Text(
                profile.name,
                textAlign: TextAlign.center,
                style: displayStyle(size: 18),
              ),
              if (academic.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  academic,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: upcxMuted, fontSize: 13),
                ),
              ],
              const SizedBox(height: 12),
              const VerifiedPill(),
              if (profile.blockedByMe) ...[
                const SizedBox(height: 12),
                UiText(
                  'Bloqueaste a ${profile.name}.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: upcxMuted),
                ),
              ],
              if (onSafety != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onSafety,
                  icon: const Icon(Icons.flag_outlined),
                  label: const UiText('Reportar o bloquear'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        UiText(
          countLabel(
            profile.activeListingsCount,
            'aviso activo',
            'avisos activos',
          ),
          style: const TextStyle(color: upcxMuted, fontSize: 13),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _StatCard(
                  icon: Icons.star_rounded,
                  iconColor: _starColor,
                  value: profile.reviewCount == 0
                      ? 'Nuevo'
                      : profile.rating.toStringAsFixed(1),
                  label: profile.reviewCount == 0
                      ? 'Sin reseñas aún'
                      : countLabel(profile.reviewCount, 'reseña', 'reseñas'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  icon: Icons.sell_outlined,
                  iconColor: upcxGranate,
                  value:
                      '${own ? profile.completedDealsCount : profile.salesCount}',
                  label: own
                      ? profile.completedDealsCount == 1
                            ? 'Operación completada'
                            : 'Operaciones completadas'
                      : profile.salesCount == 1
                      ? 'venta completada'
                      : 'ventas completadas',
                ),
              ),
            ],
          ),
        ),
        if (own) ...[
          const SizedBox(height: 16),
          UiText(
            countLabel(
              profile.positiveReviews,
              'valoración positiva',
              'valoraciones positivas',
            ),
          ),
          const SizedBox(height: 8),
          for (var stars = 5; stars >= 1; stars--)
            UiText('$stars ★: ${profile.ratingBreakdown['$stars'] ?? 0}'),
        ],
        if (profile.noShowDeclarations > 0) ...[
          const SizedBox(height: 12),
          UiText(
            'Inasistencias declaradas por sus contrapartes: '
            '${profile.noShowDeclarations}',
            style: const TextStyle(color: upcxMuted, height: 1.4),
          ),
        ],
        const SizedBox(height: 24),
        UiText('Reseñas', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (reviews.isEmpty)
          const UiText(
            'Aún no tiene reseñas.',
            style: TextStyle(color: upcxMuted),
          )
        else
          for (final review in reviews)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ReviewCard(review: review),
            ),
        if (moreError != null) UiText(moreError!),
        if (reviews.length < profile.reviewCount)
          TextButton(
            onPressed: loadingMore ? null : onMore,
            child: UiText(loadingMore ? 'Cargando…' : 'Cargar más'),
          ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: iconColor),
        const SizedBox(height: 4),
        UiText(value, style: displayStyle(size: 18)),
        const SizedBox(height: 2),
        UiText(label, style: const TextStyle(color: upcxMuted, fontSize: 12)),
      ],
    ),
  );
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});

  final PublicReview review;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(upcxRadiusCard),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= review.rating
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                size: 18,
                color: _starColor,
              ),
            const Spacer(),
            Text(
              review.reviewerName,
              style: const TextStyle(color: upcxMuted, fontSize: 13),
            ),
          ],
        ),
        if (review.comment.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(review.comment, style: const TextStyle(height: 1.4)),
        ],
      ],
    ),
  );
}
