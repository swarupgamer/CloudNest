// lib/screens/search_screen.dart
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/file_service.dart';
import '../models/models.dart';
import '../widgets/file_list_tile.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _svc = FileService();
  final _ctrl = TextEditingController();
  List<CloudFile> _results = [];
  bool _searching = false;

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) { setState(() => _results = []); return; }
    setState(() => _searching = true);
    final r = await _svc.search(q);
    if (mounted) setState(() { _results = r; _searching = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Search')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              onChanged: _search,
              decoration: InputDecoration(
                hintText: 'Search files and folders...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _ctrl.text.isNotEmpty
                    ? IconButton(icon: const Icon(Icons.clear),
                        onPressed: () { _ctrl.clear(); setState(() => _results = []); })
                    : null,
              ),
            ),
          ),
          if (_searching)
            const Center(child: CircularProgressIndicator(color: AppColors.primary))
          else if (_results.isEmpty && _ctrl.text.isNotEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('No files found.', style: TextStyle(color: AppColors.onSurfaceSecondary)),
            )
          else
            Expanded(
              child: ListView.builder(
                itemCount: _results.length,
                itemBuilder: (ctx, i) => FileListTile(
                  file: _results[i],
                  onTap: () {},
                ),
              ),
            ),
        ],
      ),
    );
  }
}
