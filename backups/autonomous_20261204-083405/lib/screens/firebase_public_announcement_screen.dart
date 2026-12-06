import 'dart:async';
import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/public_announcements_service.dart';

class FirebasePublicAnnouncementScreen extends StatefulWidget {
  const FirebasePublicAnnouncementScreen({
    super.key,
    this.announcement,
    this.api,
    this.onSessionExpired,
    this.closeOnSuccess = false,
  });

  final AdminAnnouncement? announcement;
  final AdminAnnouncementsApi? api;
  final Future<void> Function()? onSessionExpired;
  final bool closeOnSuccess;

  @override
  State<FirebasePublicAnnouncementScreen> createState() =>
      _FirebasePublicAnnouncementScreenState();
}

class _FirebasePublicAnnouncementScreenState
    extends State<FirebasePublicAnnouncementScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _articleIdController = TextEditingController();
  final _imageUrlController = TextEditingController();
  late final AdminAnnouncementsApi _api = widget.api ?? AdminAnnouncementsApi();
  bool _isPublishing = false;
  late String _status;
  String? _idempotencyKey;

  bool get _isEditing => widget.announcement != null;

  @override
  void initState() {
    super.initState();
    final announcement = widget.announcement;
    _titleController.text = announcement?.title ?? '';
    _bodyController.text = announcement?.body ?? '';
    _articleIdController.text = announcement?.articleId?.toString() ?? '';
    _imageUrlController.text = announcement?.imageUrl ?? '';
    _status = announcement?.status ?? 'published';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _articleIdController.dispose();
    _imageUrlController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final articleText = _articleIdController.text.trim();
    final articleId = articleText.isEmpty ? null : int.parse(articleText);
    final requestKey = _idempotencyKey ??= _newIdempotencyKey();
    setState(() => _isPublishing = true);
    try {
      if (_isEditing) {
        await _api.updateAnnouncement(
          id: widget.announcement!.id,
          title: _titleController.text,
          body: _bodyController.text,
          articleId: articleId,
          imageUrl: _imageUrlController.text,
          status: _status,
        );
      } else {
        await _api.createAnnouncement(
          title: _titleController.text,
          body: _bodyController.text,
          articleId: articleId,
          imageUrl: _imageUrlController.text,
          status: _status,
          idempotencyKey: requestKey,
        );
      }
      if (!mounted) return;
      if (widget.closeOnSuccess) {
        Navigator.of(context).pop(true);
        return;
      }
      _titleController.clear();
      _bodyController.clear();
      _articleIdController.clear();
      _imageUrlController.clear();
      _idempotencyKey = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing ? 'Announcement updated.' : 'Announcement published.',
          ),
        ),
      );
    } on FormatException catch (error) {
      _idempotencyKey = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } on AnnouncementApiException catch (error) {
      if (error.statusCode < 500) _idempotencyKey = null;
      if (error.statusCode == 401) {
        await widget.onSessionExpired?.call();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } on ArgumentError catch (error) {
      _idempotencyKey = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message?.toString() ?? 'Invalid input.')),
      );
    } on TimeoutException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'The request timed out. Retry the same announcement safely.',
          ),
        ),
      );
    } on FirebaseAuthException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Your Firebase admin session could not be verified. Sign in again.',
          ),
        ),
      );
    } on http.ClientException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('The announcement service could not be reached.'),
        ),
      );
    } on StateError catch (error) {
      _idempotencyKey = null;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  String _newIdempotencyKey() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit announcement' : 'Publish announcement'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'This announcement will be visible to everyone in VEN APP.',
            ),
            const SizedBox(height: 20),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  TextFormField(
                    controller: _titleController,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final title = value?.trim() ?? '';
                      if (title.isEmpty) return 'Enter a title.';
                      if (title.length > 120) return 'Title is too long.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _bodyController,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      labelText: 'Message',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      final body = value?.trim() ?? '';
                      if (body.isEmpty) return 'Enter a message.';
                      if (body.length > 1000) return 'Message is too long.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _articleIdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Article ID (optional)',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final input = value?.trim() ?? '';
                      if (input.isEmpty) return null;
                      final id = int.tryParse(input);
                      if (id == null || id <= 0) {
                        return 'Enter a positive article ID.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _imageUrlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Image URL (optional)',
                      helperText: 'Use an existing HTTPS image URL.',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final input = value?.trim() ?? '';
                      if (input.isEmpty) return null;
                      final uri = Uri.tryParse(input);
                      if (uri == null ||
                          uri.scheme != 'https' ||
                          uri.host.isEmpty ||
                          uri.userInfo.isNotEmpty) {
                        return 'Enter a valid HTTPS image URL.';
                      }
                      return null;
                    },
                  ),
                  if (_isEditing) ...[
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Publication status',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'published',
                          child: Text('Published'),
                        ),
                        DropdownMenuItem(
                          value: 'unpublished',
                          child: Text('Unpublished'),
                        ),
                      ],
                      onChanged: _isPublishing
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _status = value);
                              }
                            },
                    ),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isPublishing ? null : _save,
                      icon: _isPublishing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.publish),
                      label: Text(
                        _isPublishing
                            ? (_isEditing ? 'Saving…' : 'Publishing…')
                            : (_isEditing
                                  ? 'Save changes'
                                  : 'Publish to everyone'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
