// lib/services/storage_provider_service.dart
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';

class StorageProviderService {
  final _db = Supabase.instance.client;

  // ── List all providers ───────────────────────────────────
  Future<List<StorageProvider>> listProviders() async {
    final res = await _db.from('storage_providers')
        .select()
        .order('created_at');
    return (res as List).map((j) => StorageProvider.fromJson(j)).toList();
  }

  // ── Connect MEGA ─────────────────────────────────────────
  // Verifies the email+password against MEGA via the Edge Function,
  // then saves credentials (encrypted server-side) to Supabase.
  Future<StorageProvider> connectMega(String email, String password) async {
    final uid = _db.auth.currentUser!.id;

    // Verify credentials via Edge Function (never sent raw to DB)
    final verifyRes = await _db.functions.invoke('mega-proxy', body: {
      'action': 'verify',
      'email': email,
      'password': password,
    });

    if (verifyRes.status != 200 || verifyRes.data['success'] != true) {
      throw Exception(verifyRes.data['error'] ?? 'Could not connect to MEGA. Check your email and password.');
    }

    final totalBytes = verifyRes.data['totalBytes'] as int? ?? 21474836480;
    final usedBytes = verifyRes.data['usedBytes'] as int? ?? 0;

    // Save to DB (Edge Function stores encrypted password via service role key)
    final saveRes = await _db.functions.invoke('mega-proxy', body: {
      'action': 'saveCredentials',
      'email': email,
      'password': password,
      'label': 'MEGA ($email)',
      'totalBytes': totalBytes,
      'usedBytes': usedBytes,
      'addedBy': uid,
    });

    if (saveRes.status != 200) {
      throw Exception('Failed to save MEGA connection.');
    }

    return StorageProvider.fromJson(saveRes.data);
  }

  // ── Connect Google Drive ─────────────────────────────────
  Future<StorageProvider?> connectGoogleDrive() async {
    final uid = _db.auth.currentUser!.id;

    final googleSignIn = GoogleSignIn(
      scopes: [
        'https://www.googleapis.com/auth/drive.file',
        'email',
      ],
    );

    // Sign out first to force account picker
    await googleSignIn.signOut();
    final account = await googleSignIn.signIn();
    if (account == null) return null; // user cancelled

    final auth = await account.authentication;
    final authHeaders = await account.authHeaders;

    // Get quota
    final client = _GAuthClient(http.Client(), authHeaders);
    final driveApi = drive.DriveApi(client);
    final about = await driveApi.about.get($fields: 'storageQuota');
    client.close();

    final totalBytes = int.tryParse(about.storageQuota?.limit ?? '16106127360') ?? 16106127360;
    final usedBytes = int.tryParse(about.storageQuota?.usage ?? '0') ?? 0;

    // Save tokens to Supabase (refresh token only available on first consent)
    final res = await _db.from('storage_providers').upsert({
      'provider_type': 'google_drive',
      'label': 'Google Drive (${account.email})',
      'status': 'connected',
      'google_access_token': auth.accessToken,
      'google_account_email': account.email,
      'total_bytes': totalBytes,
      'used_bytes': usedBytes,
      'last_synced_at': DateTime.now().toIso8601String(),
      'added_by': uid,
    }, onConflict: 'google_account_email').select().single();

    return StorageProvider.fromJson(res);
  }

  // ── Disconnect ───────────────────────────────────────────
  Future<void> disconnect(String providerId) async {
    // Check no files are still on this provider
    final files = await _db.from('files')
        .select('id')
        .eq('storage_provider_id', providerId)
        .is_('deleted_at', null);

    if ((files as List).isNotEmpty) {
      throw Exception(
        'This account still holds ${files.length} file(s). '
        'Delete or move them before disconnecting.'
      );
    }

    await _db.from('storage_providers').delete().eq('id', providerId);
  }

  // ── Reconnect MEGA (session expired) ─────────────────────
  Future<void> reconnectMega(String providerId, String password) async {
    final provider = await _db.from('storage_providers')
        .select()
        .eq('id', providerId)
        .single();

    final verifyRes = await _db.functions.invoke('mega-proxy', body: {
      'action': 'verify',
      'email': provider['mega_email'],
      'password': password,
    });

    if (verifyRes.data['success'] != true) {
      throw Exception(verifyRes.data['error'] ?? 'Reconnect failed. Check your password.');
    }

    await _db.functions.invoke('mega-proxy', body: {
      'action': 'updateCredentials',
      'providerId': providerId,
      'password': password,
    });

    await _db.from('storage_providers').update({
      'status': 'connected',
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', providerId);
  }

  // ── Sync quota ───────────────────────────────────────────
  Future<void> syncQuota(StorageProvider provider) async {
    if (provider.isMega) {
      final res = await _db.functions.invoke('mega-proxy', body: {
        'action': 'getQuota',
        'providerId': provider.id,
      });
      if (res.status == 200) {
        await _db.from('storage_providers').update({
          'total_bytes': res.data['totalBytes'],
          'used_bytes': res.data['usedBytes'],
          'last_synced_at': DateTime.now().toIso8601String(),
        }).eq('id', provider.id);
      }
    } else {
      final googleSignIn = GoogleSignIn(
          scopes: ['https://www.googleapis.com/auth/drive.file']);
      final account = await googleSignIn.signInSilently();
      if (account == null) return;
      final authHeaders = await account.authHeaders;
      final client = _GAuthClient(http.Client(), authHeaders);
      final driveApi = drive.DriveApi(client);
      final about = await driveApi.about.get($fields: 'storageQuota');
      client.close();
      await _db.from('storage_providers').update({
        'total_bytes': int.tryParse(about.storageQuota?.limit ?? '0') ?? 0,
        'used_bytes': int.tryParse(about.storageQuota?.usage ?? '0') ?? 0,
        'last_synced_at': DateTime.now().toIso8601String(),
      }).eq('id', provider.id);
    }
  }

  // ── Combined totals ──────────────────────────────────────
  Future<({int used, int total, int count})> getCombinedTotals() async {
    final providers = await listProviders();
    return (
      used: providers.fold(0, (s, p) => s + p.usedBytes),
      total: providers.fold(0, (s, p) => s + p.totalBytes),
      count: providers.length,
    );
  }
}

class _GAuthClient extends http.BaseClient {
  final http.Client _inner;
  final Map<String, String> _headers;
  _GAuthClient(this._inner, this._headers);
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }
  @override
  void close() => _inner.close();
}
