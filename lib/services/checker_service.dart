import 'dart:io';
import 'package:path/path.dart' as p;
import 'logger_service.dart';

class CheckerService {
  final LoggerService logger;

  CheckerService({required this.logger});

  Future<List<int>> checkMissingFiles({
    required int startId,
    required int endId,
    required String rawDirPath,
    required String missingFilePath,
  }) async {
    final rawDir = Directory(rawDirPath);
    if (!await rawDir.exists()) {
      await rawDir.create(recursive: true);
    }

    final minId = startId < endId ? startId : endId;
    final maxId = startId < endId ? endId : startId;

    logger.info('🔍 Checking missing/corrupted files from #$minId to #$maxId...');

    final missingIds = <int>[];

    for (int id = minId; id <= maxId; id++) {
      final file = File(p.join(rawDir.path, '$id.txt'));

      if (!await file.exists()) {
        missingIds.add(id);
      } else {
        try {
          final content = await file.readAsString();
          final trimmed = content.trim();

          if (trimmed.isEmpty) {
            logger.warning('⚠️ Empty file: $id.txt -> deleting');
            await file.delete();
            missingIds.add(id);
          } else if (trimmed.contains('bad gateway') ||
              trimmed.contains('Cloudflare') ||
              trimmed.contains('Host Error') ||
              (!trimmed.contains('Kỳ quay thưởng') && !trimmed.contains('MEGA 6/45'))) {
            logger.warning('⚠️ Corrupted content in file: $id.txt -> deleting');
            await file.delete();
            missingIds.add(id);
          }
        } catch (e) {
          logger.error('❌ Error reading file: $id.txt -> deleting');
          try {
            await file.delete();
          } catch (_) {}
          missingIds.add(id);
        }
      }
    }

    final missingFile = File(missingFilePath);
    if (missingIds.isNotEmpty) {
      logger.warning('❌ Missing/corrupted: ${missingIds.length} draw files.');
      final lines = missingIds.map((id) => id.toString().padLeft(5, '0')).join('\n');
      await missingFile.writeAsString('$lines\n');
      logger.info('📝 Wrote missing list to ${missingFile.path}');
    } else {
      logger.success('✅ All files complete! No missing files found.');
      if (await missingFile.exists()) {
        await missingFile.delete();
        logger.info('🗑️ Removed old missing.txt');
      }
    }

    return missingIds;
  }

  Future<List<int>> loadMissingIds(String missingFilePath) async {
    final file = File(missingFilePath);
    if (!await file.exists()) return [];

    final content = await file.readAsString();
    final ids = <int>[];
    for (final line in content.split('\n')) {
      final trimmed = line.trim();
      final parsed = int.tryParse(trimmed);
      if (parsed != null) {
        ids.add(parsed);
      }
    }
    return ids;
  }
}
