import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/log_entry.dart';
import '../models/scraper_state.dart';
import '../services/checker_service.dart';
import '../services/logger_service.dart';
import '../services/parser_service.dart';
import '../services/scraper_engine.dart';

class ScraperDashboard extends StatefulWidget {
  const ScraperDashboard({super.key});

  @override
  State<ScraperDashboard> createState() => _ScraperDashboardState();
}

class _ScraperDashboardState extends State<ScraperDashboard> {
  late final LoggerService _logger;
  late final ScraperEngine _engine;
  late final CheckerService _checkerService;
  late final ParserService _parserService;

  StreamSubscription<ScraperProgress>? _progressSub;
  StreamSubscription<LogEntry>? _logSub;

  final TextEditingController _startIdController = TextEditingController(text: '1');
  final TextEditingController _endIdController = TextEditingController(text: '1544');
  final TextEditingController _outputDirController = TextEditingController(text: 'vietlott_645_raw');
  final ScrollController _logScrollController = ScrollController();

  double _workerCount = 10;
  bool _skipExisting = true;
  bool _autoScrollLogs = true;
  LogLevel? _logFilter;

  ScraperProgress _progress = ScraperProgress();
  List<LogEntry> _displayedLogs = [];

  @override
  void initState() {
    super.initState();
    _logger = LoggerService();
    _engine = ScraperEngine(logger: _logger);
    _checkerService = CheckerService(logger: _logger);
    _parserService = ParserService(logger: _logger);

    _initDefaultDirectory();

    _progressSub = _engine.progressStream.listen((progress) {
      if (mounted) {
        setState(() {
          _progress = progress;
        });
      }
    });

    _logSub = _logger.logStream.listen((entry) {
      if (mounted) {
        setState(() {
          _updateFilteredLogs();
        });
        if (_autoScrollLogs) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (_logScrollController.hasClients) {
              _logScrollController.animateTo(
                _logScrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              );
            }
          });
        }
      }
    });

    _logger.info('Vietlott 6/45 Web Scraper Dashboard initialized.');
    _logger.info('Features loaded: Worker Pool Scraper, Missing Checker, Raw Parser (vietlott_6-45.txt).');
  }

  Future<void> _initDefaultDirectory() async {
    try {
      final currentDir = Directory.current.path;
      final defaultPath = p.join(currentDir, 'vietlott_645_raw');
      setState(() {
        _outputDirController.text = defaultPath;
      });
      _autoDetectLatestEndId();
    } catch (_) {}
  }

  void _autoDetectLatestEndId() {
    final path = _outputDirController.text.trim();
    final latestId = ScraperEngine.getLatestRawId(path);
    if (latestId > 0) {
      setState(() {
        _endIdController.text = latestId.toString();
      });
      _logger.info('Auto-detected latest raw draw ID: #$latestId');
    }
  }

  void _updateFilteredLogs() {
    if (_logFilter == null) {
      _displayedLogs = List.from(_logger.history);
    } else {
      _displayedLogs = _logger.history.where((l) => l.level == _logFilter).toList();
    }
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    _logSub?.cancel();
    _engine.dispose();
    _logger.dispose();
    _startIdController.dispose();
    _endIdController.dispose();
    _outputDirController.dispose();
    _logScrollController.dispose();
    super.dispose();
  }

  void _onStart() {
    final startId = int.tryParse(_startIdController.text) ?? 1;
    final endId = int.tryParse(_endIdController.text) ?? 1544;
    final outputDir = _outputDirController.text.trim();

    if (outputDir.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please specify a valid output directory.')),
      );
      return;
    }

    _engine.start(
      startId: startId,
      endId: endId,
      workerCount: _workerCount.toInt(),
      outputDirPath: outputDir,
      skipExisting: _skipExisting,
    );
  }

  Future<void> _onRunChecker() async {
    final startId = int.tryParse(_startIdController.text) ?? 1;
    final endId = int.tryParse(_endIdController.text) ?? 1544;
    final rawDir = _outputDirController.text.trim();
    final missingPath = p.join(Directory(rawDir).parent.path, 'missing.txt');

    final missing = await _checkerService.checkMissingFiles(
      startId: startId,
      endId: endId,
      rawDirPath: rawDir,
      missingFilePath: missingPath,
    );

    if (mounted && missing.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scanned: Found ${missing.length} missing files in missing.txt')),
      );
    }
  }

  Future<void> _onScrapeMissing() async {
    final rawDir = _outputDirController.text.trim();
    final missingPath = p.join(Directory(rawDir).parent.path, 'missing.txt');

    var missing = await _checkerService.loadMissingIds(missingPath);

    if (missing.isEmpty) {
      final startId = int.tryParse(_startIdController.text) ?? 1;
      final endId = int.tryParse(_endIdController.text) ?? 1544;
      missing = await _checkerService.checkMissingFiles(
        startId: startId,
        endId: endId,
        rawDirPath: rawDir,
        missingFilePath: missingPath,
      );
    }

    if (missing.isEmpty) {
      _logger.info('No missing files to scrape.');
      return;
    }

    _engine.startWithList(
      drawIds: missing,
      workerCount: _workerCount.toInt(),
      outputDirPath: rawDir,
    );
  }

  Future<void> _onRunParser() async {
    final rawDir = _outputDirController.text.trim();
    final parentDir = Directory(rawDir).parent.path;
    final outputFile = p.join(parentDir, 'vietlott_6-45.txt');

    final count = await _parserService.parseAllRawFiles(
      rawDirPath: rawDir,
      outputFilePath: outputFile,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Parsed $count draws -> vietlott_6-45.txt')),
      );
    }
  }

  void _onPauseResume() {
    if (_progress.status == ScraperStatus.running) {
      _engine.pause();
    } else if (_progress.status == ScraperStatus.paused) {
      _engine.resume();
    }
  }

  void _onStop() {
    _engine.stop();
  }

  Future<void> _openOutputFolder() async {
    final path = _outputDirController.text.trim();
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    if (Platform.isWindows) {
      Process.run('explorer.exe', [dir.path]);
    } else if (Platform.isMacOS) {
      Process.run('open', [dir.path]);
    } else if (Platform.isLinux) {
      Process.run('xdg-open', [dir.path]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRunning = _progress.status == ScraperStatus.running;
    final isPaused = _progress.status == ScraperStatus.paused;
    final isWorking = isRunning || isPaused;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 2,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.download_for_offline, color: Colors.redAccent, size: 28),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Vietlott Mega 6/45 Data Tool',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                Text(
                  'Scraper • Checker • Parser • Database Tool',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ],
        ),
        actions: [
          _buildStatusBadge(_progress.status),
          const SizedBox(width: 16),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 850;

          final sidebar = SizedBox(
            width: isNarrow ? double.infinity : 380,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionTitle('Cấu Hình Dữ Liệu', Icons.settings),
                  const SizedBox(height: 12),
                  _buildConfigCard(isWorking),
                  const SizedBox(height: 20),
                  _buildSectionTitle('Bảng Chức Năng', Icons.grid_view),
                  const SizedBox(height: 12),
                  _buildControlPanel(isWorking, isRunning, isPaused),
                  const SizedBox(height: 20),
                  _buildSectionTitle('Worker Pool (${_workerCount.toInt()} Active)', Icons.memory),
                  const SizedBox(height: 12),
                  _buildWorkerGrid(),
                ],
              ),
            ),
          );

          final mainPanel = Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildMetricsSection(),
                const SizedBox(height: 16),
                Expanded(child: _buildLogConsole()),
              ],
            ),
          );

          if (isNarrow) {
            return SingleChildScrollView(
              child: Column(
                children: [
                  sidebar,
                  SizedBox(height: 500, child: mainPanel),
                ],
              ),
            );
          }

          return Row(
            children: [
              sidebar,
              const VerticalDivider(width: 1, color: Color(0xFF334155)),
              Expanded(child: mainPanel),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF38BDF8)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadge(ScraperStatus status) {
    Color color;
    String label;
    IconData icon;

    switch (status) {
      case ScraperStatus.idle:
        color = Colors.grey;
        label = 'IDLE';
        icon = Icons.pause_circle_outline;
        break;
      case ScraperStatus.running:
        color = Colors.greenAccent;
        label = 'RUNNING';
        icon = Icons.sync;
        break;
      case ScraperStatus.paused:
        color = Colors.amber;
        label = 'PAUSED';
        icon = Icons.pause;
        break;
      case ScraperStatus.stopped:
        color = Colors.redAccent;
        label = 'STOPPED';
        icon = Icons.stop_circle;
        break;
      case ScraperStatus.completed:
        color = Colors.lightBlueAccent;
        label = 'COMPLETED';
        icon = Icons.check_circle;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color, width: 1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildConfigCard(bool isWorking) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _startIdController,
                  enabled: !isWorking,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDecoration('Start ID', 'e.g. 1'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _endIdController,
                  enabled: !isWorking,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.white),
                  decoration: _inputDecoration('End ID', 'e.g. 1544'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Worker Pool: ${_workerCount.toInt()} Workers',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          Slider(
            value: _workerCount,
            min: 1,
            max: 20,
            divisions: 19,
            activeColor: const Color(0xFF38BDF8),
            inactiveColor: const Color(0xFF334155),
            label: '${_workerCount.toInt()} workers',
            onChanged: isWorking
                ? null
                : (val) {
                    setState(() {
                      _workerCount = val;
                    });
                  },
          ),
          TextField(
            controller: _outputDirController,
            enabled: !isWorking,
            style: const TextStyle(color: Colors.white, fontSize: 12),
            onChanged: (_) => _autoDetectLatestEndId(),
            decoration: _inputDecoration('Raw Directory', 'Path to save raw files'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Checkbox(
                value: _skipExisting,
                activeColor: const Color(0xFF38BDF8),
                onChanged: isWorking
                    ? null
                    : (val) {
                        setState(() {
                          _skipExisting = val ?? true;
                        });
                      },
              ),
              const Expanded(
                child: Text(
                  'Skip existing raw files',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label, String hint) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Color(0xFF94A3B8)),
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF64748B)),
      filled: true,
      fillColor: const Color(0xFF0F172A),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF334155)),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF1E293B)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Color(0xFF38BDF8)),
      ),
    );
  }

  Widget _buildControlPanel(bool isWorking, bool isRunning, bool isPaused) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isWorking ? null : _onStart,
                  icon: const Icon(Icons.rocket_launch, size: 16),
                  label: const Text('🚀 Scraper'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.withValues(alpha: 0.2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isWorking ? null : _onScrapeMissing,
                  icon: const Icon(Icons.replay, size: 16),
                  label: const Text('🔁 Cào Bù'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.withValues(alpha: 0.2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isWorking ? null : _onRunChecker,
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('🔍 Checker'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF38BDF8),
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: Colors.grey.withValues(alpha: 0.2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isWorking ? null : _onRunParser,
                  icon: const Icon(Icons.auto_fix_high, size: 16),
                  label: const Text('⚙️ Parser'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.purpleAccent.shade400,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.withValues(alpha: 0.2),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isWorking ? _onPauseResume : null,
                  icon: Icon(isPaused ? Icons.play_arrow : Icons.pause, size: 16),
                  label: Text(isPaused ? 'Resume' : 'Pause'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.amber.shade700,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.withValues(alpha: 0.2),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isWorking ? _onStop : null,
                  icon: const Icon(Icons.stop, color: Colors.redAccent, size: 16),
                  label: const Text('Stop', style: TextStyle(color: Colors.redAccent)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openOutputFolder,
                  icon: const Icon(Icons.folder_open, color: Color(0xFF38BDF8), size: 16),
                  label: const Text('Folder', style: TextStyle(color: Color(0xFF38BDF8))),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF38BDF8)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkerGrid() {
    final workers = _progress.workers;
    if (workers.isEmpty) {
      return Container(
        height: 100,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF334155)),
        ),
        child: const Text('Worker pool ready.', style: TextStyle(color: Colors.grey)),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: workers.map((w) {
          final isBusy = w.isBusy;
          final color = isBusy ? const Color(0xFF38BDF8) : Colors.grey;

          return Container(
            width: 155,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isBusy ? color.withValues(alpha: 0.15) : const Color(0xFF0F172A),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: color.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: color,
                  child: Text(
                    'W${w.id}',
                    style: const TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        w.isBusy ? '#${w.currentDrawId}' : 'Idle',
                        style: TextStyle(
                          color: isBusy ? Colors.white : Colors.grey,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        w.statusMessage,
                        style: const TextStyle(color: Colors.grey, fontSize: 10),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMetricsSection() {
    final pct = (_progress.progressPercentage * 100).toStringAsFixed(1);
    final elapsedSec = _progress.elapsedTime.inSeconds;
    final remainingSec = _progress.remainingTime?.inSeconds;

    final elapsedStr = '${(elapsedSec ~/ 60).toString().padLeft(2, '0')}:${(elapsedSec % 60).toString().padLeft(2, '0')}';
    final remainingStr = remainingSec != null
        ? '${(remainingSec ~/ 60).toString().padLeft(2, '0')}:${(remainingSec % 60).toString().padLeft(2, '0')}'
        : '--:--';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Overall Progress: $pct%',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
              ),
              Text(
                'Speed: ${_progress.speedPerSecond.toStringAsFixed(1)} p/s',
                style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _progress.progressPercentage,
              minHeight: 12,
              backgroundColor: const Color(0xFF0F172A),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF38BDF8)),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 620;
              final cards = [
                _buildMetricCard('Completed / Total', '${_progress.completedTasks} / ${_progress.totalTasks}', Icons.numbers, Colors.blue),
                _buildMetricCard('Success / Skipped', '${_progress.successCount} / ${_progress.skippedCount}', Icons.check_circle, Colors.green),
                _buildMetricCard('Failed Errors', '${_progress.errorCount}', Icons.error, Colors.redAccent),
                _buildMetricCard('Elapsed / Remaining', '$elapsedStr / $remainingStr', Icons.timer, Colors.amber),
              ];

              if (isNarrow) {
                return Column(
                  children: [
                    Row(children: [Expanded(child: cards[0]), const SizedBox(width: 8), Expanded(child: cards[1])]),
                    const SizedBox(height: 8),
                    Row(children: [Expanded(child: cards[2]), const SizedBox(width: 8), Expanded(child: cards[3])]),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[1]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[2]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[3]),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(color: Colors.grey, fontSize: 10), overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogConsole() {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF020617),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF334155)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFF1E293B),
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Row(
              children: [
                const Icon(Icons.terminal, color: Color(0xFF38BDF8), size: 18),
                const SizedBox(width: 8),
                const Text(
                  'Execution Logs',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        _buildFilterChip('All', null),
                        const SizedBox(width: 4),
                        _buildFilterChip('Info', LogLevel.info),
                        const SizedBox(width: 4),
                        _buildFilterChip('Success', LogLevel.success),
                        const SizedBox(width: 4),
                        _buildFilterChip('Warn', LogLevel.warning),
                        const SizedBox(width: 4),
                        _buildFilterChip('Error', LogLevel.error),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(_autoScrollLogs ? Icons.vertical_align_bottom : Icons.pause, size: 16),
                  color: _autoScrollLogs ? const Color(0xFF38BDF8) : Colors.grey,
                  tooltip: 'Toggle Auto-scroll',
                  onPressed: () {
                    setState(() {
                      _autoScrollLogs = !_autoScrollLogs;
                    });
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 16, color: Colors.grey),
                  tooltip: 'Copy Logs',
                  onPressed: () {
                    final text = _logger.history.map((l) => '${l.formattedTime} ${l.levelPrefix} ${l.message}').join('\n');
                    Clipboard.setData(ClipboardData(text: text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Logs copied to clipboard.')),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_sweep, size: 16, color: Colors.grey),
                  tooltip: 'Clear Console',
                  onPressed: () {
                    setState(() {
                      _logger.clear();
                      _updateFilteredLogs();
                    });
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _logScrollController,
              padding: const EdgeInsets.all(12),
              itemCount: _displayedLogs.length,
              itemBuilder: (context, index) {
                final log = _displayedLogs[index];
                Color color;
                switch (log.level) {
                  case LogLevel.info:
                    color = const Color(0xFF38BDF8);
                    break;
                  case LogLevel.success:
                    color = Colors.lightGreenAccent;
                    break;
                  case LogLevel.warning:
                    color = Colors.amberAccent;
                    break;
                  case LogLevel.error:
                    color = Colors.redAccent;
                    break;
                }

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: RichText(
                    text: TextSpan(
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      children: [
                        TextSpan(
                          text: '${log.formattedTime} ',
                          style: const TextStyle(color: Colors.grey),
                        ),
                        TextSpan(
                          text: '${log.levelPrefix} ',
                          style: TextStyle(color: color, fontWeight: FontWeight.bold),
                        ),
                        TextSpan(
                          text: log.message,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, LogLevel? level) {
    final selected = _logFilter == level;
    return InkWell(
      onTap: () {
        setState(() {
          _logFilter = level;
          _updateFilteredLogs();
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF38BDF8) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: selected ? const Color(0xFF38BDF8) : const Color(0xFF334155)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.grey,
            fontSize: 11,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
