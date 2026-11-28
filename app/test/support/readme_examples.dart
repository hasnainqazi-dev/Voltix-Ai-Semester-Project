import 'dart:convert';
import 'dart:io';

/// Reads the example JSON responses from api/README.md, so the tests use exactly
/// the responses the API documents (real responses from the demo database).
///
/// [heading] is the endpoint heading text, for example "GET /health";
/// [index] picks the n-th ```json block under that heading.
Map<String, dynamic> readmeExample(String heading, {int index = 0}) {
  final lines = _readme.split('\n');
  final start = lines.indexWhere((line) => line.startsWith('### ') && line.contains('`$heading'));
  if (start < 0) throw StateError('No "### `$heading..." heading in api/README.md');

  var found = -1;
  for (var i = start + 1; i < lines.length && !lines[i].startsWith('### '); i++) {
    if (lines[i].trim() != '```json') continue;
    found++;
    final block = StringBuffer();
    for (i++; i < lines.length && lines[i].trim() != '```'; i++) {
      block.writeln(lines[i]);
    }
    if (found == index) return jsonDecode(block.toString()) as Map<String, dynamic>;
  }
  throw StateError('Only ${found + 1} json block(s) under "$heading" in api/README.md');
}

final String _readme = File('../api/README.md').readAsStringSync();
