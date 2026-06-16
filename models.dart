// lib/models/models.dart

class CloudFile {
  final String id;
  final String name;
  final String? folderId;
  final String storageProviderId;
  final String objectKey;
  final int sizeBytes;
  final String mimeType;
  final String? thumbnailUrl;
  final int? durationSeconds;
  final String uploadedBy;
  final DateTime createdAt;
  final DateTime? deletedAt;

  CloudFile({
    required this.id,
    required this.name,
    this.folderId,
    required this.storageProviderId,
    required this.objectKey,
    required this.sizeBytes,
    required this.mimeType,
    this.thumbnailUrl,
    this.durationSeconds,
    required this.uploadedBy,
    required this.createdAt,
    this.deletedAt,
  });

  factory CloudFile.fromJson(Map<String, dynamic> j) => CloudFile(
        id: j['id'],
        name: j['name'],
        folderId: j['folder_id'],
        storageProviderId: j['storage_provider_id'],
        objectKey: j['object_key'],
        sizeBytes: j['size_bytes'] ?? 0,
        mimeType: j['mime_type'] ?? 'application/octet-stream',
        thumbnailUrl: j['thumbnail_url'],
        durationSeconds: j['duration_seconds'],
        uploadedBy: j['uploaded_by'] ?? '',
        createdAt: DateTime.parse(j['created_at']),
        deletedAt: j['deleted_at'] != null ? DateTime.parse(j['deleted_at']) : null,
      );

  bool get isImage => mimeType.startsWith('image/');
  bool get isVideo => mimeType.startsWith('video/');
  bool get isAudio => mimeType.startsWith('audio/');
  bool get isPdf => mimeType == 'application/pdf';
  bool get isInTrash => deletedAt != null;

  String get fileKind {
    if (isImage) return 'image';
    if (isVideo) return 'video';
    if (isAudio) return 'audio';
    if (isPdf) return 'pdf';
    return 'file';
  }
}

class CloudFolder {
  final String id;
  final String name;
  final String? parentId;
  final String createdBy;
  final DateTime createdAt;

  CloudFolder({
    required this.id,
    required this.name,
    this.parentId,
    required this.createdBy,
    required this.createdAt,
  });

  factory CloudFolder.fromJson(Map<String, dynamic> j) => CloudFolder(
        id: j['id'],
        name: j['name'],
        parentId: j['parent_id'],
        createdBy: j['created_by'] ?? '',
        createdAt: DateTime.parse(j['created_at']),
      );
}

class StorageProvider {
  final String id;
  final String providerType; // 'mega' | 'google_drive'
  final String label;
  final String status; // 'connected' | 'disconnected' | 'reauth_required'
  final int totalBytes;
  final int usedBytes;
  final String? accountEmail;

  StorageProvider({
    required this.id,
    required this.providerType,
    required this.label,
    required this.status,
    required this.totalBytes,
    required this.usedBytes,
    this.accountEmail,
  });

  factory StorageProvider.fromJson(Map<String, dynamic> j) => StorageProvider(
        id: j['id'],
        providerType: j['provider_type'],
        label: j['label'],
        status: j['status'] ?? 'connected',
        totalBytes: j['total_bytes'] ?? 0,
        usedBytes: j['used_bytes'] ?? 0,
        accountEmail: j['mega_email'] ?? j['google_account_email'],
      );

  double get usageFraction =>
      totalBytes == 0 ? 0 : (usedBytes / totalBytes).clamp(0.0, 1.0);

  bool get isMega => providerType == 'mega';
  bool get isGoogle => providerType == 'google_drive';
  bool get needsReauth => status == 'reauth_required';
}

class AppUser {
  final String id;
  final String email;
  final String displayName;
  final DateTime createdAt;

  AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    required this.createdAt,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'],
        email: j['email'] ?? '',
        displayName: j['display_name'] ?? j['email']?.split('@')[0] ?? 'User',
        createdAt: DateTime.parse(j['created_at']),
      );
}
