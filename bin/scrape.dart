import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:viet_lott_645_scraper/services/checker_service.dart';
import 'package:viet_lott_645_scraper/services/logger_service.dart';
import 'package:viet_lott_645_scraper/services/parser_service.dart';
import 'package:viet_lott_645_scraper/services/scraper_engine.dart';

Future<void> main(List<String> args) async {
  final command = args.isNotEmpty ? args[0] : 'scraper';

  int startId = 1;
  int endId = 1544;
  int workers = 10;
  String outputDir = 'vietlott_645_raw';

  for (final arg in args) {
    if (arg.startsWith('--start=')) {
      startId = int.tryParse(arg.split('=')[1]) ?? startId;
    } else if (arg.startsWith('--end=')) {
      endId = int.tryParse(arg.split('=')[1]) ?? endId;
    } else if (arg.startsWith('--workers=')) {
      workers = int.tryParse(arg.split('=')[1]) ?? workers;
    } else if (arg.startsWith('--out=')) {
      outputDir = arg.split('=')[1];
    } else if (arg == '--help' || arg == '-h') {
      print('Vietlott 6/45 Web Scraper & Data Tool CLI');
      print('Commands:');
      print('  scraper [--start=1] [--end=1544] [--workers=10] [--out=vietlott_645_raw]');
      print('  checker [--start=1] [--end=1544] [--out=vietlott_645_raw]');
      print('  missing [--workers=10] [--out=vietlott_645_raw]');
      print('  parser  [--out=vietlott_645_raw]');
      exit(0);
    }
  }

  final logger = LoggerService();
  final engine = ScraperEngine(logger: logger);
  final checker = CheckerService(logger: logger);
  final parser = ParserService(logger: logger);

  final rawPath = outputDir;
  final parentDir = Directory(rawPath).parent.path;
  final missingPath = p.join(parentDir, 'missing.txt');
  final databasePath = p.join(parentDir, 'vietlott_6-45.txt');

  if (command == 'checker') {
    await checker.checkMissingFiles(
      startId: startId,
      endId: endId,
      rawDirPath: rawPath,
      missingFilePath: missingPath,
    );
  } else if (command == 'parser') {
    await parser.parseAllRawFiles(
      rawDirPath: rawPath,
      outputFilePath: databasePath,
    );
  } else if (command == 'missing') {
    var missing = await checker.loadMissingIds(missingPath);
    if (missing.isEmpty) {
      missing = await checker.checkMissingFiles(
        startId: startId,
        endId: endId,
        rawDirPath: rawPath,
        missingFilePath: missingPath,
      );
    }
    await engine.startWithList(
      drawIds: missing,
      workerCount: workers,
      outputDirPath: rawPath,
    );
  } else {
    await engine.start(
      startId: startId,
      endId: endId,
      workerCount: workers,
      outputDirPath: rawPath,
      skipExisting: true,
    );
  }

  exit(0);
}
