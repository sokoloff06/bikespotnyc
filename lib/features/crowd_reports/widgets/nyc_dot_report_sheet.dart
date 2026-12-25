import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/crowd_reports/nyc_dot_report_launcher.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shows the platform-adaptive Smart NYC 311 / DOT Handoff sheet.
Future<void> showNycDotReportSheet(
  BuildContext context, {
  required ParkingSpot spot,
  required AnalyticsService analytics,
  SpotReportStatus? issueStatus,
  Future<void> Function(String text)? clipboardWriter,
  Future<bool> Function(Uri uri)? canLaunchUrlFn,
  Future<bool> Function(Uri uri, LaunchMode mode)? launchUrlFn,
  void Function(String message)? onStatusMessage,
}) {
  final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
  if (isIOS) {
    return showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) => NycDotReportSheet(
        spot: spot,
        analytics: analytics,
        issueStatus: issueStatus,
        clipboardWriter: clipboardWriter,
        canLaunchUrlFn: canLaunchUrlFn,
        launchUrlFn: launchUrlFn,
        onStatusMessage: onStatusMessage,
        onClose: () => Navigator.of(sheetContext).pop(),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => NycDotReportSheet(
      spot: spot,
      analytics: analytics,
      issueStatus: issueStatus,
      clipboardWriter: clipboardWriter,
      canLaunchUrlFn: canLaunchUrlFn,
      launchUrlFn: launchUrlFn,
      onStatusMessage: onStatusMessage,
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// Platform-adaptive dialog sheet guiding cyclists through reporting a missing
/// or broken bike rack to NYC DOT via official NYC 311 channels.
class NycDotReportSheet extends StatefulWidget {
  /// Selected bike rack.
  final ParkingSpot spot;

  /// Analytics facade for `dot_311_handoff_opened`.
  final AnalyticsService analytics;

  /// Optional reported issue status pre-populating the report summary.
  final SpotReportStatus? issueStatus;

  /// Callback closing the sheet.
  final VoidCallback onClose;

  /// Optional injectable clipboard writer for tests.
  final Future<void> Function(String text)? clipboardWriter;

  /// Optional injectable launcher guard for tests.
  final Future<bool> Function(Uri uri)? canLaunchUrlFn;

  /// Optional injectable launcher callback for tests.
  final Future<bool> Function(Uri uri, LaunchMode mode)? launchUrlFn;

  /// Optional callback to show feedback messages outside the modal.
  final void Function(String message)? onStatusMessage;

  /// Creates an [NycDotReportSheet].
  const NycDotReportSheet({
    super.key,
    required this.spot,
    required this.analytics,
    required this.onClose,
    this.issueStatus,
    this.clipboardWriter,
    this.canLaunchUrlFn,
    this.launchUrlFn,
    this.onStatusMessage,
  });

  @override
  State<NycDotReportSheet> createState() => _NycDotReportSheetState();
}

class _NycDotReportSheetState extends State<NycDotReportSheet> {
  String? _inlineFeedback;

  void _setFeedback(String message) {
    widget.onStatusMessage?.call(message);
    if (!mounted) return;
    setState(() {
      _inlineFeedback = message;
    });
  }

  Future<void> _handleOpenWeb() async {
    final ok = await NycDotReportLauncher.copyAndOpen311Web(
      spot: widget.spot,
      analytics: widget.analytics,
      issueStatus: widget.issueStatus,
      clipboardWriter: widget.clipboardWriter,
      canLaunchUrlFn: widget.canLaunchUrlFn,
      launchUrlFn: widget.launchUrlFn,
      onErrorMessage: _setFeedback,
    );
    if (ok && mounted) {
      _setFeedback('Details copied. Paste them into the NYC 311 form.');
    }
  }

  Future<void> _handleOpenSms() async {
    final ok = await NycDotReportLauncher.open311Sms(
      spot: widget.spot,
      analytics: widget.analytics,
      issueStatus: widget.issueStatus,
      canLaunchUrlFn: widget.canLaunchUrlFn,
      launchUrlFn: widget.launchUrlFn,
      onErrorMessage: _setFeedback,
    );
    if (ok && mounted) {
      _setFeedback('Opened pre-filled text to NYC 311 (311-692).');
    }
  }

  Future<void> _handleCopyOnly() async {
    final ok = await NycDotReportLauncher.copyReportOnly(
      spot: widget.spot,
      analytics: widget.analytics,
      issueStatus: widget.issueStatus,
      clipboardWriter: widget.clipboardWriter,
    );
    if (ok && mounted) {
      _setFeedback('Report details copied to clipboard.');
    }
  }

  Future<void> _handleCall311() async {
    await NycDotReportLauncher.call311(
      spot: widget.spot,
      analytics: widget.analytics,
      issueStatus: widget.issueStatus,
      canLaunchUrlFn: widget.canLaunchUrlFn,
      launchUrlFn: widget.launchUrlFn,
      onErrorMessage: _setFeedback,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);
    final surfaceColor = MapOverlayStyle.surfaceColor(isDark: isDark);
    final foregroundColor = MapOverlayStyle.foregroundColor(isDark: isDark);
    final secondaryColor = MapOverlayStyle.secondaryForegroundColor(
      isDark: isDark,
    );
    final borderColor = MapOverlayStyle.borderColor(isDark: isDark);
    final primaryAccent = MapOverlayStyle.brandBlue;
    final focusColor = MapOverlayStyle.accentColor(isDark: isDark);

    final previewBg = isDark
        ? const Color(0xFF0F172A)
        : const Color(0xFFF1F5F9);
    final feedbackBg = isDark
        ? const Color(0xFF064E3B)
        : const Color(0xFFECFDF5);
    final feedbackInk = isDark
        ? const Color(0xFFD1FAE5)
        : const Color(0xFF065F46);

    final baseStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));

    final titleStyle = baseStyle.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: foregroundColor,
      height: 1.2,
    );
    final bodyStyle = baseStyle.copyWith(
      fontSize: 14,
      color: secondaryColor,
      height: 1.35,
    );
    final previewTextStyle = baseStyle.copyWith(
      fontSize: 13,
      color: foregroundColor,
      height: 1.4,
    );

    final reportText = NycDotReportLauncher.formatDotReportText(
      widget.spot,
      issueStatus: widget.issueStatus,
    );

    final closeButton = MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Close NYC 311 report dialog',
        child: isIOS
            ? CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(22),
                focusColor: focusColor,
                onPressed: widget.onClose,
                child: ExcludeSemantics(
                  child: Icon(
                    CupertinoIcons.xmark,
                    size: 18,
                    color: secondaryColor,
                  ),
                ),
              )
            : Tooltip(
                message: 'Close NYC 311 report dialog',
                excludeFromSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: widget.onClose,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      heightFactor: 1.0,
                      child: ExcludeSemantics(
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: secondaryColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );

    final primaryButton = MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Copy details and open NYC 311 online complaint form',
        child: SizedBox(
          width: double.infinity,
          child: isIOS
              ? CupertinoButton(
                  color: primaryAccent,
                  minimumSize: const Size(double.infinity, 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  focusColor: isDark
                      ? MapOverlayStyle.darkForeground
                      : MapOverlayStyle.lightForeground,
                  onPressed: () => unawaited(_handleOpenWeb()),
                  child: ExcludeSemantics(
                    child: Text(
                      'Copy Details & Open NYC 311',
                      textAlign: TextAlign.center,
                      style: baseStyle.copyWith(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
              : FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: primaryAccent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => unawaited(_handleOpenWeb()),
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.open_in_new_rounded, size: 18),
                  ),
                  label: const ExcludeSemantics(
                    child: Text(
                      'Copy Details & Open NYC 311',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );

    final smsButton = MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Text NYC 311 at 311-692 with pre-filled details',
        child: SizedBox(
          width: double.infinity,
          child: isIOS
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: CupertinoButton(
                    minimumSize: const Size(double.infinity, 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    focusColor: focusColor,
                    onPressed: () => unawaited(_handleOpenSms()),
                    child: ExcludeSemantics(
                      child: Text(
                        'Text NYC 311 (311-692)',
                        textAlign: TextAlign.center,
                        style: baseStyle.copyWith(
                          color: foregroundColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                )
              : OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: foregroundColor,
                    side: BorderSide(color: borderColor, width: 1.0),
                    minimumSize: const Size(double.infinity, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => unawaited(_handleOpenSms()),
                  icon: const ExcludeSemantics(
                    child: Icon(Icons.sms_outlined, size: 18),
                  ),
                  label: const ExcludeSemantics(
                    child: Text(
                      'Text NYC 311 (311-692)',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );

    final copyButton = _buildSecondaryLinkButton(
      isIOS: isIOS,
      label: 'Copy Report',
      semanticsLabel: 'Copy NYC DOT report details to clipboard',
      icon: isIOS ? CupertinoIcons.doc_on_doc : Icons.copy_rounded,
      color: foregroundColor,
      borderColor: borderColor,
      focusColor: focusColor,
      baseStyle: baseStyle,
      onPressed: () => unawaited(_handleCopyOnly()),
    );

    final callButton = _buildSecondaryLinkButton(
      isIOS: isIOS,
      label: 'Call 311',
      semanticsLabel: 'Call NYC 311',
      icon: isIOS ? CupertinoIcons.phone : Icons.call_outlined,
      color: foregroundColor,
      borderColor: borderColor,
      focusColor: focusColor,
      baseStyle: baseStyle,
      onPressed: () => unawaited(_handleCall311()),
    );

    final scrollContent = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Report to NYC DOT (311)', style: titleStyle),
                ),
              ),
              closeButton,
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'NYC 311 has no public auto-submit API. We formatted the Site ID, street address, and GPS coordinates so you can submit quickly.',
            style: bodyStyle,
          ),
          const SizedBox(height: 12),
          DecoratedBox(
            decoration: BoxDecoration(
              color: previewBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1.0),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(reportText, style: previewTextStyle),
            ),
          ),
          if (_inlineFeedback != null) ...[
            const SizedBox(height: 10),
            Semantics(
              container: true,
              liveRegion: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: feedbackBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Text(
                    _inlineFeedback!,
                    style: baseStyle.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: feedbackInk,
                    ),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          primaryButton,
          const SizedBox(height: 10),
          smsButton,
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [copyButton, callButton],
          ),
        ],
      ),
    );

    final card = isIOS
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              border: Border.all(color: borderColor, width: 1.0),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: CupertinoScrollbar(child: scrollContent),
            ),
          )
        : Material(
            color: surfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: Scrollbar(child: scrollContent),
          );

    return SafeArea(
      top: false,
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: (MediaQuery.sizeOf(context).height * 0.85).clamp(
              240.0,
              640.0,
            ),
          ),
          child: Semantics(
            role: SemanticsRole.dialog,
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: 'Report to NYC DOT via 311',
            child: card,
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryLinkButton({
    required bool isIOS,
    required String label,
    required String semanticsLabel,
    required IconData icon,
    required Color color,
    required Color borderColor,
    required Color focusColor,
    required TextStyle baseStyle,
    required VoidCallback onPressed,
  }) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: CupertinoButton(
                  minimumSize: const Size(110, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  focusColor: focusColor,
                  onPressed: onPressed,
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16, color: color),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            style: baseStyle.copyWith(
                              color: color,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: color,
                  side: BorderSide(color: borderColor, width: 1.0),
                  minimumSize: const Size(110, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: onPressed,
                icon: ExcludeSemantics(child: Icon(icon, size: 16)),
                label: ExcludeSemantics(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
