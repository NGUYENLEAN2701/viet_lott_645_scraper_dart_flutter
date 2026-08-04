enum LogLevel { info, success, warning, error }

class LogEntry {
  final DateTime timestamp;
  final LogLevel level;
  final String message;
  final int? drawId;

  LogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
    this.drawId,
  });

  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }

  String get levelPrefix {
    switch (level) {
      case LogLevel.info:
        return '[INFO]';
      case LogLevel.success:
        return '[SUCCESS]';
      case LogLevel.warning:
        return '[WARN]';
      case LogLevel.error:
        return '[ERROR]';
    }
  }
}
