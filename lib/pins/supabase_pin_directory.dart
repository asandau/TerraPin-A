import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terrapin/pins/pin_codec.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';

class SupabasePinDirectory implements PinDirectory {
  SupabasePinDirectory(this._client);

  final SupabaseClient _client;

  @override
  Future<Library> load() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw PinDirectoryException('Log in again.');
    }

    final memberships = await _client
        .from('tenant_memberships')
        .select('tenant_id, tenants(type)')
        .eq('user_id', userId);
    final tenantId = tenantIdFromMemberships(memberships);
    if (tenantId == null) {
      throw PinDirectoryException('Your workspace is missing.');
    }

    final pins = await _client
        .from('pins')
        .select(
          'id, custom_name, notes, visit_status, personal_rating, visited_at, '
          'source, source_url, import_status, created_at, archived_at, '
          'places(id, name, latitude, longitude, formatted_address, city, primary_category), '
          'list_pins(list_id, lists(id, name, icon, parent_id, archived_at)), '
          'pin_tags(tag_id, tags(id, name, slug, color))',
        )
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    final lists = await _client
        .from('lists')
        .select('id, name, icon, parent_id, archived_at')
        .eq('tenant_id', tenantId);
    final tags = await _client
        .from('tags')
        .select('id, name, slug, color')
        .eq('tenant_id', tenantId);

    return libraryFromRows(
      tenantId: tenantId,
      pinRows: pins,
      listRows: lists,
      tagRows: tags,
    );
  }

  @override
  Future<void> save(PinUpdate update) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw PinDirectoryException('Log in again.');
    }

    try {
      final customName = update.customName.trim();
      final sourceUrl = update.sourceUrl.trim();
      await _client
          .from('pins')
          .update({
            'custom_name': customName.isEmpty ? null : customName,
            'notes': update.notes,
            'visit_status': update.visitStatus,
            'personal_rating': update.rating,
            'visited_at': update.visitedAt?.toUtc().toIso8601String(),
            'source_url': sourceUrl.isEmpty ? null : sourceUrl,
            'archived_at': update.archivedAt?.toUtc().toIso8601String(),
          })
          .eq('id', update.pinId)
          .eq('user_id', userId);

      final listIds = {...update.listIds};
      for (final list in update.newLists) {
        final created = await _client
            .from('lists')
            .insert({
              'tenant_id': update.tenantId,
              'created_by_user_id': userId,
              'parent_id': list.parentId,
              'name': list.name.trim(),
              'icon': list.icon.trim().isEmpty ? '📍' : list.icon.trim(),
            })
            .select('id')
            .single();
        listIds.add(created['id'].toString());
      }

      final tagIds = {...update.tagIds};
      for (final tag in update.newTags) {
        tagIds.add(await _findOrCreateTag(update.tenantId, tag.name));
      }

      await _syncLinks(
        table: 'list_pins',
        pinId: update.pinId,
        column: 'list_id',
        nextIds: listIds,
        extra: {'added_by_user_id': userId},
      );
      await _syncLinks(
        table: 'pin_tags',
        pinId: update.pinId,
        column: 'tag_id',
        nextIds: tagIds,
      );
    } on PostgrestException catch (error) {
      throw PinDirectoryException(_saveMessage(error));
    }
  }

  Future<String> _findOrCreateTag(String tenantId, String name) async {
    final trimmed = name.trim();
    final slug = slugify(trimmed);
    try {
      final created = await _client
          .from('tags')
          .insert({'tenant_id': tenantId, 'name': trimmed, 'slug': slug})
          .select('id')
          .single();
      return created['id'].toString();
    } on PostgrestException catch (error) {
      if (error.code != '23505') rethrow;
      final existing = await _client
          .from('tags')
          .select('id')
          .eq('tenant_id', tenantId)
          .eq('slug', slug)
          .single();
      return existing['id'].toString();
    }
  }

  Future<void> _syncLinks({
    required String table,
    required String pinId,
    required String column,
    required Set<String> nextIds,
    Map<String, String>? extra,
  }) async {
    final current = await _client
        .from(table)
        .select(column)
        .eq('pin_id', pinId);
    final currentIds = <String>{
      for (final row in current)
        if (row[column] != null) row[column].toString(),
    };
    final remove = currentIds.difference(nextIds).toList();
    final add = nextIds.difference(currentIds).toList();
    if (remove.isNotEmpty) {
      await _client
          .from(table)
          .delete()
          .eq('pin_id', pinId)
          .inFilter(column, remove);
    }
    if (add.isEmpty) return;
    await _client.from(table).insert([
      for (final id in add) {'pin_id': pinId, column: id, ...?extra},
    ]);
  }

  String _saveMessage(PostgrestException error) {
    final message = error.message.toLowerCase();
    if (message.contains('share_link') || message.contains('source_url')) {
      return 'A shared place needs its Google Maps link.';
    }
    return 'Could not save this place.';
  }
}
