import 'dart:async';
import 'dart:io';

import '../models/log_entry.dart';

class LoggerService {
  final _logController = StreamController<LogEntry>.broadcast();
  final List<LogEntry> _logHistory = [];
  File? _logFile;

  Stream<LogEntry> get logStream => _logController.stream;
  List<LogEntry> get history => List.unmodifiable(_logHistory);

  void setLogFile(String path) {
    try {
      _logFile = File(path);
      if (!_logFile!.existsSync()) {
        _logFile!.createSync(recursive: true);
      }
    } catch (e) {
      // Ignore file creation errors
    }
  }

  void log(String message, {LogLevel level = LogLevel.info, int? drawId}) {
    final entry = LogEntry(
      timestamp: DateTime.now(),
      level: level,
      message: message,
      drawId: drawId,
    );

    _logHistory.add(entry);
    _logController.add(entry);

    final line = '${entry.formattedTime} ${entry.levelPrefix} ${entry.message}\n';
    print(line.trim());

    if (_logFile != null) {
      try {
        _logFile!.writeAsStringSync(line, mode: FileMode.append);
      } catch (_) {}
    }
  }

  void info(String message, {int? drawId}) => log(message, level: LogLevel.info, drawId: drawId);
  void success(String message, {int? drawId}) => log(message, level: LogLevel.success, drawId: drawId);
  void warning(String message, {int? drawId}) => log(message, level: LogLevel.warning, drawId: drawId);
  void error(String message, {int? drawId}) => log(message, level: LogLevel.error, drawId: drawId);

  void clear() {
    _logHistory.clear();
    info('Log console cleared.');
  }

  void dispose() {
    _logController.close();
  }
}
