import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_theme.dart';
import '../core/formatters.dart';

class HoldToTalkButton extends StatefulWidget {
  const HoldToTalkButton({
    super.key,
    required this.recording,
    required this.preparing,
    required this.uploading,
    required this.onPressStart,
    required this.onPressEnd,
  });

  final bool recording;
  final bool preparing;
  final bool uploading;
  final VoidCallback onPressStart;
  final VoidCallback onPressEnd;

  @override
  State<HoldToTalkButton> createState() => _HoldToTalkButtonState();
}

class _HoldToTalkButtonState extends State<HoldToTalkButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );
  Timer? _ticker;
  DateTime? _startedAt;
  Duration _elapsed = Duration.zero;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    if (widget.recording) {
      _startTicker();
    }
  }

  @override
  void didUpdateWidget(covariant HoldToTalkButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.recording && !oldWidget.recording) {
      _startTicker();
    } else if (!widget.recording && oldWidget.recording) {
      _stopTicker();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  void _startTicker() {
    _startedAt = DateTime.now();
    _elapsed = Duration.zero;
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final startedAt = _startedAt;
      if (!mounted || startedAt == null) {
        return;
      }
      setState(() => _elapsed = DateTime.now().difference(startedAt));
    });
    _pulse.repeat(reverse: true);
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    _startedAt = null;
    _pulse.stop();
    _pulse.value = 0;
    if (mounted) {
      setState(() => _elapsed = Duration.zero);
    }
  }

  void _handleDown(PointerDownEvent event) {
    if (_pressed || widget.uploading || widget.preparing) {
      return;
    }
    _pressed = true;
    HapticFeedback.mediumImpact();
    widget.onPressStart();
  }

  void _handleUp(PointerUpEvent event) {
    if (!_pressed) {
      return;
    }
    _pressed = false;
    HapticFeedback.lightImpact();
    widget.onPressEnd();
  }

  void _handleCancel(PointerCancelEvent event) {
    if (!_pressed) {
      return;
    }
    _pressed = false;
    widget.onPressEnd();
  }

  @override
  Widget build(BuildContext context) {
    final recording = widget.recording;
    final preparing = widget.preparing;
    final uploading = widget.uploading;
    final busy = preparing || uploading;

    final List<Color> colors;
    final Color foreground;
    final Color glow;
    if (recording) {
      colors = const [Color(0xFFDC2626), Color(0xFFF97316)];
      foreground = Colors.white;
      glow = const Color(0xFFF97316);
    } else if (preparing) {
      colors = const [Color(0xFFB45309), Color(0xFFF59E0B)];
      foreground = const Color(0xFF2A1C02);
      glow = AppColors.amber;
    } else if (uploading) {
      colors = const [AppColors.surfaceHigh, AppColors.surface];
      foreground = AppColors.textPrimary;
      glow = Colors.transparent;
    } else {
      colors = const [AppColors.accentDeep, AppColors.accent];
      foreground = const Color(0xFF03271C);
      glow = AppColors.accent;
    }

    final title = uploading
        ? 'Saving sale…'
        : preparing
        ? 'Opening microphone…'
        : recording
        ? 'Listening  ${formatClock(_elapsed)}'
        : 'Hold to speak';
    final subtitle = uploading
        ? 'Gemini is reading your voice'
        : preparing
        ? 'Allow mic access if Android asks'
        : recording
        ? 'Release to save'
        : 'English · Français · العربية';

    return Semantics(
      button: true,
      label: recording ? 'Release to save the sale' : 'Hold to speak a sale',
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _handleDown,
        onPointerUp: _handleUp,
        onPointerCancel: _handleCancel,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 96,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(28),
            border: uploading ? Border.all(color: AppColors.border) : null,
            boxShadow: [
              if (!busy)
                BoxShadow(
                  color: glow.withValues(alpha: 0.25),
                  blurRadius: 26,
                  offset: const Offset(0, 8),
                ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                width: 66,
                height: 66,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (recording)
                      AnimatedBuilder(
                        animation: _pulse,
                        builder: (context, child) {
                          final t = _pulse.value;
                          final size = 46 + 18 * t;
                          return Container(
                            width: size,
                            height: size,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withValues(
                                alpha: 0.22 * (1 - t),
                              ),
                            ),
                          );
                        },
                      ),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                      child: busy
                          ? Padding(
                              padding: const EdgeInsets.all(13),
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: foreground,
                              ),
                            )
                          : Icon(
                              recording
                                  ? Icons.mic_rounded
                                  : Icons.mic_none_rounded,
                              color: foreground,
                              size: 27,
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: foreground,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: foreground.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
            ],
          ),
        ),
      ),
    );
  }
}
