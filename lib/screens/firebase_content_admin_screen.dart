import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/admin_content_service.dart';

String _contentFailure(Object error, String fallback) {
  if (error is AdminContentOperationUnavailable) return error.message;
  if (error is FormatException) return error.message;
  if (error is StateError) return error.message.toString();
  if (error is PlatformException) {
    final message = error.message?.trim();
    if (message != null && message.isNotEmpty)
      return '$message${error.code.isNotEmpty ? ' (${error.code})' : ''}';
  }
  if (error is FirebaseException && error.code.isNotEmpty) {
    final message = error.message?.trim();
    return message == null || message.isEmpty
        ? '$fallback (Firebase: ${error.code})'
        : '$message (Firebase: ${error.code})';
  }
  return fallback;
}

class FirebaseContentAdminScreen extends StatefulWidget {
  FirebaseContentAdminScreen({super.key, AdminContentService? service})
    : service = service ?? AdminContentService();

  final AdminContentService service;

  @override
  State<FirebaseContentAdminScreen> createState() =>
      _FirebaseContentAdminScreenState();
}

class _FirebaseContentAdminScreenState extends State<FirebaseContentAdminScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  List<Map<String, dynamic>> _news = const [];
  List<Map<String, dynamic>> _categories = const [];
  List<Map<String, dynamic>> _tags = const [];
  String _search = '';
  String _categorySearch = '';
  String _statusFilter = 'all';
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTabChange);
    _load();
  }

  void _onTabChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChange);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<List<Map<String, dynamic>>>([
        widget.service.loadNews(),
        widget.service.loadCategories(),
        widget.service.loadTags(),
      ]);
      if (!mounted) return;
      setState(() {
        _news = results[0];
        _categories = results[1];
        _tags = results[2];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _contentFailure(
          error,
          'Unable to load content. Check your connection and try again.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _editNews({
    Map<String, dynamic>? article,
    bool imageOnly = false,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _NewsEditorDialog(
        service: widget.service,
        categories: _categories,
        tags: _tags,
        article: article,
        imageOnly: imageOnly,
      ),
    );
    if (saved == true) await _load();
  }

  // ignore: unused_element
  Future<void> _editCategory([Map<String, dynamic>? category]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) =>
          _CategoryEditorDialog(service: widget.service, category: category),
    );
    if (saved == true) await _load();
  }

  // ignore: unused_element
  Future<void> _editTag([Map<String, dynamic>? tag]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _TagEditorDialog(service: widget.service, tag: tag),
    );
    if (saved == true) await _load();
  }

  Future<void> _deleteNews(Map<String, dynamic> article) async {
    final articleId = article['id']?.toString();
    if (articleId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete news article?'),
        content: Text(
          '“${article['title'] ?? 'Untitled'}” will be removed. '
          'Its cover image will also be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      final cleanupPending = await widget.service.deleteNews(articleId);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cleanupPending
                ? 'Article deleted; image cleanup is incomplete.'
                : 'Article deleted.',
          ),
          action: cleanupPending
              ? SnackBarAction(
                  label: 'Retry cleanup',
                  onPressed: () => _retryImageCleanup(articleId),
                )
              : null,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _contentFailure(error, 'Unable to delete news. Please try again.'),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _retryImageCleanup(String articleId) async {
    try {
      final cleanupPending = await widget.service.deleteNews(articleId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cleanupPending
                ? 'Some images still need cleanup.'
                : 'Article image cleanup completed.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _contentFailure(
              error,
              'Unable to retry image cleanup. Please try again.',
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _previewNews(Map<String, dynamic> article) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(article['title']?.toString() ?? 'Article preview'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  article['summary']?.toString() ?? '',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Text(article['content']?.toString() ?? ''),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCategory(Map<String, dynamic> category) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text(
          'Delete "${category['name'] ?? 'category'}"? Categories used by '
          'articles cannot be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.service.deleteCategory(category['id'].toString());
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Category deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_contentFailure(error, 'Unable to delete category.')),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  List<Map<String, dynamic>> get _visibleNews {
    final term = _search.trim().toLowerCase();
    return _news
        .where((article) {
          if (_statusFilter != 'all' &&
              article['status']?.toString() != _statusFilter) {
            return false;
          }
          if (term.isEmpty) return true;
          return '${article['title']} ${article['slug']} ${article['categoryName']}'
              .toLowerCase()
              .contains(term);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Content management'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'News'),
            Tab(text: 'Categories'),
            Tab(text: 'Tags'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh content',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            color: theme.colorScheme.surfaceContainerHighest,
            child: const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Manage news'),
              subtitle: Text(
                'Create drafts, add gallery covers, and publish directly to '
                'the app feed. Content changes require a verified Super Admin.',
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? _LoadError(message: _error!, onRetry: _load)
                : TabBarView(
                    controller: _tabs,
                    children: [
                      _buildNewsList(theme),
                      _buildCategoryList(theme),
                      _buildTagList(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNewsList(ThemeData theme) {
    final articles = _visibleNews;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (value) => setState(() => _search = value),
                  decoration: const InputDecoration(
                    labelText: 'Search news',
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _statusFilter,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All')),
                    DropdownMenuItem(value: 'draft', child: Text('Draft')),
                    DropdownMenuItem(
                      value: 'published',
                      child: Text('Published'),
                    ),
                    DropdownMenuItem(
                      value: 'under_review',
                      child: Text('Review'),
                    ),
                    DropdownMenuItem(
                      value: 'archived',
                      child: Text('Archived'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _statusFilter = value);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _editNews,
              icon: const Icon(Icons.add),
              label: const Text('Create news'),
            ),
          ),
        ),
        Expanded(
          child: articles.isEmpty
              ? const Center(child: Text('No matching news articles.'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: articles.length,
                    itemBuilder: (context, index) {
                      final article = articles[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        child: ListTile(
                          title: Text(
                            article['title']?.toString() ?? 'Untitled',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${article['categoryName'] ?? 'Uncategorized'} · '
                            '${article['status'] ?? 'draft'}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Preview article',
                                onPressed: () => _previewNews(article),
                                icon: const Icon(Icons.visibility_outlined),
                              ),
                              IconButton(
                                tooltip: 'Manage article image',
                                onPressed: () => _editNews(
                                  article: article,
                                  imageOnly: true,
                                ),
                                icon: const Icon(Icons.image_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete article',
                                onPressed: () => _deleteNews(article),
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                          onTap: () => _editNews(article: article),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildCategoryList(ThemeData theme) {
    final term = _categorySearch.trim().toLowerCase();
    final visibleCategories = _categories
        .where(
          (category) =>
              term.isEmpty ||
              category['name'].toString().toLowerCase().contains(term),
        )
        .toList(growable: false);
    return RefreshIndicator(
      onRefresh: _load,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (value) =>
                        setState(() => _categorySearch = value),
                    decoration: const InputDecoration(
                      labelText: 'Search categories',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => _editCategory(),
                  icon: const Icon(Icons.add),
                  label: const Text('Create'),
                ),
              ],
            ),
          ),
          Expanded(
            child: visibleCategories.isEmpty
                ? const Center(child: Text('No categories yet.'))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 96),
                    itemCount: visibleCategories.length,
                    itemBuilder: (context, index) {
                      final category = visibleCategories[index];
                      final active = category['isActive'] == true;
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        child: ListTile(
                          title: Text(
                            category['name']?.toString() ?? 'Unnamed category',
                          ),
                          subtitle: Text(
                            '${category['slug'] ?? ''} · '
                            '${active ? 'Active' : 'Inactive'} · '
                            '${category['article_count'] ?? 0} articles',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: active,
                                onChanged: (value) =>
                                    _saveCategoryActive(category, value),
                              ),
                              IconButton(
                                tooltip: 'Edit category',
                                onPressed: () => _editCategory(category),
                                icon: const Icon(Icons.edit_outlined),
                              ),
                              IconButton(
                                tooltip: 'Delete category',
                                onPressed: () => _deleteCategory(category),
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagList() {
    if (_tags.isEmpty) {
      return const Center(child: Text('No tags yet.'));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: _tags.length,
        itemBuilder: (context, index) {
          final tag = _tags[index];
          return Card(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: ListTile(
              title: Text(tag['name']?.toString() ?? 'Unnamed tag'),
              subtitle: Text(tag['slug']?.toString() ?? ''),
              trailing: null,
              onTap: null,
            ),
          );
        },
      ),
    );
  }

  // ignore: unused_element
  Future<void> _saveCategoryActive(
    Map<String, dynamic> category,
    bool isActive,
  ) async {
    try {
      await widget.service.saveCategory({
        'id': category['id'],
        'name': category['name'],
        'slug': category['slug'],
        'order': category['order'] is int ? category['order'] : 0,
        'isActive': isActive,
      });
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _contentFailure(
              error,
              'Unable to update category. Please try again.',
            ),
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class _NewsEditorDialog extends StatefulWidget {
  const _NewsEditorDialog({
    required this.service,
    required this.categories,
    required this.tags,
    this.imageOnly = false,
    this.article,
  });

  final AdminContentService service;
  final List<Map<String, dynamic>> categories;
  final List<Map<String, dynamic>> tags;
  final bool imageOnly;
  final Map<String, dynamic>? article;

  @override
  State<_NewsEditorDialog> createState() => _NewsEditorDialogState();
}

class _NewsEditorDialogState extends State<_NewsEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _title = TextEditingController(
    text: widget.article?['title']?.toString() ?? '',
  );
  late final _slug = TextEditingController(
    text: widget.article?['slug']?.toString() ?? '',
  );
  late final _summary = TextEditingController(
    text: widget.article?['summary']?.toString() ?? '',
  );
  late final _content = TextEditingController(
    text: widget.article?['content']?.toString() ?? '',
  );
  late final _authorName = TextEditingController(
    text: widget.article?['authorName']?.toString() ?? '',
  );
  late final _publisherName = TextEditingController(
    text:
        widget.article?['publisherName']?.toString() ??
        widget.article?['publisher']?.toString() ??
        '',
  );
  late int? _categoryId = _intValue(widget.article?['categoryId']);
  late final Set<int> _selectedTagIds =
      (widget.article?['tagIds'] as List? ?? const [])
          .map(_intValue)
          .whereType<int>()
          .toSet();
  Uint8List? _imageBytes;
  Uint8List? _existingImageBytes;
  String? _imageError;
  String? _existingImageUrl;
  bool _removeImage = false;
  bool _slugManuallyEdited = false;
  bool _saving = false;
  bool _processingImage = false;
  String? _persistedArticleId;
  double? _uploadProgress;

  @override
  void initState() {
    super.initState();
    _existingImageUrl =
        widget.article?['imageUrl']?.toString() ??
        widget.article?['image_url']?.toString() ??
        widget.article?['cover_image']?.toString();
    _title.addListener(_updateSlug);
    if (widget.article?['imageContentType'] != null) {
      _loadImagePreview();
    }
  }

  @override
  void dispose() {
    _title.removeListener(_updateSlug);
    _title.dispose();
    _slug.dispose();
    _summary.dispose();
    _content.dispose();
    _authorName.dispose();
    _publisherName.dispose();
    super.dispose();
  }

  void _updateSlug() {
    if (_slugManuallyEdited) return;
    _slug.value = TextEditingValue(
      text: _title.text
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-+|-+$'), ''),
      selection: TextSelection.collapsed(
        offset: _title.text
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
            .replaceAll(RegExp(r'^-+|-+$'), '')
            .length,
      ),
    );
  }

  Future<void> _loadImagePreview() async {
    final articleId = widget.article?['id']?.toString();
    if (articleId == null) return;
    try {
      final bytes = await widget.service.loadCoverImage(articleId);
      if (mounted) {
        setState(() {
          if (bytes == null) {
            _imageError = 'The saved article image could not be found.';
          } else {
            _existingImageBytes = bytes;
            _existingImageUrl = null;
          }
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _imageError = _contentFailure(
            error,
            'Unable to load the current image.',
          ),
        );
      }
    }
  }

  Future<void> _pickImage() async {
    setState(() => _imageError = null);
    try {
      final selected = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: AdminContentService.maxCoverImageDimension.toDouble(),
        maxHeight: AdminContentService.maxCoverImageDimension.toDouble(),
        imageQuality: 85,
        requestFullMetadata: false,
      );
      if (selected == null) return;
      final source = await selected.readAsBytes();
      if (source.length > 30 * 1024 * 1024) {
        throw const FormatException('Choose an image smaller than 30 MB.');
      }
      final compressed = await AdminContentService.prepareImageBytes(source);
      if (!mounted) return;
      setState(() {
        _imageBytes = compressed;
        _removeImage = false;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _imageError = _contentFailure(
            error,
            'Unable to select the image. Please try again.',
          ),
        );
      }
    }
  }

  Future<void> _save(String status) async {
    if (widget.imageOnly) {
      await _saveImage();
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_categoryId == null) {
      setState(() => _imageError = 'Choose an active category.');
      return;
    }
    setState(() {
      _saving = true;
      _imageError = null;
      _uploadProgress = null;
      _processingImage = false;
    });
    try {
      final existingId =
          widget.article?['id']?.toString() ?? _persistedArticleId;
      final data = <String, dynamic>{
        if (existingId != null) 'id': existingId,
        'title': _title.text.trim(),
        'slug': _slug.text.trim(),
        'summary': _summary.text.trim(),
        'content': _content.text.trim(),
        'status': status,
        'categoryId': _categoryId,
        'tagIds': _selectedTagIds.toList()..sort(),
        'authorName': _authorName.text.trim(),
        'publisherName': _publisherName.text.trim(),
      };
      final articleId = await widget.service.saveNews(
        data,
        coverImageBytes: _imageBytes,
        removeCoverImage: _removeImage && existingId != null,
      );
      _persistedArticleId = articleId;
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _imageError = _contentFailure(
            error,
            'Unable to save news. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _processingImage = false;
        });
      }
    }
  }

  Future<void> _saveImage() async {
    final articleId = widget.article?['id']?.toString();
    if (articleId == null) {
      setState(() => _imageError = 'The article ID is unavailable.');
      return;
    }
    if (_imageBytes == null && !_removeImage) {
      Navigator.of(context).pop(false);
      return;
    }
    if (_removeImage) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Remove article image?'),
          content: const Text(
            'The image and any legacy image URL will be removed.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() {
      _saving = true;
      _imageError = null;
    });
    try {
      final bytes = _imageBytes;
      if (bytes != null) {
        await widget.service.saveCoverImage(articleId: articleId, bytes: bytes);
      } else {
        await widget.service.deleteCoverImage(articleId);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _imageError = _contentFailure(
            error,
            'Unable to save the image. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableCategories = widget.categories
        .where((category) => category['isActive'] == true)
        .map(
          (category) => MapEntry(
            _intValue(category['id']),
            category['name']?.toString() ?? '',
          ),
        )
        .where((entry) => entry.key != null)
        .toList();
    if (_categoryId == null && availableCategories.isNotEmpty) {
      _categoryId = availableCategories.first.key;
    }
    final imagePreview = _removeImage
        ? null
        : _imageBytes != null
        ? Image.memory(
            _imageBytes!,
            height: 170,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox(
              height: 90,
              child: Center(child: Text('Image preview unavailable')),
            ),
          )
        : _existingImageBytes != null
        ? Image.memory(
            _existingImageBytes!,
            height: 170,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox(
              height: 90,
              child: Center(child: Text('Current image unavailable')),
            ),
          )
        : _existingImageUrl != null && _existingImageUrl!.isNotEmpty
        ? Image.network(
            _existingImageUrl!,
            height: 170,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const SizedBox(
              height: 90,
              child: Center(child: Text('Current image unavailable')),
            ),
          )
        : null;

    return AlertDialog(
      title: Text(
        widget.imageOnly
            ? 'Manage article image'
            : widget.article == null
            ? 'Create news'
            : 'Edit news',
      ),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!widget.imageOnly) ...[
                  TextFormField(
                    controller: _title,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Required'
                        : null,
                  ),
                  TextFormField(
                    controller: _slug,
                    decoration: const InputDecoration(labelText: 'Slug'),
                    onChanged: (_) => _slugManuallyEdited = true,
                    validator: (value) =>
                        value == null ||
                            !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')
                                .hasMatch(value.trim())
                        ? 'Enter a valid lowercase slug'
                        : null,
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: _categoryId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: availableCategories
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        )
                        .toList(),
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _categoryId = value),
                    validator: (value) =>
                        value == null ? 'Choose an active category' : null,
                  ),
                  TextFormField(
                    controller: _summary,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Summary'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Required'
                        : null,
                  ),
                  TextFormField(
                    controller: _content,
                    minLines: 5,
                    maxLines: 12,
                    decoration: const InputDecoration(labelText: 'Content'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Required'
                        : null,
                  ),
                  TextFormField(
                    controller: _authorName,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Author name (optional)',
                    ),
                  ),
                  TextFormField(
                    controller: _publisherName,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Publisher/source (optional)',
                    ),
                  ),
                  if (widget.tags.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Tags',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    Wrap(
                      children: widget.tags.map((tag) {
                        final id = _intValue(tag['id']);
                        if (id == null) return const SizedBox.shrink();
                        return FilterChip(
                          label: Text(tag['name']?.toString() ?? ''),
                          selected: _selectedTagIds.contains(id),
                          onSelected: _saving
                              ? null
                              : (selected) => setState(() {
                                  if (selected) {
                                    _selectedTagIds.add(id);
                                  } else {
                                    _selectedTagIds.remove(id);
                                  }
                                }),
                        );
                      }).toList(),
                    ),
                  ],
                ],
                if (imagePreview != null) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: imagePreview,
                  ),
                ],
                if (_uploadProgress != null) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: _uploadProgress),
                  Text('${(_uploadProgress! * 100).round()}% uploaded'),
                ],
                if (_processingImage) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(),
                  const Text('Optimizing image...'),
                ],
                if (_imageError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _imageError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: _saving ? null : _pickImage,
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Choose image'),
                    ),
                    if (imagePreview != null)
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                _imageBytes = null;
                                _removeImage = true;
                              }),
                        child: const Text('Remove image'),
                      ),
                    if (_removeImage)
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() => _removeImage = false),
                        child: const Text('Keep existing image'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (widget.imageOnly)
          FilledButton(
            onPressed: _saving ? null : () => _save('draft'),
            child: _saving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save image'),
          )
        else ...[
          OutlinedButton(
            onPressed: _saving ? null : () => _save('draft'),
            child: const Text('Save Draft'),
          ),
          if (widget.article?['status'] == 'published')
            OutlinedButton(
              onPressed: _saving ? null : () => _save('draft'),
              child: const Text('Unpublish'),
            ),
          FilledButton.icon(
            onPressed: _saving ? null : () => _save('published'),
            icon: const Icon(Icons.publish),
            label: const Text('Publish'),
          ),
        ],
      ],
    );
  }
}

class _CategoryEditorDialog extends StatefulWidget {
  const _CategoryEditorDialog({required this.service, this.category});

  final AdminContentService service;
  final Map<String, dynamic>? category;

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _TagEditorDialog extends StatefulWidget {
  const _TagEditorDialog({required this.service, this.tag});

  final AdminContentService service;
  final Map<String, dynamic>? tag;

  @override
  State<_TagEditorDialog> createState() => _TagEditorDialogState();
}

class _TagEditorDialogState extends State<_TagEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.tag?['name']?.toString() ?? '',
  );
  late final _slug = TextEditingController(
    text: widget.tag?['slug']?.toString() ?? '',
  );
  bool _saving = false;
  bool _slugManuallyEdited = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.addListener(_updateSlug);
  }

  @override
  void dispose() {
    _name.removeListener(_updateSlug);
    _name.dispose();
    _slug.dispose();
    super.dispose();
  }

  void _updateSlug() {
    if (_slugManuallyEdited) return;
    _slug.text = _name.text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.saveTag({
        if (widget.tag?['id'] != null) 'id': widget.tag!['id'],
        'name': _name.text.trim(),
        'slug': _slug.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _contentFailure(
            error,
            'Unable to save the tag. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.tag == null ? 'Create tag' : 'Edit tag'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Name'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'Required' : null,
            ),
            TextFormField(
              controller: _slug,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Slug'),
              onChanged: (_) => _slugManuallyEdited = true,
              validator: (value) =>
                  value == null ||
                      !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')
                          .hasMatch(value.trim())
                  ? 'Enter a valid lowercase slug'
                  : null,
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.category?['name']?.toString() ?? '',
  );
  late final _slug = TextEditingController(
    text: widget.category?['slug']?.toString() ?? '',
  );
  late final _order = TextEditingController(
    text: (widget.category?['order'] ?? 0).toString(),
  );
  late bool _isActive = widget.category?['isActive'] != false;
  bool _saving = false;
  bool _slugManuallyEdited = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name.addListener(_updateSlug);
  }

  @override
  void dispose() {
    _name.removeListener(_updateSlug);
    _name.dispose();
    _slug.dispose();
    _order.dispose();
    super.dispose();
  }

  void _updateSlug() {
    if (_slugManuallyEdited) return;
    _slug.text = _name.text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.saveCategory({
        if (widget.category?['id'] != null) 'id': widget.category!['id'],
        'name': _name.text.trim(),
        'slug': _slug.text.trim(),
        'order': int.parse(_order.text.trim()),
        'isActive': _isActive,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = _contentFailure(
            error,
            'Unable to save the category. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.category == null ? 'Create category' : 'Edit category',
      ),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'Required' : null,
              ),
              TextFormField(
                controller: _slug,
                decoration: const InputDecoration(labelText: 'Slug'),
                onChanged: (_) => _slugManuallyEdited = true,
                validator: (value) =>
                    value == null ||
                        !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$')
                            .hasMatch(value.trim())
                    ? 'Enter a valid lowercase slug'
                    : null,
              ),
              TextFormField(
                controller: _order,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Display order'),
                validator: (value) =>
                    int.tryParse(value ?? '') == null || int.parse(value!) < 0
                    ? 'Enter a non-negative whole number'
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                value: _isActive,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _isActive = value),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

int? _intValue(Object? value) {
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '');
}
