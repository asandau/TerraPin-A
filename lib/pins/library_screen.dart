import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';
import 'package:terrapin/pins/takeout.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.library,
    required this.directory,
  });

  final Library library;
  final PinDirectory directory;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  var _busy = false;
  String? _error;

  List<PinList> get _lists =>
      widget.library.lists.where((list) => list.archivedAt == null).toList();

  Future<void> _createList() async {
    final created = await showDialog<NewList>(
      context: context,
      builder: (context) => _ListEditorDialog(lists: _lists),
    );
    if (created == null) return;
    await _run(() => widget.directory.createList(created));
  }

  Future<void> _renameList(PinList list) async {
    final edited = await showDialog<NewList>(
      context: context,
      builder: (context) => _ListEditorDialog(lists: _lists, current: list),
    );
    if (edited == null) return;
    await _run(
      () => widget.directory.updateList(
        id: list.id,
        name: edited.name,
        icon: edited.icon,
      ),
    );
  }

  Future<void> _deleteList(PinList list) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this list?'),
        content: Text(
          list.isSublist
              ? 'Places on ${list.name} stay saved. They leave this list.'
              : 'Places stay saved. Sublists of ${list.name} are removed too.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() => widget.directory.deleteList(list.id));
  }

  Future<void> _renameTag(PinTag tag) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        final controller = TextEditingController(text: tag.name);
        return AlertDialog(
          title: const Text('Rename tag'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Rename'),
            ),
          ],
        );
      },
    );
    if (name == null || name.isEmpty || name == tag.name) return;
    await _run(() => widget.directory.renameTag(id: tag.id, name: name));
  }

  Future<void> _import() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (picked.isEmpty) return;
    final bytes = await picked.first.readAsBytes();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final rows = await enrichTakeoutRows(readTakeoutZip(bytes));
      if (rows.isEmpty) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _error = 'That zip has no saved places.';
        });
        return;
      }
      final result = await widget.directory.importTakeout(rows);
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${result.imported}. Kept ${result.kept} already saved.',
          ),
        ),
      );
      if (mounted) Navigator.pop(context);
    } on PinDirectoryException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not read that Takeout zip.';
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } on PinDirectoryException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not update that.';
      });
    }
  }

  void _showPlaces(String title, List<Pin> pins) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: pins.isEmpty
              ? const Center(child: Text('No places here yet.'))
              : ListView(
                  children: [
                    for (final pin in pins)
                      ListTile(
                        title: Text(pin.displayName),
                        subtitle: pin.needsLocation
                            ? const Text('Needs a location')
                            : Text(pin.address ?? ''),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  List<Pin> _pinsForList(PinList list) {
    final ids = <String>{list.id};
    if (!list.isSublist) {
      for (final sub in _lists) {
        if (sub.parentId == list.id) ids.add(sub.id);
      }
    }
    return [
      for (final pin in widget.library.pins)
        if (!pin.isArchived && pin.lists.any((item) => ids.contains(item.id)))
          pin,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final parents = _lists.where((list) => !list.isSublist).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final tags = [...widget.library.tags]
      ..sort((a, b) => a.name.compareTo(b.name));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lists and tags'),
        actions: [
          IconButton(
            key: const Key('import-takeout'),
            tooltip: 'Import Google Takeout',
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.file_upload_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('new-library-list'),
        onPressed: _busy ? null : _createList,
        icon: const Icon(Icons.add),
        label: const Text('New list'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          Text('Lists', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (parents.isEmpty)
            const Text('No lists yet.')
          else
            for (final list in parents) ...[
              _listTile(list),
              for (final sub in _lists.where((item) => item.parentId == list.id))
                Padding(
                  padding: const EdgeInsets.only(left: 24),
                  child: _listTile(sub),
                ),
            ],
          const SizedBox(height: 24),
          Text('Tags', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (tags.isEmpty)
            const Text('Tags you add on a place show up here.')
          else
            for (final tag in tags)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tag.name),
                subtitle: Text(
                  '${widget.library.pins.where((pin) => pin.tags.any((item) => item.id == tag.id)).length} places',
                ),
                onTap: () => _showPlaces(
                  tag.name,
                  [
                    for (final pin in widget.library.pins)
                      if (pin.tags.any((item) => item.id == tag.id)) pin,
                  ],
                ),
                trailing: IconButton(
                  tooltip: 'Rename',
                  onPressed: _busy ? null : () => _renameTag(tag),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ),
        ],
      ),
    );
  }

  Widget _listTile(PinList list) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Text(list.icon, style: const TextStyle(fontSize: 22)),
      title: Text(list.name),
      subtitle: Text('${_pinsForList(list).length} places'),
      onTap: () => _showPlaces(list.name, _pinsForList(list)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Rename',
            onPressed: _busy ? null : () => _renameList(list),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete',
            onPressed: _busy ? null : () => _deleteList(list),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}

class _ListEditorDialog extends StatefulWidget {
  const _ListEditorDialog({required this.lists, this.current});

  final List<PinList> lists;
  final PinList? current;

  @override
  State<_ListEditorDialog> createState() => _ListEditorDialogState();
}

class _ListEditorDialogState extends State<_ListEditorDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.current?.name ?? '',
  );
  late final TextEditingController _icon = TextEditingController(
    text: widget.current?.icon ?? '📍',
  );
  late String? _parentId = widget.current?.parentId;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _icon.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    final icon = _icon.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'A list needs a name.');
      return;
    }
    if (icon.runes.length != 1) {
      setState(() => _error = 'Use one emoji.');
      return;
    }
    Navigator.pop(
      context,
      NewList(
        name: name,
        icon: icon,
        parentId: widget.current == null ? _parentId : widget.current!.parentId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parents = widget.lists.where((list) => !list.isSublist);
    final editing = widget.current != null;
    return AlertDialog(
      title: Text(editing ? 'Edit list' : 'New list'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const Key('library-list-name'),
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
            autofocus: true,
          ),
          TextField(
            key: const Key('library-list-emoji'),
            controller: _icon,
            decoration: const InputDecoration(labelText: 'Emoji'),
          ),
          if (!editing && parents.isNotEmpty)
            DropdownButton<String?>(
              isExpanded: true,
              value: _parentId,
              items: [
                const DropdownMenuItem(value: null, child: Text('Top level')),
                for (final list in parents)
                  DropdownMenuItem(
                    value: list.id,
                    child: Text('${list.icon}  ${list.name}'),
                  ),
              ],
              onChanged: (value) => setState(() => _parentId = value),
            ),
          if (_error != null) Text(_error!),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('library-list-save'),
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
