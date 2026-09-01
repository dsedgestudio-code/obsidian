// Forensic harness: runs the REAL ArchiveService against the live API.
import 'package:obsidian/services/archive_service.dart';

Future<void> main() async {
  final svc = ArchiveService.instance;

  for (final shelf in ArchiveShelf.values) {
    stdoutLine('--- ${shelf.label} ---');
    stdoutLine('query: ${shelf.query}');
    try {
      final films = await svc.shelf(shelf);
      stdoutLine('RESULT: ${films.length} films');
      for (final f in films.take(2)) {
        stdoutLine('   * ${f.identifier} | ${f.title} | ${f.year}');
      }
      if (films.isNotEmpty) {
        final url = await svc.streamUrl(films.first.identifier);
        stdoutLine('   stream: ${url ?? "NULL — no mp4"}');
      }
    } catch (e) {
      stdoutLine('EXCEPTION: $e');
    }
    stdoutLine('');
  }

  stdoutLine('--- search("dracula") ---');
  try {
    final r = await svc.search('dracula');
    stdoutLine('RESULT: ${r.length} films');
    for (final f in r.take(3)) {
      stdoutLine('   * ${f.identifier} | ${f.title}');
    }
  } catch (e) {
    stdoutLine('EXCEPTION: $e');
  }
}

void stdoutLine(String s) => print(s);
