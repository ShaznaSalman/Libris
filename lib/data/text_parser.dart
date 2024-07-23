// Turns a Project Gutenberg plain-text file into paragraphs and chapters
// that the reader can lay out.

class Paragraph {
  const Paragraph(
    this.text, {
    this.isHeading = false,
    this.preformatted = false,
  });

  final String text;
  final bool isHeading;

  /// Verse, letters' address blocks, tables… keep their line breaks.
  final bool preformatted;
}

class Chapter {
  const Chapter(this.title, this.paragraph);
  final String title;
  final int paragraph;
}

class ParsedBook {
  const ParsedBook(this.paragraphs, this.chapters);
  final List<Paragraph> paragraphs;
  final List<Chapter> chapters;
}

final _start = RegExp(
  r'^\*{3}\s*START OF (THE|THIS) PROJECT GUTENBERG E-?BOOK.*$',
  multiLine: true,
  caseSensitive: false,
);
final _end = RegExp(
  r'^\*{3}\s*END OF (THE|THIS) PROJECT GUTENBERG E-?BOOK',
  multiLine: true,
  caseSensitive: false,
);
final _oldEnd = RegExp(
  r"^\s*End of (the )?Project Gutenberg'?s?",
  multiLine: true,
  caseSensitive: false,
);
final _producedBy = RegExp(
  r'^(Produced by|Transcribed from|E-?text prepared by)',
  caseSensitive: false,
);
final _heading = RegExp(
  r'^(CHAPTER|Chapter|BOOK|Book|PART|Part|VOLUME|Volume|ACT|Act|SCENE|Scene|'
  r'LETTER|Letter|STAVE|Stave|CANTO|Canto|PREFACE|Preface|PROLOGUE|Prologue|'
  r'EPILOGUE|Epilogue|INTRODUCTION|Introduction|CONCLUSION|Conclusion|'
  r'APPENDIX|Appendix)\b',
);

/// "XII." alone, or "II. THE RED-HEADED LEAGUE" (an all-caps title).
final _credit = RegExp(
  r'project gutenberg|gutenberg\.org|pgdp\.net|distributed proofread|^(produced by|e-?text prepared by|transcribed from)',
  caseSensitive: false,
);
final _roman = RegExp(r'^[IVXLC]+\.?(\s+[^a-z]{2,})?$');

/// Removes the Project Gutenberg licence header and footer, leaving only the
/// work itself.
String stripGutenbergBoilerplate(String raw) {
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  if (text.startsWith('﻿')) text = text.substring(1);

  final start = _start.firstMatch(text);
  if (start != null) text = text.substring(start.end);

  final end = _end.firstMatch(text);
  if (end != null) text = text.substring(0, end.start);

  final oldEnd = _oldEnd.allMatches(text).lastOrNull;
  if (oldEnd != null && oldEnd.start > text.length * 0.8) {
    text = text.substring(0, oldEnd.start);
  }
  return text.trim();
}

/// Splits cleaned text into paragraphs. Gutenberg hard-wraps lines at ~70
/// characters, so ordinary paragraphs are re-joined; blocks made mostly of
/// short lines (poetry, addresses) keep their line breaks.
ParsedBook parseBook(String cleaned) {
  final paragraphs = <Paragraph>[];
  for (final block in cleaned.split(RegExp(r'\n[ \t]*\n'))) {
    final lines = [
      for (final l in block.split('\n'))
        if (l.trim().isNotEmpty) l.trimRight(),
    ];
    if (lines.isEmpty) continue;

    final first = lines.first.trim();
    if (paragraphs.isEmpty && _producedBy.hasMatch(first)) continue;

    final short = lines.where((l) => l.trim().length < 55).length;
    final indented = lines.where((l) => l.startsWith('  ')).length;
    final preformatted =
        lines.length >= 2 &&
        (short / lines.length >= 0.6 || indented / lines.length >= 0.6);

    final text = preformatted
        ? lines.map((l) => l.trim()).join('\n')
        : lines
              .map((l) => l.trim())
              .join(' ')
              .replaceAll(RegExp(r' {2,}'), ' ');

    final isHeading =
        lines.length <= 2 &&
        text.length <= 80 &&
        (_heading.hasMatch(first) || _roman.hasMatch(first));

    paragraphs.add(
      Paragraph(
        text,
        isHeading: isHeading,
        preformatted: preformatted && !isHeading,
      ),
    );
  }

  // Volunteer credits and source notices ("Produced by … Distributed
  // Proofreading Team", links to the source site) sit near the start or end
  // of a text; they aren't part of the work.
  const edge = 30;
  for (var i = paragraphs.length - 1; i >= 0; i--) {
    if (i >= edge && i < paragraphs.length - edge) continue;
    if (_credit.hasMatch(paragraphs[i].text)) paragraphs.removeAt(i);
  }

  // Three or more headings in a row are a table of contents, not chapter
  // starts: keep only the last of the run (which is usually the first real
  // chapter, since body text follows it). Two in a row — "BOOK ONE" then
  // "CHAPTER I", or a story title then section "I." — are both real.
  final chapters = <Chapter>[];
  var i = 0;
  while (i < paragraphs.length) {
    if (!paragraphs[i].isHeading) {
      i++;
      continue;
    }
    var end = i;
    while (end + 1 < paragraphs.length && paragraphs[end + 1].isHeading) {
      end++;
    }
    final runStart = end - i + 1 >= 3 ? end : i;
    for (var k = runStart; k <= end; k++) {
      chapters.add(Chapter(_chapterTitle(paragraphs[k].text), k));
    }
    i = end + 1;
  }

  return ParsedBook(paragraphs, chapters);
}

String _chapterTitle(String heading) =>
    heading.replaceAll('\n', ' — ').replaceAll(RegExp(r'^\[|\]$'), '').trim();
