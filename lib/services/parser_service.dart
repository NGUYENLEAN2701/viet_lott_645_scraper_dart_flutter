import 'dart:io';
import 'package:path/path.dart' as p;
import 'logger_service.dart';
import 'lunar_calculator.dart';

class ParserService {
  final LoggerService logger;

  ParserService({required this.logger});

  String? parseContent(String content) {
    final lines = content.split('\n').map((l) => l.trim()).toList();

    final drawHeaderRegex = RegExp(r'#(\d+)\s+ngày\s+(\d{2}/\d{2}/\d{4})');
    final numbersRegex = RegExp(r'^\d{12}$');

    String? drawIdStr;
    String? drawDateStr;

    for (final line in lines) {
      final match = drawHeaderRegex.firstMatch(line);
      if (match != null) {
        drawIdStr = match.group(1);
        drawDateStr = match.group(2);
        break;
      }
    }

    if (drawIdStr == null || drawDateStr == null) {
      return null;
    }

    // Numbers string (e.g. 131627334144)
    String numbers = '';
    for (final line in lines) {
      if (numbersRegex.hasMatch(line)) {
        numbers = line;
        break;
      }
    }

    // If numbers was not found in 12-digit format, try space separated numbers e.g. "12 16 36 38 41 45"
    if (numbers.isEmpty) {
      for (final line in lines) {
        final p = line.split(' ');
        if (p.length == 6 && p.every((s) => int.tryParse(s) != null && s.length <= 2)) {
          numbers = p.map((s) => s.padLeft(2, '0')).join('');
          break;
        }
      }
    }

    String jackpotVal = '0';
    String jackpotCount = '0';
    String g1Count = '0';
    String g2Count = '0';
    String g3Count = '0';

    for (final line in lines) {
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;

      if (line.startsWith('Jackpot')) {
        jackpotCount = parts[parts.length - 2];
        jackpotVal = parts[parts.length - 1];
      } else if (line.startsWith('Giải Nhất')) {
        g1Count = parts[parts.length - 2];
      } else if (line.startsWith('Giải Nhì')) {
        g2Count = parts[parts.length - 2];
      } else if (line.startsWith('Giải Ba')) {
        g3Count = parts[parts.length - 3 >= 0 ? parts.length - 2 : parts.length - 1];
      }
    }

    // Clean dot in values
    String cleanDots(String val) => val.replaceAll('.', '');

    final formattedId = drawIdStr.padLeft(5, '0');
    final weekday = LunarCalculator.weekdayAbbr(drawDateStr);
    final lunar = LunarCalculator.lunarTag(drawDateStr);

    return '#$formattedId-$drawDateStr/$weekday/$lunar-$numbers-$jackpotVal-${cleanDots(jackpotCount)}-${cleanDots(g1Count)}-${cleanDots(g2Count)}-${cleanDots(g3Count)}';
  }

  Future<int> parseAllRawFiles({
    required String rawDirPath,
    required String outputFilePath,
  }) async {
    final rawDir = Directory(rawDirPath);
    if (!await rawDir.exists()) {
      logger.error('Raw directory does not exist: $rawDirPath');
      return 0;
    }

    logger.info('⚙️ Parsing raw files from ${rawDir.path}...');

    final files = await rawDir
        .list()
        .where((e) => e is File && e.path.endsWith('.txt'))
        .cast<File>()
        .toList();

    files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));

    final results = <String>[];
    final failed = <String>[];

    for (final file in files) {
      try {
        final content = await file.readAsString();
        final line = parseContent(content);
        if (line != null) {
          results.add(line);
        } else {
          failed.add(p.basename(file.path));
        }
      } catch (e) {
        failed.add(p.basename(file.path));
      }
    }

    results.sort();

    final outputFile = File(outputFilePath);
    if (!await outputFile.parent.exists()) {
      await outputFile.parent.create(recursive: true);
    }

    await outputFile.writeAsString('${results.join('\n')}\n');

    logger.success('🎉 Parsed ${results.length} draws -> ${outputFile.path}');
    if (failed.isNotEmpty) {
      logger.warning('⚠️ Failed to parse ${failed.length} files: ${failed.take(5).join(', ')}');
    }

    return results.length;
  }
}
