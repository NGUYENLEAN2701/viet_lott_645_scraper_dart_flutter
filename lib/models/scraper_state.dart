enum ScraperStatus { idle, running, paused, stopped, completed }

class WorkerStatus {
  final int id;
  final bool isBusy;
  final int? currentDrawId;
  final String statusMessage;

  WorkerStatus({
    required this.id,
    this.isBusy = false,
    this.currentDrawId,
    this.statusMessage = 'Idle',
  });

  WorkerStatus copyWith({
    bool? isBusy,
    int? currentDrawId,
    String? statusMessage,
  }) {
    return WorkerStatus(
      id: id,
      isBusy: isBusy ?? this.isBusy,
      currentDrawId: currentDrawId ?? this.currentDrawId,
      statusMessage: statusMessage ?? this.statusMessage,
    );
  }
}

class ScraperProgress {
  final ScraperStatus status;
  final int startId;
  final int endId;
  final int totalTasks;
  final int completedTasks;
  final int successCount;
  final int errorCount;
  final int skippedCount;
  final double speedPerSecond;
  final Duration elapsedTime;
  final Duration? remainingTime;
  final List<WorkerStatus> workers;

  ScraperProgress({
    this.status = ScraperStatus.idle,
    this.startId = 1,
    this.endId = 1544,
    this.totalTasks = 0,
    this.completedTasks = 0,
    this.successCount = 0,
    this.errorCount = 0,
    this.skippedCount = 0,
    this.speedPerSecond = 0.0,
    this.elapsedTime = Duration.zero,
    this.remainingTime,
    this.workers = const [],
  });

  double get progressPercentage {
    if (totalTasks == 0) return 0.0;
    return (completedTasks / totalTasks).clamp(0.0, 1.0);
  }

  ScraperProgress copyWith({
    ScraperStatus? status,
    int? startId,
    int? endId,
    int? totalTasks,
    int? completedTasks,
    int? successCount,
    int? errorCount,
    int? skippedCount,
    double? speedPerSecond,
    Duration? elapsedTime,
    Duration? remainingTime,
    List<WorkerStatus>? workers,
  }) {
    return ScraperProgress(
      status: status ?? this.status,
      startId: startId ?? this.startId,
      endId: endId ?? this.endId,
      totalTasks: totalTasks ?? this.totalTasks,
      completedTasks: completedTasks ?? this.completedTasks,
      successCount: successCount ?? this.successCount,
      errorCount: errorCount ?? this.errorCount,
      skippedCount: skippedCount ?? this.skippedCount,
      speedPerSecond: speedPerSecond ?? this.speedPerSecond,
      elapsedTime: elapsedTime ?? this.elapsedTime,
      remainingTime: remainingTime ?? this.remainingTime,
      workers: workers ?? this.workers,
    );
  }
}
