import 'dart:io';

import 'package:flutter/material.dart';

import '../models/view_settings.dart';
import '../services/capture_store.dart';
import '../services/desktop.dart';
import 'theme.dart';

class CapturesDialog extends StatefulWidget {
  const CapturesDialog({
    super.key,
    required this.store,
    required this.settings,
    required this.onLimit,
  });
  final CaptureStore store;
  final ViewSettings settings;
  final Future<void> Function(int) onLimit;
  @override
  State<CapturesDialog> createState() => _CapturesDialogState();
}

class _CapturesDialogState extends State<CapturesDialog> {
  List<File>? _files;
  int _usage = 0;
  late int _limit = widget.settings.captureLimitMb;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final files = await widget.store.files();
      final usage = await widget.store.usage();
      if (mounted) {
        setState(() {
          _files = files;
          _usage = usage;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Local capture storage could not be opened.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Local captures'),
    scrollable: true,
    content: SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Snapshots and clips stay on this device. Recording stops at the storage limit; existing files are kept.',
            style: TextStyle(color: muted, fontSize: 13),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${(_usage / 1024 / 1024).toStringAsFixed(1)} MB used',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              DropdownButton<int>(
                value: _limit,
                items: [
                  for (final mb in {
                    100,
                    512,
                    1024,
                    5120,
                    10240,
                    _limit,
                  }.toList()..sort())
                    DropdownMenuItem(
                      value: mb,
                      child: Text(
                        mb < 1024 ? '$mb MB limit' : '${mb ~/ 1024} GB limit',
                      ),
                    ),
                ],
                onChanged: (value) async {
                  if (value == null) return;
                  try {
                    await widget.onLimit(value);
                    if (mounted) setState(() => _limit = value);
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => _error = 'Could not save the capture limit.',
                      );
                    }
                  }
                },
              ),
            ],
          ),
          const Divider(),
          if (_error != null)
            Text(_error!)
          else if (_files == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            )
          else if (_files!.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No captures yet. Use a camera’s menu to save a snapshot or start recording.',
              ),
            )
          else
            SizedBox(
              height: 180,
              child: ListView(
                children: [
                  for (final file in _files!.take(30))
                    ListTile(
                      dense: true,
                      trailing: Desktop.mobile
                          ? const Icon(Icons.ios_share, size: 20)
                          : null,
                      onTap: Desktop.mobile
                          ? () async {
                              try {
                                await Desktop.shareCapture(file.path);
                              } catch (_) {
                                if (mounted) {
                                  setState(
                                    () => _error = 'No export app is available for this capture.',
                                  );
                                }
                              }
                            }
                          : null,
                      leading: Icon(
                        file.path.endsWith('.png')
                            ? Icons.image_outlined
                            : Icons.movie_outlined,
                        size: 18,
                      ),
                      title: Text(
                        file.uri.pathSegments.last,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: _load, child: const Text('Refresh')),
      if (!Desktop.mobile)
        TextButton(
          onPressed: () async {
            try {
              await Desktop.showCaptures();
            } catch (_) {
              if (mounted) {
                setState(() => _error = 'Could not open the folder.');
              }
            }
          },
          child: const Text('Show in Finder'),
        ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    ],
  );
}
