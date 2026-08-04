import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:html/parser.dart' show parse;
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/scraper_state.dart';
import 'logger_service.dart';

class ScraperEngine {
  final LoggerService logger;

  ScraperProgress _progress = ScraperProgress();
  final _progressController = StreamController<ScraperProgress>.broadcast();

  Stream<ScraperProgress> get progressStream => _progressController.stream;
  ScraperProgress get currentProgress => _progress;

  bool _isStopRequested = false;
  bool _isPaused = false;
  Completer<void>? _pauseCompleter;

  DateTime? _startTime;
  int _initialCompleted = 0;
  Timer? _metricsTimer;

  ScraperEngine({required this.logger});

  void _updateProgress(ScraperProgress Function(ScraperProgress) update) {
    _progress = update(_progress);
    _progressController.add(_progress);
  }

  Future<void> start({
    required int startId,
    required int endId,
    int workerCount = 10,
    required String outputDirPath,
    bool skipExisting = true,
    int maxRetries = 3,
  }) async {
    if (_progress.status == ScraperStatus.running) return;

    _isStopRequested = false;
    _isPaused = false;

    // Validate inputs
    final minId = startId < endId ? startId : endId;
    final maxId = startId < endId ? endId : startId;
    final total = maxId - minId + 1;

    // Ensure output directory exists
    final outputDir = Directory(outputDirPath);
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
      logger.info('Created directory: ${outputDir.path}');
    }

    // Set up logger file
    logger.setLogFile('${outputDir.path}/scraper_run.log');

    // Create task queue
    final queue = Queue<int>();
    for (int id = minId; id <= maxId; id++) {
      queue.add(id);
    }

    // Prepare worker pool status
    final workers = List<WorkerStatus>.generate(
      workerCount,
      (index) => WorkerStatus(id: index + 1, statusMessage: 'Initialized'),
    );

    _startTime = DateTime.now();
    _initialCompleted = 0;

    _updateProgress((p) => ScraperProgress(
          status: ScraperStatus.running,
          startId: minId,
          endId: maxId,
          totalTasks: total,
          completedTasks: 0,
          successCount: 0,
          errorCount: 0,
          skippedCount: 0,
          speedPerSecond: 0.0,
          elapsedTime: Duration.zero,
          workers: workers,
        ));

    logger.info('🚀 Starting scraper with $workerCount workers for draws #$minId to #$maxId');
    logger.info('📁 Target directory: ${outputDir.absolute.path}');

    // Start speed/timer monitoring
    _startMetricsTimer();

    // Spawn workers
    final workerFutures = <Future<void>>[];
    for (int i = 0; i < workerCount; i++) {
      final workerId = i + 1;
      workerFutures.add(_workerLoop(
        workerId: workerId,
        queue: queue,
        outputDir: outputDir,
        skipExisting: skipExisting,
        maxRetries: maxRetries,
      ));
    }

    // Wait for all workers to finish
    await Future.wait(workerFutures);

    _stopMetricsTimer();

    if (_isStopRequested) {
      _updateProgress((p) => p.copyWith(status: ScraperStatus.stopped));
      logger.warning('🛑 Scraping task stopped by user.');
    } else {
      _updateProgress((p) => p.copyWith(
            status: ScraperStatus.completed,
            remainingTime: Duration.zero,
          ));
      logger.success(
        '🎉 Scraping completed! Total: ${_progress.totalTasks}, '
        'Success: ${_progress.successCount}, Skipped: ${_progress.skippedCount}, Errors: ${_progress.errorCount}',
      );
    }
  }

  static int getLatestRawId(String outputDirPath) {
    try {
      final dir = Directory(outputDirPath);
      if (!dir.existsSync()) return 0;

      int maxId = 0;
      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.txt')) {
          final filename = p.basenameWithoutExtension(entity.path);
          final id = int.tryParse(filename);
          if (id != null && id > maxId) {
            maxId = id;
          }
        }
      }
      return maxId;
    } catch (_) {
      return 0;
    }
  }

  Future<void> startWithList({
    required List<int> drawIds,
    int workerCount = 10,
    required String outputDirPath,
    int maxRetries = 3,
  }) async {
    if (_progress.status == ScraperStatus.running) return;
    if (drawIds.isEmpty) {
      logger.info('No missing draw IDs to scrape.');
      return;
    }

    _isStopRequested = false;
    _isPaused = false;

    final outputDir = Directory(outputDirPath);
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }
    logger.setLogFile('${outputDir.path}/scraper_run.log');

    final queue = Queue<int>();
    for (final id in drawIds) {
      queue.add(id);
    }

    final workers = List<WorkerStatus>.generate(
      workerCount,
      (index) => WorkerStatus(id: index + 1, statusMessage: 'Initialized'),
    );

    _startTime = DateTime.now();
    _initialCompleted = 0;

    final minId = drawIds.reduce((a, b) => a < b ? a : b);
    final maxId = drawIds.reduce((a, b) => a > b ? a : b);

    _updateProgress((p) => ScraperProgress(
          status: ScraperStatus.running,
          startId: minId,
          endId: maxId,
          totalTasks: drawIds.length,
          completedTasks: 0,
          successCount: 0,
          errorCount: 0,
          skippedCount: 0,
          speedPerSecond: 0.0,
          elapsedTime: Duration.zero,
          workers: workers,
        ));

    logger.info('🔁 Scraping ${drawIds.length} missing draws using $workerCount workers...');

    _startMetricsTimer();

    final workerFutures = <Future<void>>[];
    for (int i = 0; i < workerCount; i++) {
      workerFutures.add(_workerLoop(
        workerId: i + 1,
        queue: queue,
        outputDir: outputDir,
        skipExisting: false,
        maxRetries: maxRetries,
      ));
    }

    await Future.wait(workerFutures);
    _stopMetricsTimer();

    if (_isStopRequested) {
      _updateProgress((p) => p.copyWith(status: ScraperStatus.stopped));
      logger.warning('🛑 Missing scraper task stopped by user.');
    } else {
      _updateProgress((p) => p.copyWith(
            status: ScraperStatus.completed,
            remainingTime: Duration.zero,
          ));
      logger.success(
        '🎉 Missing scraping completed! Total: ${_progress.totalTasks}, '
        'Success: ${_progress.successCount}, Errors: ${_progress.errorCount}',
      );
    }
  }

  Future<void> _workerLoop({
    required int workerId,
    required Queue<int> queue,
    required Directory outputDir,
    required bool skipExisting,
    required int maxRetries,
  }) async {
    final client = http.Client();

    try {
      while (!_isStopRequested) {
        // Handle pause
        if (_isPaused) {
          _setWorkerStatus(workerId, isBusy: false, message: 'Paused');
          await _pauseCompleter?.future;
          if (_isStopRequested) break;
        }

        int? drawId;
        synchronizedQueue(queue, () {
          if (queue.isNotEmpty) {
            drawId = queue.removeFirst();
          }
        });

        if (drawId == null) {
          // No more tasks
          _setWorkerStatus(workerId, isBusy: false, message: 'Idle (Done)');
          break;
        }

        _setWorkerStatus(workerId, isBusy: true, drawId: drawId, message: 'Scraping #$drawId');

        final targetFile = File('${outputDir.path}/$drawId.txt');
        if (skipExisting && await targetFile.exists() && (await targetFile.length()) > 0) {
          _recordSuccess(drawId!, isSkipped: true);
          logger.info('⏩ Draw #$drawId already exists, skipping.', drawId: drawId);
          _setWorkerStatus(workerId, isBusy: false, message: 'Skipped #$drawId');
          continue;
        }

        // Fetch web page
        final formattedId = drawId.toString().padLeft(5, '0');
        final url = Uri.parse('https://vietlott.vn/vi/trung-thuong/ket-qua-trung-thuong/645?id=$formattedId&nocatche=1');

        bool success = false;
        String? errorReason;

        for (int attempt = 1; attempt <= maxRetries; attempt++) {
          if (_isStopRequested) break;

          try {
            final response = await client.get(url, headers: {
              'User-Agent':
                  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
              'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
              'Accept-Language': 'vi-VN,vi;q=0.9,en-US;q=0.8,en;q=0.7',
            }).timeout(const Duration(seconds: 15));

            if (response.statusCode == 200) {
              final document = parse(response.body);
              final cleanedText = _extractFormattedText(document);

              await targetFile.writeAsString(cleanedText);
              success = true;
              break;
            } else {
              errorReason = 'HTTP Status ${response.statusCode}';
            }
          } catch (e) {
            errorReason = e.toString();
          }

          if (attempt < maxRetries) {
            await Future.delayed(Duration(milliseconds: 500 * attempt));
          }
        }

        if (success) {
          _recordSuccess(drawId!);
          logger.success('✅ Saved draw #$drawId -> $drawId.txt', drawId: drawId);
        } else {
          _recordError(drawId!);
          logger.error('❌ Failed draw #$drawId: $errorReason', drawId: drawId);
        }

        _setWorkerStatus(workerId, isBusy: false, message: 'Idle');
      }
    } finally {
      client.close();
      _setWorkerStatus(workerId, isBusy: false, message: 'Stopped');
    }
  }

  void synchronizedQueue(Queue<int> queue, void Function() action) {
    action();
  }

  void _setWorkerStatus(int workerId, {required bool isBusy, int? drawId, required String message}) {
    final updatedWorkers = _progress.workers.map((w) {
      if (w.id == workerId) {
        return w.copyWith(isBusy: isBusy, currentDrawId: drawId, statusMessage: message);
      }
      return w;
    }).toList();

    _updateProgress((p) => p.copyWith(workers: updatedWorkers));
  }

  void _recordSuccess(int drawId, {bool isSkipped = false}) {
    _updateProgress((p) => p.copyWith(
          completedTasks: p.completedTasks + 1,
          successCount: p.successCount + (isSkipped ? 0 : 1),
          skippedCount: p.skippedCount + (isSkipped ? 1 : 0),
        ));
  }

  void _recordError(int drawId) {
    _updateProgress((p) => p.copyWith(
          completedTasks: p.completedTasks + 1,
          errorCount: p.errorCount + 1,
        ));
  }

  void pause() {
    if (_progress.status == ScraperStatus.running && !_isPaused) {
      _isPaused = true;
      _pauseCompleter = Completer<void>();
      _updateProgress((p) => p.copyWith(status: ScraperStatus.paused));
      logger.warning('⏸️ Scraping paused.');
    }
  }

  void resume() {
    if (_progress.status == ScraperStatus.paused && _isPaused) {
      _isPaused = false;
      _pauseCompleter?.complete();
      _pauseCompleter = null;
      _updateProgress((p) => p.copyWith(status: ScraperStatus.running));
      logger.info('▶️ Scraping resumed.');
    }
  }

  void stop() {
    if (_progress.status == ScraperStatus.running || _progress.status == ScraperStatus.paused) {
      _isStopRequested = true;
      if (_isPaused) {
        resume();
      }
    }
  }

  void _startMetricsTimer() {
    _stopMetricsTimer();
    _metricsTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (_startTime == null || _progress.status != ScraperStatus.running) return;

      final elapsed = DateTime.now().difference(_startTime!);
      final elapsedSec = elapsed.inMilliseconds / 1000.0;
      final done = _progress.completedTasks - _initialCompleted;
      final speed = elapsedSec > 0 ? (done / elapsedSec) : 0.0;

      final remainingTasks = _progress.totalTasks - _progress.completedTasks;
      Duration? remTime;
      if (speed > 0 && remainingTasks > 0) {
        final remSec = (remainingTasks / speed).round();
        remTime = Duration(seconds: remSec);
      } else if (remainingTasks == 0) {
        remTime = Duration.zero;
      }

      _updateProgress((p) => p.copyWith(
            elapsedTime: elapsed,
            speedPerSecond: speed,
            remainingTime: remTime,
          ));
    });
  }

  void _stopMetricsTimer() {
    _metricsTimer?.cancel();
    _metricsTimer = null;
  }

  void dispose() {
    _stopMetricsTimer();
    _progressController.close();
  }

  String _extractFormattedText(dynamic document) {
    final buffer = StringBuffer();

    // Remove unwanted non-content elements
    document.querySelectorAll('script, style, noscript, iframe').forEach((e) => e.remove());

    final bodyNode = document.body ?? document.documentElement;
    if (bodyNode == null) return '';

    void traverse(dynamic node) {
      if (node.nodeType == 3) {
        final text = node.text.replaceAll('\r', '').replaceAll('\t', ' ').trim();
        if (text.isNotEmpty) {
          buffer.write('$text ');
        }
      } else if (node.nodeType == 1) {
        final tag = node.localName?.toLowerCase();

        final isBlock = ['div', 'p', 'tr', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'li', 'br', 'table', 'section', 'article'].contains(tag);
        if (isBlock) {
          buffer.writeln();
        }

        for (final child in node.nodes) {
          traverse(child);
        }

        if (isBlock) {
          buffer.writeln();
        }
      }
    }

    traverse(bodyNode);

    final lines = buffer.toString().split('\n');
    final cleanedLines = <String>[];
    for (var line in lines) {
      final cleaned = line.replaceAll('\t', ' ').replaceAll(RegExp(r' {2,}'), ' ').trim();
      if (cleaned.isNotEmpty) {
        if (cleaned.startsWith('.2') && cleaned.contains('NO CATCHE')) continue;
        cleanedLines.add(cleaned);
      }
    }

    return cleanedLines.join('\n');
  }
}
