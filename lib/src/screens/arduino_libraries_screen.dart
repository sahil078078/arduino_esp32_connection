import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../commons/btn/custom_back_btn.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/btn/custom_icon_btn.dart';
import '../services/arduino_library_store.dart';
import '../theme/app_colors.dart';
import '../widgets/workbench_dialog.dart';

class ArduinoLibrariesScreen extends StatefulWidget {
  final ArduinoLibraryStore store;
  final VoidCallback onChanged;
  final bool Function(String header) onInclude;

  const ArduinoLibrariesScreen({
    super.key,
    required this.store,
    required this.onChanged,
    required this.onInclude,
  });

  @override
  State<ArduinoLibrariesScreen> createState() => _ArduinoLibrariesScreenState();
}

class _ArduinoLibrariesScreenState extends State<ArduinoLibrariesScreen> {
  List<ArduinoInstalledLibrary> _libraries = const [];
  String? _message;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_run(() async {}));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
      _failed = false;
    });
    try {
      await action();
      final libraries = await widget.store.installed();
      if (mounted) setState(() => _libraries = libraries);
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = '$error';
          _failed = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importArchive() => _run(() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Arduino library ZIP',
          extensions: ['zip'],
          mimeTypes: ['application/zip', 'application/x-zip-compressed'],
          uniformTypeIdentifiers: ['public.zip-archive'],
        ),
      ],
    );
    if (!mounted || file == null) return;
    if (await file.length() > ArduinoLibraryStore.zipSizeLimit) {
      throw const ArduinoWorkbenchException('Choose a ZIP file up to 16 MB.');
    }
    final installed = await widget.store.importZip(
      file.name,
      await file.readAsBytes(),
    );
    widget.onChanged();
    if (mounted) {
      setState(
        () => _message =
            '${installed.name} installed. Choose a header to add it to your sketch.',
      );
    }
  });

  Future<void> _removeArchive(String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => WorkbenchDialog(
        title: 'Remove library?',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(name),
            const SizedBox(height: 12),
            CustomBtn(
              text: 'Remove ZIP',
              onTap: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    await _run(() async {
      await widget.store.remove(name);
      widget.onChanged();
      if (mounted) setState(() => _message = 'Removed $name.');
    });
  }

  Widget _libraryTile(ArduinoInstalledLibrary library) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    child: ExpansionTile(
      leading: Icon(
        library.problem == null
            ? Icons.check_circle_outline_rounded
            : Icons.warning_amber_rounded,
        color: library.problem == null
            ? AppColors.of(context).successGreen
            : AppColors.of(context).errorRed,
      ),
      title: Text(library.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        library.problem == null
            ? ['Installed', library.version].nonNulls.join(' · ')
            : 'Needs replacement',
      ),
      childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (library.problem != null)
          Text(
            library.problem!,
            style: TextStyle(color: AppColors.of(context).errorRed),
          )
        else ...[
          if (library.dependencies.isNotEmpty)
            Text('Requires ${library.dependencies.join(', ')}'),
          for (final header in library.headers)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: CustomBtn(
                text: 'Add #include <$header>',
                height: 40,
                onTap: _busy
                    ? null
                    : () {
                        final added = widget.onInclude(header);
                        final message = added
                            ? 'Added #include <$header> to the sketch.'
                            : '<$header> is already included.';
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text(message)));
                      },
                prefix: const Icon(Icons.add_rounded, size: 16),
                bgColor: AppColors.of(context).lightOrange,
                borderColor: AppColors.of(context).lightOrange,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppColors.of(context).primaryText,
                ),
              ),
            ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Tooltip(
            message: 'Remove ${library.name}',
            child: CustomIconBtn(
              svg: const Icon(Icons.delete_outline_rounded),
              onTap: _busy ? null : () => _removeArchive(library.filename),
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        leading: CustomBackBtn(
          onTap: _busy ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Library Manager'),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                CustomBtn(
                  text: 'Import ZIP from Files',
                  height: 44,
                  onTap: _busy ? null : _importArchive,
                  isLoading: _busy,
                ),
                const SizedBox(height: 14),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      _message!,
                      style: TextStyle(
                        color: _failed
                            ? AppColors.of(context).errorRed
                            : AppColors.of(context).successGreen,
                      ),
                    ),
                  ),
                if (_libraries.isEmpty && !_busy)
                  const Text(
                    'Install an Arduino library ZIP up to 16 MB. Installed libraries are available to Verify.',
                  ),
                for (final library in _libraries) _libraryTile(library),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
