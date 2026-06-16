// lib/screens/profile_screen.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../theme/app_theme.dart';
import '../services/storage_provider_service.dart';
import '../utils/format.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _svc = StorageProviderService();
  List _providers = [];
  int _used = 0, _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final providers = await _svc.listProviders();
    final totals = await _svc.getCombinedTotals();
    if (mounted) setState(() {
      _providers = providers;
      _used = totals.used;
      _total = totals.total;
    });
  }

  String get _email => Supabase.instance.client.auth.currentUser?.email ?? '';
  String get _name => _email.split('@').first;
  String get _initial => _name.isNotEmpty ? _name[0].toUpperCase() : 'U';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        children: [
          // Avatar header
          Container(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: AppColors.primary,
                  child: Text(_initial,
                      style: const TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 12),
                Text(_name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text(_email, style: const TextStyle(color: AppColors.onSurfaceSecondary)),
              ],
            ),
          ),

          // Storage providers
          const _SectionHeader('STORAGE PROVIDERS'),
          ..._providers.map((p) => _ProviderTile(provider: p)),
          _ListTile(
            icon: Icons.add_circle_outline,
            title: 'Add storage account',
            iconColor: AppColors.primary,
            onTap: () => context.push('/storage-providers').then((_) => _load()),
          ),

          // Account
          const _SectionHeader('ACCOUNT'),
          _ListTile(
            icon: Icons.delete_outline,
            title: 'Trash',
            onTap: () => context.push('/trash'),
          ),
          _ListTile(
            icon: Icons.devices_outlined,
            title: 'Sessions',
            onTap: () {},
          ),
          _ListTile(
            icon: Icons.notifications_none_outlined,
            title: 'Notifications',
            onTap: () {},
          ),

          // Security
          const _SectionHeader('SECURITY'),
          _ListTile(
            icon: Icons.logout,
            title: 'Sign out of this device',
            onTap: () async {
              await Supabase.instance.client.auth.signOut();
              if (context.mounted) context.go('/login');
            },
          ),
          _ListTile(
            icon: Icons.logout,
            title: 'Sign out everywhere',
            iconColor: AppColors.error,
            textColor: AppColors.error,
            onTap: () async {
              await Supabase.instance.client.auth.signOut(scope: SignOutScope.global);
              if (context.mounted) context.go('/login');
            },
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(text,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
              color: AppColors.onSurfaceSecondary, letterSpacing: 1)),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  final dynamic provider;
  const _ProviderTile({required this.provider});
  @override
  Widget build(BuildContext context) {
    final isMega = provider.providerType == 'mega';
    final pct = provider.usageFraction;
    return ListTile(
      leading: Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          color: AppColors.primary.withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(isMega ? Icons.cloud : Icons.add_to_drive, color: AppColors.primary),
      ),
      title: Text(isMega ? 'MEGA' : 'Google Drive',
          style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${formatBytes(provider.usedBytes)} of ${formatBytes(provider.totalBytes)}'),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 4,
              backgroundColor: AppColors.surfaceTertiary,
              valueColor: AlwaysStoppedAnimation(
                pct > 0.9 ? AppColors.error : AppColors.primary,
              ),
            ),
          ),
        ],
      ),
      trailing: const Icon(Icons.chevron_right, color: AppColors.onSurfaceSecondary),
      onTap: () => context.push('/storage-providers'),
    );
  }
}

class _ListTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color? iconColor;
  final Color? textColor;
  final VoidCallback onTap;
  const _ListTile({required this.icon, required this.title, required this.onTap,
      this.iconColor, this.textColor});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Container(
        width: 40, height: 40,
        decoration: BoxDecoration(
          color: (iconColor ?? AppColors.onSurfaceSecondary).withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: iconColor ?? AppColors.onSurfaceSecondary, size: 20),
      ),
      title: Text(title, style: TextStyle(color: textColor)),
      trailing: const Icon(Icons.chevron_right, color: AppColors.onSurfaceSecondary),
      onTap: onTap,
    );
  }
}
