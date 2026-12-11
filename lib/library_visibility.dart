import 'model.dart';

/// Keep nested boards in their parent workspace, not in library root views.
/// Missing/deleted parents are recoverable through the root without mutation.
bool libraryRootDocument(Json record, Map<String, Json> records) {
  if (record['deleted'] == true || record['trash'] == true) return false;
  if (record['kind'] == 'note') return true;
  if (record['kind'] != 'board') return false;
  final parent = records[record['parentBoard']];
  return parent == null || parent['deleted'] == true || parent['kind'] != 'board';
}
