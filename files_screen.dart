// lib/screens/files_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../services/file_service.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../widgets/file_card.dart';
import '../widgets/file_list_tile.dart';
import 'media_viewer_screen.dart';

class FilesScreen extends StatefulWidget {
  final String? folderId;
  final String? folderName;
  const FilesScreen({super.key, this.folderId, this.folderName});

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  final _svc = FileService();
  List<CloudFile> _files = [];
  List<CloudFolder> _folders = [];
  bool _loading = true;
  bool _gridView = true;
  bool _uploading = false;
  double _uploadProgress = 0;
  Set<String> _selected = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final files = await _svc.listFiles(folderId: widget.folderId);
      final folders = await _svc.listFolders(parentId: widget.folderId);
      if (mounted) setState(() {
        _files = files;
        _folders = folders;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickAndUpload() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null) return;

    for (final picked in result.files) {
      if (picked.path == null) continue;
      setState(() { _uploading = true; _uploadProgress = 0; });
      try {
        await _svc.uploadFile(
          file: File(picked.path!),
          folderId: widget.folderId,
          onProgress: (sent, total) {
            setState(() => _uploadProgress = sent / total);
          },
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('"${picked.name}" uploaded.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Upload failed: $e'), backgroundColor: AppColors.error),
          );
        }
      }
    }
    setState(() => _uploading = false);
    _load();
  }

  Future<void> _newFolder() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New folder'),
        content: TextField(controller: ctrl, autofocus: true,
            decoration: const InputDecoration(hintText: 'Folder name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    await _svc.createFolder(name, parentId: widget.folderId);
    _load();
  }

  void _openMedia(int index) {
    final mediaFiles = _files.where((f) => f.isImage || f.isVideo).toList();
    final mediaIndex = mediaFiles.indexOf(_files[index]);
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => MediaViewerScreen(files: mediaFiles, initialIndex: mediaIndex),
    ));
  }

  Future<void> _deleteSelected() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Move ${_selected.length} item(s) to trash?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Move to trash')),
        ],
      ),
    );
    if (confirm != true) return;
    for (final id in _selected) { await _svc.moveToTrash(id); }
    setState(() => _selected.clear());
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final isRoot = widget.folderId == null;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        title: Text(widget.folderName ?? 'Files'),
        leading: isRoot ? null : IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          if (_selected.isNotEmpty) ...[
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _deleteSelected),
            IconButton(icon: const Icon(Icons.close),
                onPressed: () => setState(() => _selected.clear())),
          ] else ...[
            IconButton(
              icon: Icon(_gridView ? Icons.list : Icons.grid_view),
              onPressed: () => setState(() => _gridView = !_gridView),
            ),
            IconButton(
              icon: const Icon(Icons.delete_sweep_outlined),
              tooltip: 'Trash',
              onPressed: () => context.push('/trash'),
            ),
          ],
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: 'new_folder',
            mini: true,
            backgroundColor: Colors.white,
            foregroundColor: AppColors.primary,
            onPressed: _newFolder,
            child: const Icon(Icons.create_new_folder_outlined),
          ),
          const SizedBox(height: 8),
          FloatingActionButton(
            heroTag: 'upload',
            backgroundColor: AppColors.primary,
            onPressed: _uploading ? null : _pickAndUpload,
            child: _uploading
                ? CircularProgressIndicator(value: _uploadProgress, color: Colors.white, strokeWidth: 2)
                : const Icon(Icons.upload_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.primary,
              child: CustomScrollView(
                slivers: [
                  if (_folders.isNotEmpty) ...[
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Text('FOLDERS',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12,
                                color: AppColors.onSurfaceSecondary, letterSpacing: 1)),
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverGrid.count(
                        crossAxisCount: 2,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 3,
                        children: _folders.map((f) => GestureDetector(
                          onTap: () => context.push(
                            '/files?folderId=${f.id}&folderName=${Uri.encodeComponent(f.name)}',
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSecondary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 12),
                                const Icon(Icons.folder, color: AppColors.primary, size: 22),
                                const SizedBox(width: 8),
                                Expanded(child: Text(f.name, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w500))),
                              ],
                            ),
                          ),
                        )).toList(),
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text('FILES',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12,
                              color: AppColors.onSurfaceSecondary, letterSpacing: 1)),
                    ),
                  ),
                  if (_files.isEmpty)
                    const SliverFillRemaining(
                      child: Center(
                        child: Text('No files yet. Tap ↑ to upload.',
                            style: TextStyle(color: AppColors.onSurfaceSecondary)),
                      ),
                    )
                  else if (_gridView)
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverGrid.count(
                        crossAxisCount: 2,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 0.9,
                        children: _files.asMap().entries.map((e) => FileCard(
                          file: e.value,
                          selected: _selected.contains(e.value.id),
                          onTap: () {
                            if (_selected.isNotEmpty) {
                              _toggleSelect(e.value.id);
                            } else if (e.value.isImage || e.value.isVideo) {
                              _openMedia(e.key);
                            }
                          },
                          onLongPress: () => _toggleSelect(e.value.id),
                        )).toList(),
                      ),
                    )
                  else
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) => FileListTile(
                          file: _files[i],
                          selected: _selected.contains(_files[i].id),
                          onTap: () {
                            if (_selected.isNotEmpty) {
                              _toggleSelect(_files[i].id);
                            } else if (_files[i].isImage || _files[i].isVideo) {
                              _openMedia(i);
                            }
                          },
                          onLongPress: () => _toggleSelect(_files[i].id),
                        ),
                        childCount: _files.length,
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 100)),
                ],
              ),
            ),
    );
  }

  void _toggleSelect(String id) {
    setState(() {
      _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
    });
  }
}
