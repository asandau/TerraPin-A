import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoAlertDialog,
        CupertinoButton,
        CupertinoDialogAction,
        CupertinoIcons,
        CupertinoTextField,
        showCupertinoDialog;
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/ui/ios_chrome.dart';
import 'package:terrapin/pins/filter_sheet.dart';
import 'package:terrapin/pins/maps_links.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';
import 'package:url_launcher/url_launcher.dart';

class PinEditScreen extends StatefulWidget {
  const PinEditScreen({
    super.key,
    required this.pin,
    required this.library,
    required this.onSave,
  });

  final Pin pin;
  final Library library;
  final Future<void> Function(PinUpdate update) onSave;

  @override
  State<PinEditScreen> createState() => _PinEditScreenState();
}

class _PinEditScreenState extends State<PinEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _notes;
  late final TextEditingController _sourceUrl;
  late final TextEditingController _tagName;
  late String _visitStatus;
  late int? _rating;
  late DateTime? _visitedAt;
  late DateTime? _archivedAt;
  late Set<String> _listIds;
  late Set<String> _tagIds;
  final _newLists = <NewList>[];
  final _newTags = <NewTag>[];
  var _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final pin = widget.pin;
    _name = TextEditingController(text: pin.customName ?? '');
    _notes = TextEditingController(text: pin.notes);
    _sourceUrl = TextEditingController(text: pin.sourceUrl ?? '');
    _tagName = TextEditingController();
    _visitStatus = pin.visitStatus;
    _rating = pin.rating;
    _visitedAt = pin.visitedAt;
    _archivedAt = pin.archivedAt;
    _listIds = {for (final list in pin.lists) list.id};
    _tagIds = {for (final tag in pin.tags) tag.id};
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _sourceUrl.dispose();
    _tagName.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final sourceUrl = _sourceUrl.text.trim();
    if (widget.pin.source == 'share_link' && sourceUrl.isEmpty) {
      setState(() => _error = 'A shared place needs its Google Maps link.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(
        PinUpdate(
          pinId: widget.pin.id,
          tenantId: widget.library.tenantId,
          customName: _name.text,
          notes: _notes.text,
          visitStatus: _visitStatus,
          rating: _rating,
          visitedAt: _visitedAt,
          sourceUrl: sourceUrl,
          archivedAt: _archivedAt,
          listIds: _listIds,
          tagIds: _tagIds,
          newLists: [..._newLists],
          newTags: [..._newTags],
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PinDirectoryException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save this place.';
      });
    }
  }

  Future<void> _pickVisitedDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _visitedAt ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked == null) return;
    setState(() => _visitedAt = picked);
  }

  Future<void> _addList() async {
    final dialog = _NewListDialog(lists: widget.library.lists);
    final created = cupertinoPlatform(context)
        ? await showCupertinoDialog<NewList>(
            context: context,
            builder: (context) => dialog,
          )
        : await showDialog<NewList>(
            context: context,
            builder: (context) => dialog,
          );
    if (created == null) return;
    setState(() => _newLists.add(created));
  }

  void _addTag() {
    final name = _tagName.text.trim();
    if (name.isEmpty) return;
    final existing = widget.library.tags.where(
      (tag) => tag.name.toLowerCase() == name.toLowerCase(),
    );
    setState(() {
      if (existing.isNotEmpty) {
        _tagIds.add(existing.first.id);
      } else if (!_newTags.any(
        (tag) => tag.name.toLowerCase() == name.toLowerCase(),
      )) {
        _newTags.add(NewTag(name));
      }
      _tagName.clear();
    });
  }

  Future<void> _open(Uri? uri) async {
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ios = cupertinoPlatform(context);
    final pin = widget.pin;
    final lists =
        widget.library.lists.where((list) => list.archivedAt == null).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final tags = [...widget.library.tags]
      ..sort((a, b) => a.name.compareTo(b.name));
    final typedLink = _sourceUrl.text.trim();
    final openUri = typedLink.isNotEmpty
        ? Uri.tryParse(typedLink)
        : openInMapsUri(pin);

    return Scaffold(
      appBar: AppBar(title: Text(pin.displayName)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: ios
              ? CupertinoButton.filled(
                  key: const Key('save-pin'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving' : 'Save'),
                )
              : FilledButton(
                  key: const Key('save-pin'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving' : 'Save'),
                ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text(pin.placeName, style: theme.textTheme.titleMedium),
          if (pin.address != null) ...[
            const SizedBox(height: 4),
            Text(pin.address!, style: theme.textTheme.bodyMedium),
          ],
          if (pin.place?.primaryCategory != null) ...[
            const SizedBox(height: 4),
            Text(pin.place!.primaryCategory!, style: theme.textTheme.bodySmall),
          ],
          if (pin.needsLocation) ...[
            const SizedBox(height: 12),
            Text(
              'This place still needs a location, so it stays off the map.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          TextFormField(
            key: const Key('custom-name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Your name for it',
              hintText: 'Leave empty to use the place name',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),
          Text('Your rating', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Row(
            children: [
              for (var star = 1; star <= 5; star++)
                ios
                    ? CupertinoButton(
                        key: Key('star-$star'),
                        padding: EdgeInsets.zero,
                        onPressed: () => setState(() {
                          _rating = _rating == star ? null : star;
                        }),
                        child: Icon(
                          _rating != null && star <= _rating!
                              ? CupertinoIcons.star_fill
                              : CupertinoIcons.star,
                          color: theme.colorScheme.primary,
                        ),
                      )
                    : IconButton(
                        key: Key('star-$star'),
                        tooltip: '$star',
                        onPressed: () => setState(() {
                          _rating = _rating == star ? null : star;
                        }),
                        icon: Icon(
                          _rating != null && star <= _rating!
                              ? Icons.star
                              : Icons.star_border,
                          color: theme.colorScheme.primary,
                        ),
                      ),
            ],
          ),
          const SizedBox(height: 8),
          VisitStatusPicker(
            selected: _visitStatus,
            onChanged: (status) {
              if (status == null) return;
              setState(() => _visitStatus = status);
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: _pickVisitedDay,
                icon: const Icon(Icons.event),
                label: Text(
                  _visitedAt == null
                      ? 'Add a visit date'
                      : _formatDay(_visitedAt!),
                ),
              ),
              if (_visitedAt != null)
                IconButton(
                  tooltip: 'Clear date',
                  onPressed: () => setState(() => _visitedAt = null),
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('notes'),
            controller: _notes,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Notes',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Text('Sharing lists', style: theme.textTheme.titleSmall),
              const Spacer(),
              TextButton(onPressed: _addList, child: const Text('New list')),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Lists are for sharing. Search and filters use tags.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final list in lists.where((list) => !list.isSublist)) ...[
                _listChip(list),
                for (final sub in lists.where(
                  (item) => item.parentId == list.id,
                ))
                  _listChip(sub),
              ],
              for (final list in _newLists)
                InputChip(
                  label: Text('${list.icon}  ${list.name}'),
                  onDeleted: () => setState(() => _newLists.remove(list)),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Tags', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in tags)
                FilterChip(
                  label: Text(tag.name),
                  selected: _tagIds.contains(tag.id),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _tagIds.add(tag.id);
                    } else {
                      _tagIds.remove(tag.id);
                    }
                  }),
                ),
              for (final tag in _newTags)
                InputChip(
                  label: Text(tag.name),
                  onDeleted: () => setState(() => _newTags.remove(tag)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('new-tag'),
            controller: _tagName,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _addTag(),
            decoration: InputDecoration(
              labelText: 'Add a tag',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Add tag',
                onPressed: _addTag,
                icon: const Icon(Icons.add),
              ),
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            key: const Key('source-url'),
            controller: _sourceUrl,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(
              labelText: 'Google Maps link',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          if (!pin.needsLocation) ...[
            Text('Navigate', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final mode in travelModes)
                  ActionChip(
                    label: Text(travelModeLabel(mode)),
                    onPressed: () => _open(navigateUri(pin, mode)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          if (openUri != null)
            OutlinedButton.icon(
              onPressed: () => _open(openUri),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Open in Google Maps'),
            ),
          const SizedBox(height: 24),
          Text(
            '${sourceLabel(pin.source)} · ${importStatusLabel(pin.importStatus)}',
            style: theme.textTheme.bodySmall,
          ),
          Text(
            'Saved ${_formatDay(pin.createdAt)}',
            style: theme.textTheme.bodySmall,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => setState(() {
              if (_archivedAt == null) {
                _archivedAt = DateTime.now();
              } else {
                _archivedAt = null;
              }
            }),
            child: Text(
              _archivedAt == null ? 'Remove from my places' : 'Put it back',
            ),
          ),
          if (_archivedAt != null)
            Text(
              'Save to hide it. Filters can show removed places.',
              style: theme.textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  Widget _listChip(PinList list) {
    return FilterChip(
      label: Text('${list.icon}  ${list.name}'),
      selected: _listIds.contains(list.id),
      onSelected: (selected) => setState(() {
        if (selected) {
          _listIds.add(list.id);
        } else {
          _listIds.remove(list.id);
        }
      }),
    );
  }
}

class _NewListDialog extends StatefulWidget {
  const _NewListDialog({required this.lists});

  final List<PinList> lists;

  @override
  State<_NewListDialog> createState() => _NewListDialogState();
}

class _NewListDialogState extends State<_NewListDialog> {
  final _name = TextEditingController();
  final _icon = TextEditingController(text: '📍');
  String? _parentId;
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
      setState(() => _error = 'Name the list.');
      return;
    }
    if (icon.isEmpty || icon.runes.length > 8) {
      setState(() => _error = 'Use one emoji.');
      return;
    }
    Navigator.pop(
      context,
      NewList(name: name, icon: icon, parentId: _parentId),
    );
  }

  String _parentLabel(List<PinList> parents) {
    if (_parentId == null) return 'Inside a list: Top level';
    final parent = parents.where((list) => list.id == _parentId);
    if (parent.isEmpty) return 'Inside a list: Top level';
    return 'Inside a list: ${parent.first.icon}  ${parent.first.name}';
  }

  @override
  Widget build(BuildContext context) {
    final parents = widget.lists
        .where((list) => list.archivedAt == null && !list.isSublist)
        .toList();
    if (cupertinoPlatform(context)) {
      return CupertinoAlertDialog(
        title: const Text('New list'),
        content: Column(
          children: [
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: _name,
              autofocus: true,
              placeholder: 'Name',
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            CupertinoTextField(
              controller: _icon,
              placeholder: 'Emoji',
            ),
            if (parents.isNotEmpty) ...[
              const SizedBox(height: 8),
              CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: () {
                  final ids = [null, ...parents.map((list) => list.id)];
                  final index = ids.indexOf(_parentId);
                  setState(() => _parentId = ids[(index + 1) % ids.length]);
                },
                child: Text(_parentLabel(parents)),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!),
            ],
          ],
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: _submit,
            child: const Text('Add'),
          ),
        ],
      );
    }
    return AlertDialog(
      title: const Text('New list'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _icon,
            decoration: const InputDecoration(
              labelText: 'Emoji',
              border: OutlineInputBorder(),
            ),
          ),
          if (parents.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _parentId,
              decoration: const InputDecoration(
                labelText: 'Inside a list',
                border: OutlineInputBorder(),
              ),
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
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}

String _formatDay(DateTime time) {
  final local = time.toLocal();
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[local.month - 1]} ${local.day}, ${local.year}';
}
