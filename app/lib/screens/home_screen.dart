import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/app_theme.dart';
import '../core/formatters.dart';
import '../models/sale.dart';
import '../models/shop_settings.dart';
import '../services/audio_recorder_service.dart';
import '../services/sales_repository.dart';
import '../services/voice_sale_api.dart';
import '../widgets/edit_sale_dialog.dart';
import '../widgets/hold_to_talk_button.dart';
import '../widgets/sale_tile.dart';
import '../widgets/shop_settings_form.dart';
import '../widgets/summary_card.dart';
import '../widgets/transcript_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  final ShopSettings settings;
  final Future<void> Function(ShopSettings settings) onSettingsChanged;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final SalesRepository _repository = SalesRepository();
  final VoiceSaleApi _api = VoiceSaleApi();
  final AudioRecorderService _recorder = AudioRecorderService();

  late ShopSettings _settings;
  StreamSubscription<List<Sale>>? _subscription;
  Timer? _feedTimeout;
  Timer? _maxDurationTimer;
  Timer? _midnightTimer;

  List<Sale> _sales = const [];
  bool _loading = true;
  String? _feedError;

  bool _preparing = false;
  bool _recording = false;
  bool _uploading = false;
  bool _pressActive = false;
  DateTime? _recordStartedAt;
  String? _pendingPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _settings = widget.settings;
    unawaited(_recorder.cleanupOldRecordings());
    _listenToFeed(initial: true);
    _scheduleMidnightRefresh();
  }

  /// At 00:00 the "today" filter must move to the new day, so re-subscribe to
  /// the live feed with a fresh start-of-day boundary.
  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final delay = tomorrow.difference(now) + const Duration(seconds: 2);
    _midnightTimer = Timer(delay, () {
      if (!mounted) {
        return;
      }
      _listenToFeed();
      _scheduleMidnightRefresh();
    });
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _settings = widget.settings;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_uploading && !_recording) {
      _listenToFeed();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_subscription?.cancel());
    _feedTimeout?.cancel();
    _maxDurationTimer?.cancel();
    _midnightTimer?.cancel();
    _api.dispose();
    unawaited(_recorder.dispose());
    super.dispose();
  }

  List<Sale> get _todaySales =>
      _sales.where((sale) => sale.isToday).toList(growable: false);

  void _listenToFeed({bool initial = false}) {
    unawaited(_subscription?.cancel());
    _feedTimeout?.cancel();

    if (!initial && mounted) {
      setState(() {
        _feedError = null;
        _loading = _sales.isEmpty;
      });
    }

    _subscription = _repository.watchToday().listen(
      _onFeedData,
      onError: _onFeedError,
      onDone: _onFeedDone,
    );

    _feedTimeout = Timer(const Duration(seconds: 15), () {
      if (!mounted || !_loading) {
        return;
      }
      setState(() {
        _loading = false;
        _feedError = 'Could not connect to the live feed.';
      });
    });
  }

  void _onFeedData(List<Sale> sales) {
    if (!mounted) {
      return;
    }
    _feedTimeout?.cancel();
    setState(() {
      _sales = sales;
      _loading = false;
      _feedError = null;
    });
  }

  void _onFeedError(Object error) {
    if (!mounted) {
      return;
    }
    _feedTimeout?.cancel();
    setState(() {
      _loading = false;
      _feedError = 'Live feed disconnected. Check your connection.';
    });
  }

  void _onFeedDone() {
    if (!mounted || _feedError != null) {
      return;
    }
    _feedTimeout?.cancel();
    setState(() {
      _loading = false;
      _feedError = 'Live feed disconnected. Tap retry.';
    });
  }

  Future<void> _refreshFeed() async {
    try {
      final sales = await _repository.fetchToday();
      if (!mounted) {
        return;
      }
      setState(() {
        _sales = sales;
        _loading = false;
        _feedError = null;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      if (_sales.isEmpty) {
        setState(() {
          _loading = false;
          _feedError = 'Could not load today’s sales. Check your connection.';
        });
      } else {
        _notify('Could not refresh the feed.', isError: true);
      }
    }
  }

  Future<void> _handlePressStart() async {
    if (_preparing || _recording || _uploading) {
      return;
    }

    _pressActive = true;
    setState(() => _preparing = true);

    final result = await _recorder.start();
    if (!mounted) {
      await _recorder.cancel();
      return;
    }

    if (result != StartRecordingResult.started) {
      _pressActive = false;
      setState(() => _preparing = false);
      _notify(
        result == StartRecordingResult.permissionDenied
            ? 'Microphone permission needed. Allow it in Android Settings.'
            : 'Could not open the microphone. Please try again.',
        isError: true,
      );
      return;
    }

    if (!_pressActive) {
      await _recorder.cancel();
      if (mounted) {
        setState(() => _preparing = false);
      }
      return;
    }

    setState(() {
      _preparing = false;
      _recording = true;
      _recordStartedAt = DateTime.now();
    });

    _maxDurationTimer?.cancel();
    _maxDurationTimer = Timer(AppConfig.maxRecording, () {
      if (!mounted || !_recording) {
        return;
      }
      _notify('Maximum 60 seconds per sale. Saving now…');
      unawaited(_handlePressEnd());
    });
  }

  Future<void> _handlePressEnd() async {
    _pressActive = false;
    if (_preparing || !_recording) {
      return;
    }

    _maxDurationTimer?.cancel();
    _maxDurationTimer = null;

    final startedAt = _recordStartedAt;
    final elapsed = startedAt == null
        ? Duration.zero
        : DateTime.now().difference(startedAt);

    setState(() {
      _recording = false;
      _recordStartedAt = null;
    });

    final path = await _recorder.stop();
    if (!mounted) {
      if (path != null) {
        await _deleteFile(path);
      }
      return;
    }

    if (path == null || path.isEmpty) {
      _notify('Recording failed. Please try again.', isError: true);
      return;
    }

    if (elapsed < AppConfig.minRecording) {
      await _deleteFile(path);
      if (mounted) {
        _notify('Hold the button while you speak.');
      }
      return;
    }

    await _uploadRecording(path);
  }

  Future<void> _uploadRecording(String path) async {
    if (_uploading) {
      return;
    }

    if (_pendingPath != null && _pendingPath != path) {
      await _deleteFile(_pendingPath!);
    }
    _pendingPath = path;

    setState(() => _uploading = true);

    try {
      final result = await _api.uploadSale(settings: _settings, filePath: path);
      if (!mounted) {
        return;
      }

      _pendingPath = null;
      await _deleteFile(path);
      setState(() => _uploading = false);

      if (result.items.isEmpty) {
        _notify(
          'No sale detected in that clip. Try again a little closer to the mic.',
        );
      } else {
        final units = result.itemCount;
        _notify(
          'Saved $units ${units == 1 ? 'item' : 'items'} · '
          '${formatMoney(result.total)}',
        );
      }

      await _refreshFeed();
    } on VoiceSaleException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _uploading = false);
      _notify(error.message, isError: true, retryPath: path);
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _uploading = false);
      _notify(
        'Upload failed. Check your connection and retry.',
        isError: true,
        retryPath: path,
      );
    }
  }

  Future<void> _openEdit(Sale sale) async {
    final result = await showDialog<SaleEditResult>(
      context: context,
      builder: (_) => EditSaleDialog(sale: sale),
    );
    if (result == null || !mounted) {
      return;
    }

    try {
      if (result.isDelete) {
        await _repository.deleteSale(sale.id);
        if (!mounted) {
          return;
        }
        _notify('Sale deleted.');
      } else {
        await _repository.updateSale(
          id: sale.id,
          itemName: result.itemName,
          quantity: result.quantity,
          price: result.price,
        );
        if (!mounted) {
          return;
        }
        _notify('Sale updated.');
      }
      await _refreshFeed();
    } catch (_) {
      if (!mounted) {
        return;
      }
      _notify(
        'Could not save the change. Check your connection.',
        isError: true,
      );
    }
  }

  void _openTranscript(Sale sale) {
    showDialog<void>(
      context: context,
      builder: (_) => TranscriptDialog(sale: sale),
    );
  }

  Future<void> _openSettings() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Settings',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ShopSettingsForm(
                  initial: _settings,
                  submitLabel: 'Save changes',
                  onSubmit: (settings) async {
                    await widget.onSettingsChanged(settings);
                    if (sheetContext.mounted) {
                      Navigator.of(sheetContext).pop();
                    }
                    if (mounted) {
                      setState(() => _settings = settings);
                    }
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  void _notify(String message, {bool isError = false, String? retryPath}) {
    if (!mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              size: 20,
              color: isError ? AppColors.danger : AppColors.accent,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        duration: Duration(seconds: isError ? 8 : 4),
        action: retryPath == null
            ? null
            : SnackBarAction(
                label: 'RETRY',
                textColor: AppColors.amber,
                onPressed: () => _uploadRecording(retryPath),
              ),
      ),
    );
  }

  Future<void> _deleteFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // The OS clears the app's temp directory eventually.
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = _todaySales;
    final revenue = today.fold<double>(0, (total, sale) => total + sale.price);
    final units = today.fold<int>(0, (total, sale) => total + sale.quantity);
    final status = _feedError != null
        ? _FeedStatus.offline
        : (_loading && _sales.isEmpty ? _FeedStatus.syncing : _FeedStatus.live);

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: 20,
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'lazy',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            Text(
              'Salam, ${_settings.userName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refreshFeed,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        backgroundColor: AppColors.surfaceHigh,
        onRefresh: _refreshFeed,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
              sliver: SliverToBoxAdapter(
                child: SummaryCard(
                  userName: _settings.userName,
                  revenue: revenue,
                  itemCount: units,
                  saleCount: today.length,
                  isLive: _feedError == null,
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              sliver: SliverToBoxAdapter(
                child: _FeedHeader(count: today.length, status: status),
              ),
            ),
            ..._feedSlivers(today),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.background,
          border: Border(
            top: BorderSide(color: AppColors.border.withValues(alpha: 0.6)),
          ),
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: HoldToTalkButton(
            recording: _recording,
            preparing: _preparing,
            uploading: _uploading,
            onPressStart: _handlePressStart,
            onPressEnd: _handlePressEnd,
          ),
        ),
      ),
    );
  }

  List<Widget> _feedSlivers(List<Sale> today) {
    if (_loading && _sales.isEmpty) {
      return const [
        SliverFillRemaining(hasScrollBody: false, child: _ConnectingState()),
      ];
    }

    if (_feedError != null && _sales.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _FeedErrorState(message: _feedError!, onRetry: _listenToFeed),
        ),
      ];
    }

    if (today.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: _EmptyFeedState(onRefresh: _refreshFeed),
        ),
      ];
    }

    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: today.length,
          itemBuilder: (context, index) {
            final sale = today[index];
            return SaleTile(
              sale: sale,
              onTap: () => _openEdit(sale),
              onInfo: () => _openTranscript(sale),
            );
          },
          separatorBuilder: (_, _) => const SizedBox(height: 10),
        ),
      ),
    ];
  }
}

enum _FeedStatus { live, syncing, offline }

class _FeedHeader extends StatelessWidget {
  const _FeedHeader({required this.count, required this.status});

  final int count;
  final _FeedStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      _FeedStatus.live => AppColors.accent,
      _FeedStatus.syncing => AppColors.amber,
      _FeedStatus.offline => AppColors.danger,
    };
    final label = switch (status) {
      _FeedStatus.live => 'LIVE',
      _FeedStatus.syncing => 'SYNCING',
      _FeedStatus.offline => 'OFFLINE',
    };

    return Row(
      children: [
        const Text(
          "Today's sales",
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.surfaceHigh,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
        ),
        const Spacer(),
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _ConnectingState extends StatelessWidget {
  const _ConnectingState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            SizedBox(height: 14),
            Text(
              'Connecting to your live sales…',
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedErrorState extends StatelessWidget {
  const _FeedErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 42,
              color: AppColors.textMuted,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyFeedState extends StatelessWidget {
  const _EmptyFeedState({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 10, 28, 40),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: const Icon(
                Icons.mic_none_rounded,
                size: 32,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No sales yet today',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Hold the button below and speak naturally. '
              'English, French, Arabic — all in one sentence is fine.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ],
        ),
      ),
    );
  }
}
