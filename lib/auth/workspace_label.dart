/// Reads the workspace label out of a `tenant_memberships` select that
/// embeds `tenants(name, type)`. A personal workspace always uses the
/// same label. A team workspace uses its name.
String? workspaceLabelFromMemberships(List<dynamic> rows) {
  Map<String, dynamic>? personal;
  Map<String, dynamic>? any;

  for (final row in rows) {
    if (row is! Map) continue;
    final tenant = _tenantMap(row['tenants']);
    if (tenant == null) continue;
    any ??= tenant;
    if (tenant['type'] == 'personal') personal = tenant;
  }

  final tenant = personal ?? any;
  if (tenant == null) return null;
  if (tenant['type'] == 'personal') return 'Personal workspace';

  final name = tenant['name'];
  if (name is String && name.isNotEmpty) return name;
  return null;
}

Map<String, dynamic>? _tenantMap(Object? value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is List && value.isNotEmpty && value.first is Map) {
    return Map<String, dynamic>.from(value.first as Map);
  }
  return null;
}
