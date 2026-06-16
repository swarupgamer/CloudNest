// lib/screens/home_screen.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../services/file_service.dart';
import '../services/storage_provider_service.dart';
import '../utils/format.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _fileService = FileService();
  final _providerService = StorageProviderService();

  Map<String, int> _stats = {};
  int _usedBytes = 0, _totalBytes = 0;
  List<Map<String, dynamic>> _activity = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final stats = await _fileService.getStats();
      final totals = await _providerService.getCombinedTotals();
      final activity = await _fileService.getActivityLog(limit: 5);
      if (mounted) setState(() {
        _stats = stats;
        _usedBytes = totals.used;
        _totalBytes = totals.total;
        _activity = activity;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _displayName {
    final user = Supabase.instance.client.auth.currentUser;
    return user?.email?.split('@').first ?? 'there';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          color: AppColors.primary,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Header
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Hello,',
                            style: TextStyle(color: AppColors.onSurfaceSecondary, fontSize: 15)),
                        Text('$_displayName 👋',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.notifications_none_outlined),
                    onPressed: () {},
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Storage card
              _StorageCard(used: _usedBytes, total: _totalBytes, fileCount: _stats['total'] ?? 0),
              const SizedBox(height: 24),

              // Storage providers
              const Text('Storage providers',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 10),
              _ProvidersRow(onTap: () => context.push('/storage-providers')),
              const SizedBox(height: 24),

              // By type
              const Text('By type',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 10),
              _TypeGrid(stats: _stats),
              const SizedBox(height: 24),

              // Recent uploads
              Row(
                children: [
                  const Expanded(child: Text('Recent uploads',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                  TextButton(
                    onPressed: () => context.go('/files'),
                    child: const Text('See all', style: TextStyle(color: AppColors.primary)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_loading)
                const Center(child: CircularProgressIndicator(color: AppColors.primary))
              else if (_activity.isEmpty)
                const Text('No uploads yet. Go to Files to upload your first file.',
                    style: TextStyle(color: AppColors.onSurfaceSecondary))
              else
                ..._activity.map((a) => _ActivityTile(activity: a)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  final int used, total, fileCount;
  const _StorageCard({required this.used, required this.total, required this.fileCount});

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0.0 : (used / total).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Total storage used',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 4),
                Text(formatBytes(used),
                    style: const TextStyle(color: Colors.white, fontSize: 28,
                        fontWeight: FontWeight.bold)),
                Text('of ${formatBytes(total)} across providers',
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 6,
                    backgroundColor: Colors.white24,
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                const SizedBox(height: 8),
                Text('$fileCount file${fileCount == 1 ? '' : 's'}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 64, height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: pct,
                  strokeWidth: 5,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
                Text('${(pct * 100).round()}%',
                    style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.bold, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProvidersRow extends StatefulWidget {
  final VoidCallback onTap;
  const _ProvidersRow({required this.onTap});
  @override
  State<_ProvidersRow> createState() => _ProvidersRowState();
}

class _ProvidersRowState extends State<_ProvidersRow> {
  final _svc = StorageProviderService();
  List _providers = [];

  @override
  void initState() {
    super.initState();
    _svc.listProviders().then((p) { if (mounted) setState(() => _providers = p); });
  }

  @override
  Widget build(BuildContext context) {
    if (_providers.isEmpty) {
      return GestureDetector(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceSecondary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Icon(Icons.add_circle_outline, color: AppColors.primary),
              const SizedBox(width: 12),
              const Expanded(child: Text('Connect MEGA or Google Drive')),
              const Icon(Icons.chevron_right, color: AppColors.onSurfaceSecondary),
            ],
          ),
        ),
      );
    }
    return Row(
      children: _providers.map<Widget>((p) {
        final isMega = p.providerType == 'mega';
        return Expanded(
          child: GestureDetector(
            onTap: widget.onTap,
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceSecondary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(isMega ? Icons.cloud : Icons.add_to_drive,
                      color: AppColors.primary, size: 28),
                  const SizedBox(height: 8),
                  Text(isMega ? 'MEGA' : 'Google Drive',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text('${formatBytes(p.usedBytes)} · ${p.usedBytes ~/ 1024 ~/ 1024 == 0 ? "0 files" : "files"}',
                      style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceSecondary)),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _TypeGrid extends StatelessWidget {
  final Map<String, int> stats;
  const _TypeGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    final types = [
      ('Images', Icons.image_outlined, stats['images'] ?? 0, const Color(0xFF5C8A4A)),
      ('Videos', Icons.videocam_outlined, stats['videos'] ?? 0, const Color(0xFFD32F2F)),
      ('PDFs', Icons.picture_as_pdf_outlined, stats['pdfs'] ?? 0, const Color(0xFFE64A19)),
      ('Documents', Icons.description_outlined, stats['docs'] ?? 0, const Color(0xFF1565C0)),
    ];
    return GridView.count(
      crossAxisCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 8,
      mainAxisSpacing: 8,
      children: types.map((t) => Container(
        decoration: BoxDecoration(
          color: t.$4.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(t.$2, color: t.$4, size: 28),
            const SizedBox(height: 4),
            Text('${t.$3}', style: TextStyle(color: t.$4, fontWeight: FontWeight.bold, fontSize: 16)),
            Text(t.$1, style: const TextStyle(fontSize: 11, color: AppColors.onSurfaceSecondary)),
          ],
        ),
      )).toList(),
    );
  }
}

class _ActivityTile extends StatelessWidget {
  final Map<String, dynamic> activity;
  const _ActivityTile({required this.activity});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.image_outlined, color: AppColors.primary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(activity['description'] ?? activity['action'] ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w500)),
                Text(formatDate(DateTime.parse(activity['created_at'])),
                    style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
