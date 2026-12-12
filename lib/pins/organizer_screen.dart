import 'package:cupertino_ui/cupertino_ui.dart'
    show
        CupertinoActionSheet,
        CupertinoActionSheetAction,
        CupertinoActivityIndicator,
        CupertinoButton,
        CupertinoIcons,
        CupertinoSearchTextField,
        CupertinoSlidingSegmentedControl,
        showCupertinoModalPopup;
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/ui/ios_chrome.dart';
import 'package:terrapin/auth/auth_store.dart';
import 'package:terrapin/pins/grok_filter.dart';
import 'package:terrapin/pins/filter_sheet.dart';
import 'package:terrapin/pins/maps_links.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/geocoder.dart';
import 'package:terrapin/pins/library_screen.dart';
import 'package:terrapin/pins/pin_edit_screen.dart';
import 'package:terrapin/pins/pin_filters.dart';
import 'package:terrapin/pins/pin_map.dart';
import 'package:terrapin/pins/pin_models.dart';
import 'package:terrapin/pins/place_id_lookup.dart';
import 'package:terrapin/pins/save_place_screen.dart';
import 'package:terrapin/pins/share_intake.dart';
import 'package:url_launcher/url_launcher.dart';

enum OrganizerView { map, list }

class OrganizerScreen extends StatefulWidget {
  const OrganizerScreen({
    super.key,
    required this.auth,
    required this.directory,
    this.questions,
    this.initialView = OrganizerView.map,
    this.shares,
    this.placeIds = const SkippingPlaceIdLookup(),
    this.geocoder = const DisabledGeocoder(),
  });

  final AuthStore auth;
  final PinDirectory directory;
  final QuestionInterpreter? questions;
  final OrganizerView initialView;
  final ShareIntake? shares;
  final PlaceIdLookup placeIds;
  final Geocoder geocoder;

  @override
  State<OrganizerScreen> createState() => _OrganizerScreenState();
}

class _OrganizerScreenState extends State<OrganizerScreen> {
  Library? _library;
  var _loading = true;
  String? _error;
  var _filter = const PinFilter();
  String? _summary;
  var _asking = false;
  GeoPoint? _origin;
  String? _selectedId;
  late OrganizerView _view = widget.initialView;
  final _search = TextEditingController();

  SharePayload? _queuedShare;

  @override
  void initState() {
    super.initState();
    widget.shares?.addListener(_onShare);
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) => _onShare());
  }

  @override
  void dispose() {
    widget.shares?.removeListener(_onShare);
    _search.dispose();
    super.dispose();
  }

  void _onShare() {
    final payload = widget.shares?.take();
    if (payload == null || payload.isEmpty) return;
    if (_library == null) {
      _queuedShare = payload;
      return;
    }
    _openSave(payload);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final library = await widget.directory.load();
      if (!mounted) return;
      setState(() {
        _library = library;
        _loading = false;
      });
      final queued = _queuedShare;
      if (queued != null) {
        _queuedShare = null;
        _openSave(queued);
      }
    } on PinDirectoryException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load your places.';
      });
    }
  }

  List<Pin> get _visible {
    final library = _library;
    if (library == null) return const [];
    return applyPinFilter(
      library.pins,
      _filter,
      origin: _origin,
      lists: library.lists,
    );
  }

  QuestionInterpreter get _questions =>
      widget.questions ?? const LiteralQuestionInterpreter();

  Future<void> _ask() async {
    final question = _search.text.trim();
    if (question.isEmpty) {
      setState(() {
        _filter = const PinFilter();
        _summary = null;
      });
      return;
    }
    final tags = _library?.tags ?? const <PinTag>[];
    setState(() => _asking = true);
    try {
      final asked = await _questions.interpret(question: question, tags: tags);
      if (!mounted) return;
      await _useAsked(asked);
    } on GrokQuestionException catch (error) {
      if (!mounted) return;
      final fallback = PinFilter(query: question);
      setState(() {
        _asking = false;
        _filter = fallback;
        _summary = null;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _asking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Grok could not answer just now.')),
      );
    }
  }

  Future<void> _useAsked(AskedFilter asked) async {
    if (asked.filter.radiusMeters == null) {
      setState(() {
        _asking = false;
        _filter = asked.filter;
        _summary = asked.summary;
      });
      return;
    }
    final origin = await _currentLocation();
    if (!mounted) return;
    if (origin == null) {
      setState(() {
        _asking = false;
        _origin = null;
        _filter = asked.filter.copyWith(clearRadius: true);
        _summary = describeFilter(
          asked.filter.copyWith(clearRadius: true),
          _library?.tags ?? const [],
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location is off, so distance stays unused.'),
        ),
      );
      return;
    }
    setState(() {
      _asking = false;
      _origin = origin;
      _filter = asked.filter;
      _summary = asked.summary;
    });
  }

  Future<void> _openFilters() async {
    final library = _library;
    if (library == null) return;
    final next = await showPinFilters(
      context: context,
      current: _filter,
      tags: library.tags,
      lists: library.lists,
    );
    if (next == null || !mounted) return;
    if (next.radiusMeters != null &&
        (_origin == null || next.radiusMeters != _filter.radiusMeters)) {
      final origin = await _currentLocation();
      if (!mounted) return;
      if (origin == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location is off, so distance stays unused.'),
          ),
        );
        setState(() {
          _filter = next.copyWith(clearRadius: true);
        });
        return;
      }
      setState(() {
        _origin = origin;
        _filter = next;
        _summary = describeFilter(next, library.tags);
      });
      return;
    }
    setState(() {
      _filter = next;
      _summary = next.activeCount == 0 && next.query.trim().isEmpty
          ? null
          : describeFilter(next, library.tags);
    });
  }

  Future<GeoPoint?> _currentLocation() async {
    final service = await Geolocator.isLocationServiceEnabled();
    if (!service) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    try {
      final position = await Geolocator.getCurrentPosition();
      return GeoPoint(position.latitude, position.longitude);
    } catch (_) {
      return null;
    }
  }

  Future<void> _openSave([SharePayload? payload]) async {
    final library = _library;
    if (library == null) return;
    final pinId = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (context) => SavePlaceScreen(
          library: library,
          directory: widget.directory,
          placeIds: widget.placeIds,
          geocoder: widget.geocoder,
          initialUrl: payload?.url ?? '',
          initialText: payload?.text ?? '',
          initialTitle: payload?.title ?? '',
        ),
      ),
    );
    if (pinId == null || !mounted) return;
    await _load();
    final saved = _library?.pins.where((pin) => pin.id == pinId);
    if (saved == null || saved.isEmpty || !mounted) return;
    setState(() => _selectedId = pinId);
    await _openPin(saved.first);
  }

  Future<void> _openLibrary() async {
    final library = _library;
    if (library == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => LibraryScreen(
          library: library,
          directory: widget.directory,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openPin(Pin pin) async {
    final library = _library;
    if (library == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => PinEditScreen(
          pin: pin,
          library: library,
          onSave: widget.directory.save,
        ),
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _openMaps(Uri? uri) async {
    if (uri == null) return;
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open Google Maps.')),
      );
    }
  }

  void _clearSearch() {
    _search.clear();
    setState(() {
      _filter = const PinFilter();
      _summary = null;
    });
  }

  void _showAccountSheet(BuildContext context) {
    final email = widget.auth.email ?? '';
    showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) {
        return CupertinoActionSheet(
          title: email.isEmpty ? null : Text(email),
          actions: [
            CupertinoActionSheetAction(
              key: const Key('logout'),
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheetContext);
                widget.auth.logout();
              },
              child: const Text('Log out'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheetContext),
            child: const Text('Cancel'),
          ),
        );
      },
    );
  }

  Widget _iosSearch() {
    return CupertinoSearchTextField(
      key: const Key('search'),
      controller: _search,
      placeholder: 'Ask, like cafes within a 5 min walk',
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _ask(),
      onSuffixTap: _clearSearch,
    );
  }

  Widget _materialSearch() {
    return TextField(
      key: const Key('search'),
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _ask(),
      decoration: InputDecoration(
        hintText: 'Ask, like cafes within a 5 min walk',
        isDense: true,
        filled: true,
        prefixIcon: _asking
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : const Icon(Icons.search),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: _clearSearch,
                icon: const Icon(Icons.close),
              ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _visible;
    final selected = visible.cast<Pin?>().firstWhere(
      (pin) => pin!.id == _selectedId,
      orElse: () => null,
    );
    final missingLocation = visible.where((pin) => pin.needsLocation).length;

    final ios = cupertinoPlatform(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  if (ios)
                    CupertinoButton(
                      key: const Key('account-menu'),
                      padding: EdgeInsets.zero,
                      onPressed: () => _showAccountSheet(context),
                      child: const Icon(CupertinoIcons.person_circle, size: 28),
                    )
                  else
                    PopupMenuButton<String>(
                      key: const Key('account-menu'),
                      tooltip: 'Account',
                      icon: const Icon(Icons.account_circle_outlined),
                      onSelected: (value) {
                        if (value == 'logout') widget.auth.logout();
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          enabled: false,
                          child: Text(widget.auth.email ?? ''),
                        ),
                        const PopupMenuItem(
                          key: Key('logout'),
                          value: 'logout',
                          child: Text('Log out'),
                        ),
                      ],
                    ),
                  Expanded(child: ios ? _iosSearch() : _materialSearch()),
                  if (ios)
                    CupertinoButton(
                      key: const Key('add-place'),
                      padding: EdgeInsets.zero,
                      onPressed: _library == null ? null : () => _openSave(),
                      child: const Icon(CupertinoIcons.add, size: 26),
                    )
                  else
                    IconButton(
                      key: const Key('add-place'),
                      tooltip: 'Save a place',
                      onPressed: _library == null ? null : () => _openSave(),
                      icon: const Icon(Icons.add),
                    ),
                  if (ios)
                    CupertinoButton(
                      key: const Key('library'),
                      padding: EdgeInsets.zero,
                      onPressed: _library == null ? null : _openLibrary,
                      child: const Icon(CupertinoIcons.collections, size: 24),
                    )
                  else
                    IconButton(
                      key: const Key('library'),
                      tooltip: 'Lists and tags',
                      onPressed: _library == null ? null : _openLibrary,
                      icon: const Icon(Icons.collections_bookmark_outlined),
                    ),
                  if (_asking && ios) ...[
                    const SizedBox(width: 8),
                    const CupertinoActivityIndicator(),
                  ],
                  const SizedBox(width: 4),
                  if (ios)
                    CupertinoButton(
                      key: const Key('filter'),
                      padding: EdgeInsets.zero,
                      onPressed: _library == null ? null : _openFilters,
                      child: Badge(
                        isLabelVisible: _filter.activeCount > 0,
                        label: Text('${_filter.activeCount}'),
                        child: const Icon(
                          CupertinoIcons.slider_horizontal_3,
                          size: 24,
                        ),
                      ),
                    )
                  else
                    IconButton(
                      key: const Key('filter'),
                      tooltip: 'Filters',
                      onPressed: _library == null ? null : _openFilters,
                      icon: Badge(
                        isLabelVisible: _filter.activeCount > 0,
                        label: Text('${_filter.activeCount}'),
                        child: const Icon(Icons.tune),
                      ),
                    ),
                ],
              ),
            ),
            if (_summary != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _summary!,
                    key: const Key('ask-summary'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            Expanded(child: _body(theme, visible, selected, missingLocation)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: ios
                  ? CupertinoSlidingSegmentedControl<OrganizerView>(
                      groupValue: _view,
                      children: const {
                        OrganizerView.map: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('Map'),
                        ),
                        OrganizerView.list: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text('List'),
                        ),
                      },
                      onValueChanged: (view) {
                        if (view == null) return;
                        setState(() => _view = view);
                      },
                    )
                  : SegmentedButton<OrganizerView>(
                      segments: const [
                        ButtonSegment(
                          value: OrganizerView.map,
                          icon: Icon(Icons.map_outlined),
                          label: Text('Map'),
                        ),
                        ButtonSegment(
                          value: OrganizerView.list,
                          icon: Icon(Icons.view_list),
                          label: Text('List'),
                        ),
                      ],
                      selected: {_view},
                      onSelectionChanged: (selected) {
                        setState(() => _view = selected.first);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(
    ThemeData theme,
    List<Pin> visible,
    Pin? selected,
    int missingLocation,
  ) {
    final ios = cupertinoPlatform(context);
    if (_loading) {
      return Center(
        child: ios
            ? const CupertinoActivityIndicator()
            : const CircularProgressIndicator(),
      );
    }
    if (_error != null) {
      return _Message(
        title: 'Could not load your places',
        body: _error!,
        action: ios
            ? CupertinoButton(onPressed: _load, child: const Text('Try again'))
            : TextButton(onPressed: _load, child: const Text('Try again')),
      );
    }
    final library = _library!;
    if (library.pins.isEmpty) {
      return const _Message(
        title: 'No places yet',
        body: 'Places you save show up here, on the map and in the list.',
      );
    }
    if (visible.isEmpty) {
      return _Message(
        title: 'Nothing matches',
        body: 'Try a different search, or clear the filters.',
        action: cupertinoPlatform(context)
            ? CupertinoButton(
                onPressed: _clearSearch,
                child: const Text('Clear filters'),
              )
            : TextButton(
                onPressed: _clearSearch,
                child: const Text('Clear filters'),
              ),
      );
    }

    if (_view == OrganizerView.list) {
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        itemCount: visible.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final pin = visible[index];
          return _PinCard(
            pin: pin,
            distance: distanceToPin(pin, _origin),
            selected: pin.id == _selectedId,
            onTap: () => _openPin(pin),
            onNavigate: pin.needsLocation
                ? null
                : (mode) => _openMaps(navigateUri(pin, mode)),
          );
        },
      );
    }

    return Stack(
      children: [
        PinMap(
          pins: visible,
          selectedId: selected?.id,
          onSelect: (id) => setState(() => _selectedId = id),
        ),
        if (missingLocation > 0)
          Positioned(
            left: 16,
            right: 16,
            top: 8,
            child: Material(
              elevation: 1,
              borderRadius: BorderRadius.circular(12),
              color: theme.colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(
                  missingLocation == 1
                      ? '1 place needs a location and is only in the list.'
                      : '$missingLocation places need a location and are only in the list.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ),
        if (selected != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 8,
            child: _PreviewCard(
              pin: selected,
              distance: distanceToPin(selected, _origin),
              onOpen: () => _openPin(selected),
              onNavigate: selected.needsLocation
                  ? null
                  : (mode) => _openMaps(navigateUri(selected, mode)),
              onMaps: openInMapsUri(selected) == null
                  ? null
                  : () => _openMaps(openInMapsUri(selected)),
            ),
          ),
      ],
    );
  }
}

class _PinCard extends StatelessWidget {
  const _PinCard({
    required this.pin,
    required this.distance,
    required this.selected,
    required this.onTap,
    required this.onNavigate,
  });

  final Pin pin;
  final double? distance;
  final bool selected;
  final VoidCallback onTap;
  final void Function(String mode)? onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ios = cupertinoPlatform(context);
    final subtitle = pin.needsLocation
        ? 'Needs a location'
        : [
            if (pin.address != null) pin.address!,
            if (distance != null) formatDistance(distance!),
          ].join(' · ');

    return Material(
      key: Key('pin-${pin.id}'),
      color: ios
          ? (selected ? const Color(0xFFE5F2EB) : const Color(0xFFFFFFFF))
          : selected
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(ios ? 12 : 20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatusBadge(status: pin.visitStatus),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pin.displayName,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (pin.rating != null) _StarReadout(rating: pin.rating!),
                ],
              ),
              if (pin.tags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final tag in pin.tags) _TagPill(tag.name)],
                ),
              ],
              if (onNavigate != null) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _TravelMenu(
                    pinId: pin.id,
                    ios: ios,
                    onSelected: onNavigate!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.pin,
    required this.distance,
    required this.onOpen,
    required this.onNavigate,
    required this.onMaps,
  });

  final Pin pin;
  final double? distance;
  final VoidCallback onOpen;
  final void Function(String mode)? onNavigate;
  final VoidCallback? onMaps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ios = cupertinoPlatform(context);
    final note = pin.notes.trim();
    final subtitle = [
      if (pin.needsLocation) 'Needs a location',
      if (pin.address != null) pin.address!,
      if (distance != null) formatDistance(distance!),
    ].join(' · ');
    return Material(
      elevation: ios ? 0 : 6,
      shadowColor: theme.colorScheme.shadow.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(ios ? 14 : 24),
      color: ios ? const Color(0xFFFFFFFF) : theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _StatusBadge(status: pin.visitStatus),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pin.displayName, style: theme.textTheme.titleMedium),
                      if (subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (pin.rating != null) _StarReadout(rating: pin.rating!),
              ],
            ),
            if (pin.tags.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final tag in pin.tags) _TagPill(tag.name)],
              ),
            ],
            if (note.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(note, maxLines: 2, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (onNavigate != null)
                  _TravelMenu(
                    pinId: pin.id,
                    ios: ios,
                    onSelected: onNavigate!,
                  ),
                if (onMaps != null) ...[
                  const SizedBox(width: 8),
                  ios
                      ? CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          onPressed: onMaps,
                          child: const Text('Open'),
                        )
                      : TextButton(onPressed: onMaps, child: const Text('Open')),
                ],
                const Spacer(),
                ios
                    ? CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        onPressed: onOpen,
                        child: const Text('Edit'),
                      )
                    : TextButton(onPressed: onOpen, child: const Text('Edit')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: visitStatusLabel(status),
      child: Container(
        width: 52,
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              visitStatusEmoji(status),
              style: const TextStyle(fontSize: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarReadout extends StatelessWidget {
  const _StarReadout({required this.rating});

  final int rating;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var star = 1; star <= 5; star++)
          Icon(
            star <= rating ? Icons.star : Icons.star_border,
            size: 14,
            color: color,
          ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '#$name',
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.body, this.action});

  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.place_outlined,
              size: 48,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: 8), action!],
          ],
        ),
      ),
    );
  }
}

class _TravelMenu extends StatelessWidget {
  const _TravelMenu({
    required this.pinId,
    required this.ios,
    required this.onSelected,
  });

  final String pinId;
  final bool ios;
  final void Function(String mode) onSelected;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: Key('navigate-$pinId'),
      tooltip: 'Navigate',
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final mode in travelModes)
          PopupMenuItem(value: mode, child: Text(travelModeLabel(mode))),
      ],
      child: ios
          ? const DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFF1F6B4A),
                borderRadius: BorderRadius.all(Radius.circular(8)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'Navigate',
                  style: TextStyle(color: Color(0xFFFFFFFF)),
                ),
              ),
            )
          : const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.navigation, size: 18),
                  SizedBox(width: 6),
                  Text('Navigate'),
                ],
              ),
            ),
    );
  }
}
