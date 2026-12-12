import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/pins/geocoder.dart';
import 'package:terrapin/pins/maps_parse.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_map.dart';
import 'package:terrapin/pins/pin_models.dart';
import 'package:terrapin/pins/place_id_lookup.dart';
import 'package:terrapin/ui/ios_chrome.dart';

class SavePlaceScreen extends StatefulWidget {
  const SavePlaceScreen({
    super.key,
    required this.library,
    required this.directory,
    this.placeIds = const SkippingPlaceIdLookup(),
    this.geocoder = const DisabledGeocoder(),
    this.initialUrl = '',
    this.initialText = '',
    this.initialTitle = '',
    this.showMap = true,
  });

  final Library library;
  final PinDirectory directory;
  final PlaceIdLookup placeIds;
  final Geocoder geocoder;
  final String initialUrl;
  final String initialText;
  final String initialTitle;
  final bool showMap;

  @override
  State<SavePlaceScreen> createState() => _SavePlaceScreenState();
}

class _SavePlaceScreenState extends State<SavePlaceScreen> {
  late final TextEditingController _paste = TextEditingController(
    text: widget.initialUrl.isNotEmpty ? widget.initialUrl : widget.initialText,
  );
  late final TextEditingController _name = TextEditingController();
  late final TextEditingController _notes = TextEditingController();
  late final TextEditingController _tagName = TextEditingController();

  MapsDraft? _draft;
  GeoPoint? _dropped;
  int? _rating;
  final _listIds = <String>{};
  final _tagIds = <String>{};
  final _newLists = <NewList>[];
  final _newTags = <NewTag>[];
  var _parsing = false;
  var _saving = false;
  var _searching = false;
  String? _error;
  String? _notice;
  List<GeoSuggestion> _suggestions = const [];
  String? _chosenPlaceId;

  bool get _needsPoint {
    if (_dropped != null) return false;
    return _draft?.needsLocation ?? true;
  }

  GeoPoint? get _point {
    if (_dropped != null) return _dropped;
    final draft = _draft;
    if (draft == null || draft.latitude == null || draft.longitude == null) {
      return null;
    }
    return GeoPoint(draft.latitude!, draft.longitude!);
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialUrl.isNotEmpty || widget.initialText.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _parse());
    }
  }

  @override
  void dispose() {
    _paste.dispose();
    _name.dispose();
    _notes.dispose();
    _tagName.dispose();
    super.dispose();
  }

  Future<void> _parse() async {
    setState(() {
      _parsing = true;
      _error = null;
      _notice = null;
      _suggestions = const [];
    });
    try {
      final draft = await parseMapsShare(
        url: _paste.text,
        text: widget.initialText,
        title: widget.initialTitle,
      );
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _draft = draft;
        _dropped = null;
        _chosenPlaceId = draft.googlePlaceId;
        _name.text = draft.name;
      });
    } on MapsParseException catch (error) {
      if (!mounted) return;
      setState(() {
        _parsing = false;
        _draft = null;
        _error = error.message;
      });
    }
  }

  Future<void> _search() async {
    final query = _name.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final suggestions = await widget.geocoder.suggest(query);
      if (!mounted) return;
      setState(() {
        _searching = false;
        _suggestions = suggestions;
        if (suggestions.isEmpty) {
          _notice = 'No matches. Drop a pin on the map instead.';
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _notice = 'Search is unavailable. Drop a pin on the map instead.';
      });
    }
  }

  Future<void> _save({bool skipPlaceId = false}) async {
    final draft = _draft;
    if (draft == null) {
      setState(() => _error = 'Paste a Google Maps link first.');
      return;
    }
    final point = _point;
    final name = _name.text.trim().isEmpty ? draft.name : _name.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });

    var placeId = skipPlaceId ? null : _chosenPlaceId ?? draft.googlePlaceId;
    if (!skipPlaceId && (placeId == null || placeId.isEmpty)) {
      final lookupDraft = MapsDraft(
        name: name,
        latitude: point?.latitude,
        longitude: point?.longitude,
        mapsUrl: draft.mapsUrl,
        needsLocation: point == null,
        isPrivate: draft.isPrivate,
        googlePlaceId: draft.googlePlaceId,
        googleCid: draft.googleCid,
      );
      if (shouldResolvePlaceId(lookupDraft)) {
        final result = await widget.placeIds.resolve(lookupDraft);
        if (!mounted) return;
        if (result.notice != null) {
          setState(() {
            _saving = false;
            _error = result.notice;
            _notice = result.notice;
          });
          return;
        }
        if (result.needsChoice) {
          final picked = await _pickCandidate(result.candidates);
          if (!mounted) return;
          if (picked == null) {
            setState(() => _saving = false);
            return;
          }
          placeId = picked == '' ? null : picked;
        } else {
          placeId = result.placeId;
        }
      }
    }

    try {
      final pinId = await widget.directory.saveShared(
        SharedDraft(
          name: name,
          mapsUrl: draft.mapsUrl,
          latitude: point?.latitude,
          longitude: point?.longitude,
          isPrivate: draft.isPrivate,
          googlePlaceId: placeId,
          googleCid: draft.googleCid,
          note: _notes.text,
          rating: _rating,
          listIds: _listIds,
          tagIds: _tagIds,
          newLists: [..._newLists],
          newTags: [..._newTags],
        ),
      );
      if (!mounted) return;
      Navigator.pop(context, pinId);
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

  Future<String?> _pickCandidate(List<PlaceCandidate> candidates) {
    return showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Which place?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final candidate in candidates)
                ListTile(
                  title: Text(candidate.name),
                  subtitle: candidate.latitude == null
                      ? null
                      : Text('${candidate.latitude}, ${candidate.longitude}'),
                  onTap: () => Navigator.pop(context, candidate.id),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Save without a match'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _addList() async {
    final created = await showDialog<NewList>(
      context: context,
      builder: (context) => _SaveListDialog(lists: widget.library.lists),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ios = cupertinoPlatform(context);
    final draft = _draft;
    final point = _point;
    final lists = widget.library.lists
        .where((list) => list.archivedAt == null)
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final tags = [...widget.library.tags]
      ..sort((a, b) => a.name.compareTo(b.name));

    return Scaffold(
      appBar: AppBar(title: const Text('Save a place')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: ios
              ? CupertinoButton.filled(
                  key: const Key('save-place'),
                  onPressed: _saving ? null : () => _save(),
                  child: Text(_saving ? 'Saving' : 'Save'),
                )
              : FilledButton(
                  key: const Key('save-place'),
                  onPressed: _saving ? null : () => _save(),
                  child: Text(_saving ? 'Saving' : 'Save'),
                ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          TextField(
            key: const Key('paste-link'),
            controller: _paste,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Google Maps link',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: ios
                ? CupertinoButton(
                    key: const Key('parse-link'),
                    onPressed: _parsing ? null : _parse,
                    child: Text(_parsing ? 'Reading' : 'Read link'),
                  )
                : TextButton(
                    key: const Key('parse-link'),
                    onPressed: _parsing ? null : _parse,
                    child: Text(_parsing ? 'Reading' : 'Read link'),
                  ),
          ),
          if (_error != null) ...[
            Text(
              _error!,
              key: const Key('parser-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
            if (_notice != null)
              TextButton(
                key: const Key('save-without-place-id'),
                onPressed: _saving ? null : () => _save(skipPlaceId: true),
                child: const Text('Save without a place id'),
              ),
          ],
          if (_notice != null && _error == null)
            Text(_notice!, key: const Key('save-notice')),
          if (draft != null) ...[
            const SizedBox(height: 12),
            if (widget.showMap)
              SizedBox(
              height: 220,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: PinMap(
                  pins: [
                    if (point != null)
                      _previewPin(name: _name.text, point: point),
                  ],
                  selectedId: point == null ? null : 'draft',
                  onSelect: (_) {},
                  onMapTap: _needsPoint
                      ? (latitude, longitude) {
                          setState(() {
                            _dropped = GeoPoint(latitude, longitude);
                            _suggestions = const [];
                          });
                        }
                      : null,
                ),
              ),
            ),
            if (_needsPoint) ...[
              const SizedBox(height: 8),
              Text(
                'This place needs a location. Search, or tap the map to drop a pin.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('find-place'),
                  onPressed: _searching ? null : _search,
                  child: Text(_searching ? 'Searching' : 'Find on the map'),
                ),
              ),
              for (final suggestion in _suggestions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(suggestion.name),
                  subtitle: Text(
                    '${suggestion.latitude}, ${suggestion.longitude}',
                  ),
                  onTap: () => setState(() {
                    _dropped = GeoPoint(
                      suggestion.latitude,
                      suggestion.longitude,
                    );
                    _suggestions = const [];
                  }),
                ),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const Key('place-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Text('Your rating', style: theme.textTheme.titleSmall),
            Row(
              children: [
                for (var star = 1; star <= 5; star++)
                  IconButton(
                    key: Key('save-star-$star'),
                    onPressed: () => setState(() {
                      _rating = _rating == star ? null : star;
                    }),
                    icon: Icon(
                      _rating != null && star <= _rating!
                          ? (ios ? CupertinoIcons.star_fill : Icons.star)
                          : (ios ? CupertinoIcons.star : Icons.star_border),
                      color: theme.colorScheme.primary,
                    ),
                  ),
              ],
            ),
            TextField(
              key: const Key('save-notes'),
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Notes',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('List', style: theme.textTheme.titleSmall),
                const Spacer(),
                TextButton(onPressed: _addList, child: const Text('New list')),
              ],
            ),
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
            const SizedBox(height: 16),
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
            TextField(
              key: const Key('save-tag'),
              controller: _tagName,
              decoration: InputDecoration(
                labelText: 'Add a tag',
                suffixIcon: IconButton(
                  onPressed: _addTag,
                  icon: const Icon(Icons.add),
                ),
              ),
              onSubmitted: (_) => _addTag(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _listChip(PinList list) {
    final selected = _listIds.contains(list.id);
    return FilterChip(
      label: Text('${list.icon}  ${list.name}'),
      selected: selected,
      onSelected: (value) => setState(() {
        if (value) {
          _listIds.add(list.id);
        } else {
          _listIds.remove(list.id);
        }
      }),
    );
  }
}

Pin _previewPin({required String name, required GeoPoint point}) {
  return Pin(
    id: 'draft',
    customName: null,
    notes: '',
    visitStatus: 'want_to_go',
    rating: null,
    visitedAt: null,
    source: 'share_link',
    sourceUrl: null,
    importStatus: 'pending_enrichment',
    createdAt: DateTime.utc(2026),
    archivedAt: null,
    place: PlaceSummary(
      id: 'draft-place',
      name: name.isEmpty ? 'Place' : name,
      latitude: point.latitude,
      longitude: point.longitude,
      formattedAddress: null,
      city: null,
      primaryCategory: null,
    ),
    lists: const [],
    tags: const [],
  );
}

class _SaveListDialog extends StatefulWidget {
  const _SaveListDialog({required this.lists});

  final List<PinList> lists;

  @override
  State<_SaveListDialog> createState() => _SaveListDialogState();
}

class _SaveListDialogState extends State<_SaveListDialog> {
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
      setState(() => _error = 'A list needs a name.');
      return;
    }
    if (icon.runes.length != 1) {
      setState(() => _error = 'Use one emoji.');
      return;
    }
    Navigator.pop(
      context,
      NewList(name: name, icon: icon, parentId: _parentId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parents = widget.lists
        .where((list) => list.archivedAt == null && !list.isSublist)
        .toList();
    return AlertDialog(
      title: const Text('New list'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name'),
            autofocus: true,
          ),
          TextField(
            controller: _icon,
            decoration: const InputDecoration(labelText: 'Emoji'),
          ),
          if (parents.isNotEmpty)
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
        TextButton(onPressed: _submit, child: const Text('Add')),
      ],
    );
  }
}
