import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoButton, CupertinoSwitch;
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/pins/pin_filters.dart';
import 'package:terrapin/pins/pin_models.dart';
import 'package:terrapin/ui/ios_chrome.dart';

Future<PinFilter?> showPinFilters({
  required BuildContext context,
  required PinFilter current,
  required List<PinTag> tags,
  required List<PinList> lists,
}) {
  final ios = cupertinoPlatform(context);
  return showModalBottomSheet<PinFilter>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: ios ? const Color(0xFFFFFFFF) : null,
    builder: (context) {
      return _FilterSheet(current: current, tags: tags, lists: lists);
    },
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.current,
    required this.tags,
    required this.lists,
  });

  final PinFilter current;
  final List<PinTag> tags;
  final List<PinList> lists;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late PinFilter _filter = widget.current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tags = [...widget.tags]..sort((a, b) => a.name.compareTo(b.name));

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Filters', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  'Tags narrow the list. Rating and distance are optional.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    children: [
                      _SectionLabel(
                        title: 'Tags',
                        detail: _filter.tagIds.isEmpty
                            ? 'Any tag'
                            : '${_filter.tagIds.length} selected',
                      ),
                      const SizedBox(height: 8),
                      if (tags.isEmpty)
                        Text(
                          'Tags you add on a place show up here.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final tag in tags)
                              FilterChip(
                                label: Text('# ${tag.name}'),
                                showCheckmark: false,
                                selected: _filter.tagIds.contains(tag.id),
                                onSelected: (selected) {
                                  final next = {..._filter.tagIds};
                                  if (selected) {
                                    next.add(tag.id);
                                  } else {
                                    next.remove(tag.id);
                                  }
                                  setState(
                                    () => _filter = _filter.copyWith(
                                      tagIds: next,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      const SizedBox(height: 22),
                      _SectionLabel(
                        title: 'Rating',
                        detail: minRatingLabel(_filter.minRating),
                      ),
                      _StarScale(minRating: _filter.minRating),
                      Slider(
                        value: (_filter.minRating ?? 0).clamp(0, 5).toDouble(),
                        min: 0,
                        max: 5,
                        divisions: 10,
                        label: minRatingLabel(_filter.minRating),
                        onChanged: (value) {
                          setState(() {
                            _filter = value <= 0
                                ? _filter.copyWith(clearRating: true)
                                : _filter.copyWith(minRating: value);
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      _SectionLabel(
                        title: 'Distance',
                        detail: _filter.radiusMeters == null
                            ? 'Anywhere'
                            : 'Within ${formatDistance(_filter.radiusMeters!)}',
                      ),
                      Slider(
                        value: sliderFromRadiusMeters(_filter.radiusMeters),
                        min: 0,
                        max: 1,
                        divisions: 40,
                        label: _filter.radiusMeters == null
                            ? 'Anywhere'
                            : formatDistance(_filter.radiusMeters!),
                        onChanged: (value) {
                          final meters = radiusMetersFromSlider(value);
                          setState(() {
                            _filter = meters == null
                                ? _filter.copyWith(clearRadius: true)
                                : _filter.copyWith(radiusMeters: meters);
                          });
                        },
                      ),
                      Text(
                        'Anywhere, then from 200 m out to 100 km.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 22),
                      const _SectionLabel(title: 'Status'),
                      const SizedBox(height: 8),
                      VisitStatusPicker(
                        selected: _filter.visitStatus,
                        allowClear: true,
                        onChanged: (status) {
                          setState(() {
                            _filter = status == null
                                ? _filter.copyWith(clearVisit: true)
                                : _filter.copyWith(visitStatus: status);
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      _SwitchCard(
                        title: 'Needs a location',
                        subtitle: 'Only places that are still off the map',
                        value: _filter.needsLocationOnly,
                        onChanged: (value) => setState(() {
                          _filter = _filter.copyWith(needsLocationOnly: value);
                        }),
                      ),
                      const SizedBox(height: 8),
                      _SwitchCard(
                        title: 'Show removed places',
                        subtitle: 'Places you hid stay in the results',
                        value: _filter.includeArchived,
                        onChanged: (value) => setState(() {
                          _filter = _filter.copyWith(includeArchived: value);
                        }),
                      ),
                      const SizedBox(height: 22),
                      _SectionLabel(
                        title: 'Lists',
                        detail: _filter.listId == null ? 'Any list' : '1 list',
                      ),
                      const SizedBox(height: 8),
                      _listChoices(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (cupertinoPlatform(context)) ...[
                      CupertinoButton(
                        onPressed: () =>
                            setState(() => _filter = const PinFilter()),
                        child: const Text('Clear'),
                      ),
                      const Spacer(),
                      CupertinoButton.filled(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        onPressed: () => Navigator.pop(context, _filter),
                        child: const Text('Show places'),
                      ),
                    ] else ...[
                      TextButton(
                        onPressed: () =>
                            setState(() => _filter = const PinFilter()),
                        child: const Text('Clear'),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, _filter),
                        child: const Text('Show places'),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _listChoices() {
    final lists = widget.lists.where((list) => list.archivedAt == null).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (lists.isEmpty) {
      return Text(
        'Lists you create show up here.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    final parents = lists.where((list) => !list.isSublist);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final list in parents) ...[
          FilterChip(
            label: Text('${list.icon}  ${list.name}'),
            showCheckmark: false,
            selected: _filter.listId == list.id,
            onSelected: (selected) {
              setState(() {
                _filter = selected
                    ? _filter.copyWith(listId: list.id)
                    : _filter.copyWith(clearList: true);
              });
            },
          ),
          for (final sub in lists.where((item) => item.parentId == list.id))
            FilterChip(
              label: Text('${sub.icon}  ${sub.name}'),
              showCheckmark: false,
              selected: _filter.listId == sub.id,
              onSelected: (selected) {
                setState(() {
                  _filter = selected
                      ? _filter.copyWith(listId: sub.id)
                      : _filter.copyWith(clearList: true);
                });
              },
            ),
        ],
      ],
    );
  }
}

class VisitStatusPicker extends StatelessWidget {
  const VisitStatusPicker({
    super.key,
    required this.selected,
    required this.onChanged,
    this.allowClear = false,
  });

  final String? selected;
  final ValueChanged<String?> onChanged;
  final bool allowClear;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var index = 0; index < visitStatuses.length; index++) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: _StatusTile(
              status: visitStatuses[index],
              selected: selected == visitStatuses[index],
              onTap: () {
                final status = visitStatuses[index];
                if (allowClear && selected == status) {
                  onChanged(null);
                } else {
                  onChanged(status);
                }
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final String status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = selected
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.surfaceContainerLow;
    final border = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.outlineVariant;

    return Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          child: Column(
            children: [
              Text(
                visitStatusEmoji(status),
                style: const TextStyle(fontSize: 22),
              ),
              const SizedBox(height: 6),
              Text(
                visitStatusLabel(status),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, this.detail});

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        const Spacer(),
        if (detail != null)
          Text(
            detail!,
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
      ],
    );
  }
}

class _StarScale extends StatelessWidget {
  const _StarScale({required this.minRating});

  final double? minRating;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        for (var star = 1; star <= 5; star++)
          Icon(_starIcon(star, minRating), color: color, size: 22),
      ],
    );
  }
}

IconData _starIcon(int star, double? minRating) {
  if (minRating == null || minRating <= 0) return Icons.star_border;
  if (minRating >= star) return Icons.star;
  if (minRating >= star - 0.5) return Icons.star_half;
  return Icons.star_border;
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (cupertinoPlatform(context)) {
      return Material(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleMedium),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              CupertinoSwitch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      );
    }
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
        title: Text(title),
        subtitle: Text(subtitle),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}
