// lib/services/file_service.dart
import 'dart:io';
import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/models.dart';
import 'storage_router_service.dart';

class FileService {
  final _db = Supabase.instance.client;
  final _router = StorageRouterService();

  // ── List files ──────────────────────────────────────────
  Future<List<CloudFile>> listFiles({String? folderId}) async {
    var query = _db
        .from('files')
        .select()
        .is_('deleted_at', null)
        .order('created_at', ascending: false);

    if (folderId != null) {
      query = query.eq('folder_id', folderId);
    } else {
      query = query.is_('folder_id', null);
    }

    final res = await query;
    return (res as List).map((j) => CloudFile.fromJson(j)).toList();
  }

  // ── List folders ────────────────────────────────────────
  Future<List<CloudFolder>> listFolders({String? parentId}) async {
    var query = _db
        .from('folders')
        .select()
        .order('name');

    if (parentId != null) {
      query = query.eq('parent_id', parentId);
    } else {
      query = query.is_('parent_id', null);
    }

    final res = await query;
    return (res as List).map((j) => CloudFolder.fromJson(j)).toList();
  }

  // ── Upload file ─────────────────────────────────────────
  Future<CloudFile> uploadFile({
    required File file,
    String? folderId,
    void Function(int sent, int total)? onProgress,
  }) async {
    final fileName = file.path.split('/').last;
    final mimeType = lookupMimeType(file.path) ?? 'application/octet-stream';
    final size = await file.length();
    final uid = _db.auth.currentUser!.id;

    // Pick best storage provider
    final provider = await _router.pickProvider(size);

    // Upload to the provider (MEGA or Google Drive)
    final objectKey = await _router.uploadToProvider(
      provider: provider,
      file: file,
      fileName: fileName,
      mimeType: mimeType,
      onProgress: onProgress,
    );

    // Save metadata to Supabase
    final res = await _db.from('files').insert({
      'name': fileName,
      'folder_id': folderId,
      'storage_provider_id': provider.id,
      'object_key': objectKey,
      'size_bytes': size,
      'mime_type': mimeType,
      'uploaded_by': uid,
    }).select().single();

    // Update provider used_bytes
    await _db.from('storage_providers').update({
      'used_bytes': provider.usedBytes + size,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', provider.id);

    // Log activity
    await _logActivity('uploaded', fileId: res['id'],
        description: 'Uploaded "$fileName"');

    return CloudFile.fromJson(res);
  }

  // ── Soft delete (move to trash) ─────────────────────────
  Future<void> moveToTrash(String fileId) async {
    await _db.from('files')
        .update({'deleted_at': DateTime.now().toIso8601String()})
        .eq('id', fileId);
    await _logActivity('deleted', fileId: fileId, description: 'Moved to trash');
  }

  // ── Restore from trash ──────────────────────────────────
  Future<void> restoreFromTrash(String fileId) async {
    await _db.from('files')
        .update({'deleted_at': null})
        .eq('id', fileId);
    await _logActivity('restored', fileId: fileId, description: 'Restored from trash');
  }

  // ── Permanent delete ────────────────────────────────────
  Future<void> permanentDelete(String fileId) async {
    final file = await _db.from('files').select().eq('id', fileId).single();
    await _router.deleteFromProvider(
      providerId: file['storage_provider_id'],
      objectKey: file['object_key'],
    );
    await _db.from('storage_providers').update({
      'used_bytes': _db.rpc('greatest', params: {
        'a': 0, 'b': '(select used_bytes from storage_providers where id = storage_provider_id) - ${file['size_bytes']}'
      }),
    }).eq('id', file['storage_provider_id']);
    await _db.from('files').delete().eq('id', fileId);
  }

  // ── Rename ──────────────────────────────────────────────
  Future<void> renameFile(String fileId, String newName) async {
    await _db.from('files').update({'name': newName}).eq('id', fileId);
  }

  // ── Get download URL ────────────────────────────────────
  Future<String> getDownloadUrl(CloudFile file) async {
    return await _router.getDownloadUrl(
      providerId: file.storageProviderId,
      objectKey: file.objectKey,
      fileName: file.name,
    );
  }

  // ── Trash list ──────────────────────────────────────────
  Future<List<CloudFile>> listTrash() async {
    final res = await _db.from('files').select()
        .not('deleted_at', 'is', null)
        .order('deleted_at', ascending: false);
    return (res as List).map((j) => CloudFile.fromJson(j)).toList();
  }

  // ── Search ──────────────────────────────────────────────
  Future<List<CloudFile>> search(String query) async {
    final res = await _db.from('files').select()
        .is_('deleted_at', null)
        .ilike('name', '%$query%')
        .order('created_at', ascending: false)
        .limit(50);
    return (res as List).map((j) => CloudFile.fromJson(j)).toList();
  }

  // ── Folders ─────────────────────────────────────────────
  Future<CloudFolder> createFolder(String name, {String? parentId}) async {
    final uid = _db.auth.currentUser!.id;
    final res = await _db.from('folders').insert({
      'name': name,
      'parent_id': parentId,
      'created_by': uid,
    }).select().single();
    await _logActivity('created_folder', folderId: res['id'],
        description: 'Created folder "$name"');
    return CloudFolder.fromJson(res);
  }

  Future<void> renameFolder(String folderId, String newName) async {
    await _db.from('folders').update({'name': newName}).eq('id', folderId);
  }

  Future<void> deleteFolder(String folderId) async {
    await _db.from('folders').delete().eq('id', folderId);
  }

  // ── Activity log ────────────────────────────────────────
  Future<List<Map<String, dynamic>>> getActivityLog({int limit = 20}) async {
    final res = await _db.from('activity_log').select()
        .order('created_at', ascending: false)
        .limit(limit);
    return List<Map<String, dynamic>>.from(res);
  }

  Future<void> _logActivity(String action, {
    String? fileId, String? folderId, String? description
  }) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return;
    await _db.from('activity_log').insert({
      'user_id': uid,
      'action': action,
      'file_id': fileId,
      'folder_id': folderId,
      'description': description,
    });
  }

  // ── Stats for dashboard ─────────────────────────────────
  Future<Map<String, int>> getStats() async {
    final all = await _db.from('files').select('mime_type, size_bytes')
        .is_('deleted_at', null);
    int images = 0, videos = 0, pdfs = 0, docs = 0, total = 0;
    for (final f in all) {
      final mime = f['mime_type'] as String? ?? '';
      if (mime.startsWith('image/')) images++;
      else if (mime.startsWith('video/')) videos++;
      else if (mime == 'application/pdf') pdfs++;
      else docs++;
      total++;
    }
    return {'images': images, 'videos': videos, 'pdfs': pdfs, 'docs': docs, 'total': total};
  }
}
