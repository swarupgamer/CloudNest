// lib/screens/storage_providers_screen.dart
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/storage_provider_service.dart';
import '../models/models.dart';
import '../utils/format.dart';

class StorageProvidersScreen extends StatefulWidget {
  const StorageProvidersScreen({super.key});
  @override
  State<StorageProvidersScreen> createState() => _StorageProvidersScreenState();
}

class _StorageProvidersScreenState extends State<StorageProvidersScreen> {
  final _svc = StorageProviderService();
  List<StorageProvider> _providers = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    final p = await _svc.listProviders();
    if (mounted) setState(() { _providers = p; _loading = false; });
  }

  int get _totalUsed => _providers.fold(0, (s, p) => s + p.usedBytes);
  int get _totalCap  => _providers.fold(0, (s, p) => s + p.totalBytes);

  @override
  Widget build(BuildContext context) {
    final pct = _totalCap == 0 ? 0.0 : _totalUsed / _totalCap;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Storage providers')),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppColors.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Combined card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total storage', style: TextStyle(color: Colors.white70)),
                        const SizedBox(height: 4),
                        Text(formatBytes(_totalUsed),
                            style: const TextStyle(color: Colors.white, fontSize: 28,
                                fontWeight: FontWeight.bold)),
                        Text('of ${formatBytes(_totalCap)} across providers',
                            style: const TextStyle(color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct,
                            minHeight: 8,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation(Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text('Connected accounts',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  if (_providers.isEmpty)
                    const Text('No accounts connected yet.',
                        style: TextStyle(color: AppColors.onSurfaceSecondary)),
                  ..._providers.map((p) => _ProviderCard(
                    provider: p,
                    onReconnect: () => _reconnectDialog(p),
                    onDisconnect: () => _disconnect(p),
                    onSync: () => _svc.syncQuota(p).then((_) => _load()),
                  )),
                  const SizedBox(height: 16),
                  const Text('Add account',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  const SizedBox(height: 8),
                  _AddTile(
                    icon: Icons.cloud_outlined,
                    title: 'Connect MEGA',
                    subtitle: 'Sign in with email & password · 20GB free',
                    onTap: _connectMegaDialog,
                  ),
                  const SizedBox(height: 8),
                  _AddTile(
                    icon: Icons.add_to_drive_outlined,
                    title: 'Connect Google Drive',
                    subtitle: 'Sign in with Google account · 15GB free',
                    onTap: _connectGoogle,
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _connectMegaDialog() async {
    final emailCtrl = TextEditingController();
    final passCtrl  = TextEditingController();
    bool obscure = true;
    String? err;
    bool loading = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: const Text('Connect MEGA'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Enter your MEGA account credentials. CloudNest will '
                'store your group files in a "CloudNest" folder there.',
                style: TextStyle(fontSize: 13, color: AppColors.onSurfaceSecondary)),
            const SizedBox(height: 16),
            TextField(controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'Email',
                    prefixIcon: Icon(Icons.email_outlined))),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl, obscureText: obscure,
              decoration: InputDecoration(
                hintText: 'Password', prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => set(() => obscure = !obscure),
                ),
              ),
            ),
            if (err != null) ...[
              const SizedBox(height: 8),
              Text(err!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
            ],
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: loading ? null : () async {
                set(() { loading = true; err = null; });
                try {
                  await _svc.connectMega(emailCtrl.text.trim(), passCtrl.text);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();
                } catch (e) {
                  set(() { loading = false; err = e.toString().replaceAll('Exception: ', ''); });
                }
              },
              child: loading
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Connect'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _connectGoogle() async {
    try {
      final p = await _svc.connectGoogleDrive();
      if (p == null) return; // cancelled
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Google Drive connected.')));
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppColors.error));
    }
  }

  Future<void> _reconnectDialog(StorageProvider p) async {
    final ctrl = TextEditingController();
    String? err;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('Reconnect ${p.label}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: ctrl, obscureText: true,
                decoration: const InputDecoration(hintText: 'Password',
                    prefixIcon: Icon(Icons.lock_outline))),
            if (err != null) Text(err!, style: const TextStyle(color: AppColors.error)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(onPressed: () async {
              try {
                await _svc.reconnectMega(p.id, ctrl.text);
                if (ctx.mounted) Navigator.pop(ctx);
                _load();
              } catch (e) { set(() => err = e.toString()); }
            }, child: const Text('Reconnect')),
          ],
        ),
      ),
    );
  }

  Future<void> _disconnect(StorageProvider p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Disconnect ${p.label}?'),
        content: const Text('Files on this account must be deleted first.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Disconnect', style: TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _svc.disconnect(p.id);
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error));
    }
  }
}

class _ProviderCard extends StatelessWidget {
  final StorageProvider provider;
  final VoidCallback onReconnect, onDisconnect, onSync;
  const _ProviderCard({required this.provider, required this.onReconnect,
      required this.onDisconnect, required this.onSync});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSecondary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(provider.isMega ? Icons.cloud : Icons.add_to_drive, color: AppColors.primary, size: 28),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(provider.isMega ? 'MEGA' : 'Google Drive',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(provider.accountEmail ?? '',
                  style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceSecondary)),
            ])),
            PopupMenuButton<String>(
              onSelected: (v) { if (v == 'sync') onSync(); else onDisconnect(); },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'sync', child: Text('Refresh usage')),
                const PopupMenuItem(value: 'disconnect', child: Text('Disconnect')),
              ],
            ),
          ]),
          const SizedBox(height: 10),
          if (provider.needsReauth)
            Row(children: [
              const Icon(Icons.warning_amber, color: AppColors.error, size: 16),
              const SizedBox(width: 6),
              const Expanded(child: Text('Session expired',
                  style: TextStyle(color: AppColors.error, fontSize: 12))),
              TextButton(onPressed: onReconnect, child: const Text('Reconnect')),
            ])
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: provider.usageFraction,
                minHeight: 6,
                backgroundColor: AppColors.surfaceTertiary,
                valueColor: AlwaysStoppedAnimation(
                  provider.usageFraction > 0.9 ? AppColors.error : AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text('${formatBytes(provider.usedBytes)} of ${formatBytes(provider.totalBytes)}',
                style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceSecondary)),
          ],
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _AddTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceSecondary,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.onSurfaceSecondary)),
            ])),
            const Icon(Icons.chevron_right, color: AppColors.onSurfaceSecondary),
          ]),
        ),
      ),
    );
  }
}
