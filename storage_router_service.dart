// lib/services/storage_router_service.dart
import 'dart:io';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';
import '../utils/constants.dart';

class StorageRouterService {
  final _db = Supabase.instance.client;

  // ── Pick provider ────────────────────────────────────────
  // Picks MEGA first, falls back to Google Drive, based on free space.
  Future<StorageProvider> pickProvider(int fileSizeBytes) async {
    final res = await _db.from('storage_providers')
        .select()
        .eq('status', 'connected')
        .order('provider_type'); // mega sorts before google_drive alphabetically

    final providers = (res as List).map((j) => StorageProvider.fromJson(j)).toList();

    // MEGA first (per spec), then Google Drive
    final sorted = [
      ...providers.where((p) => p.isMega),
      ...providers.where((p) => p.isGoogle),
    ];

    for (final p in sorted) {
      final free = p.totalBytes - p.usedBytes;
      if (free >= fileSizeBytes) return p;
    }

    throw Exception(
      'No connected storage account has enough free space. '
      'Connect another MEGA or Google Drive account in Profile → Storage providers.'
    );
  }

  // ── Upload ───────────────────────────────────────────────
  Future<String> uploadToProvider({
    required StorageProvider provider,
    required File file,
    required String fileName,
    required String mimeType,
    void Function(int sent, int total)? onProgress,
  }) async {
    if (provider.isMega) {
      return await _uploadToMega(provider, file, fileName, onProgress);
    } else {
      return await _uploadToGoogleDrive(provider, file, fileName, mimeType, onProgress);
    }
  }

  // ── MEGA upload ──────────────────────────────────────────
  // MEGA upload is proxied through the Supabase Edge Function
  // (mega-proxy) since megajs doesn't run in Flutter directly.
  // For a full implementation, the Edge Function handles the
  // actual MEGA API calls server-side.
  Future<String> _uploadToMega(
    StorageProvider provider,
    File file,
    String fileName,
    void Function(int, int)? onProgress,
  ) async {
    final session = _db.auth.currentSession;
    final size = await file.length();
    final bytes = await file.readAsBytes();

    final response = await _db.functions.invoke(
      'mega-proxy',
      body: {
        'action': 'upload',
        'providerId': provider.id,
        'fileName': fileName,
        'fileSize': size,
        // In production: send as multipart or chunked
        // For now: base64 for small files; chunked for large
        'fileData': bytes,
      },
    );

    if (response.status != 200) {
      throw Exception('MEGA upload failed: ${response.data}');
    }

    return response.data['objectKey'] as String;
  }

  // ── Google Drive upload ──────────────────────────────────
  Future<String> _uploadToGoogleDrive(
    StorageProvider provider,
    File file,
    String fileName,
    String mimeType,
    void Function(int, int)? onProgress,
  ) async {
    // Get authenticated Google account
    final googleSignIn = GoogleSignIn(
      scopes: ['https://www.googleapis.com/auth/drive.file'],
    );

    GoogleSignInAccount? account;
    try {
      account = await googleSignIn.signInSilently();
      account ??= await googleSignIn.signIn();
    } catch (e) {
      throw Exception('Google sign-in failed: $e');
    }

    if (account == null) throw Exception('Google sign-in cancelled.');

    final authHeaders = await account.authHeaders;
    final authenticateClient = _AuthenticatedClient(http.Client(), authHeaders);
    final driveApi = drive.DriveApi(authenticateClient);

    // Ensure CloudNest folder exists
    final folderId = await _ensureGDriveFolder(driveApi);

    // Upload file
    final size = await file.length();
    final media = drive.Media(file.openRead(), size, contentType: mimeType);
    final driveFile = drive.File()
      ..name = fileName
      ..parents = [folderId];

    final result = await driveApi.files.create(
      driveFile,
      uploadMedia: media,
    );

    authenticateClient.close();
    return result.id!;
  }

  Future<String> _ensureGDriveFolder(drive.DriveApi driveApi) async {
    final list = await driveApi.files.list(
      q: "name='CloudNest' and mimeType='application/vnd.google-apps.folder' and trashed=false",
      spaces: 'drive',
    );

    if (list.files != null && list.files!.isNotEmpty) {
      return list.files!.first.id!;
    }

    final folder = drive.File()
      ..name = 'CloudNest'
      ..mimeType = 'application/vnd.google-apps.folder';

    final created = await driveApi.files.create(folder);
    return created.id!;
  }

  // ── Get download URL ─────────────────────────────────────
  Future<String> getDownloadUrl({
    required String providerId,
    required String objectKey,
    required String fileName,
  }) async {
    final res = await _db.from('storage_providers')
        .select('provider_type, google_access_token')
        .eq('id', providerId)
        .single();

    if (res['provider_type'] == 'google_drive') {
      return 'https://drive.google.com/uc?export=download&id=$objectKey';
    }

    // For MEGA: proxy through Edge Function to get a temporary download link
    final response = await _db.functions.invoke('mega-proxy', body: {
      'action': 'getDownloadUrl',
      'providerId': providerId,
      'objectKey': objectKey,
    });
    return response.data['downloadUrl'] as String;
  }

  // ── Delete from provider ─────────────────────────────────
  Future<void> deleteFromProvider({
    required String providerId,
    required String objectKey,
  }) async {
    final res = await _db.from('storage_providers')
        .select('provider_type')
        .eq('id', providerId)
        .single();

    if (res['provider_type'] == 'mega') {
      await _db.functions.invoke('mega-proxy', body: {
        'action': 'delete',
        'providerId': providerId,
        'objectKey': objectKey,
      });
    } else {
      // Google Drive delete
      final googleSignIn = GoogleSignIn(
        scopes: ['https://www.googleapis.com/auth/drive.file'],
      );
      final account = await googleSignIn.signInSilently();
      if (account != null) {
        final authHeaders = await account.authHeaders;
        final client = _AuthenticatedClient(http.Client(), authHeaders);
        final driveApi = drive.DriveApi(client);
        await driveApi.files.delete(objectKey);
        client.close();
      }
    }
  }
}

// HTTP client that injects Google auth headers
class _AuthenticatedClient extends http.BaseClient {
  final http.Client _inner;
  final Map<String, String> _headers;
  _AuthenticatedClient(this._inner, this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
