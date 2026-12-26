import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Compact high-contrast pill shown in the collapsed [SpotDetailsSheet] only
/// when community votes or an open NYC 311 DOT repair ticket exist.
class SpotCommunityStatusBadge extends StatelessWidget {
  /// Community summary for the selected rack.
  final SpotCommunitySummary summary;

  /// Optional nearby open NYC 311 DOT ticket (`<= 35m`).
  final Nyc311Ticket? openTicket;

  /// Creates a [SpotCommunityStatusBadge].
  const SpotCommunityStatusBadge({
    super.key,
    required this.summary,
    this.openTicket,
  });

  @override
  Widget build(BuildContext context) {
    if (!summary.hasReports && openTicket == null) {
      return const SizedBox.shrink();
    }
    final isDark = MapOverlayStyle.isDark(context);
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;

    final (Color bg, Color fg, IconData icon, String text) = _resolveBadgeStyle(
      isDark: isDark,
      isIOS: isIOS,
    );

    final baseStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle
        : (Theme.of(context).textTheme.labelMedium ??
              const TextStyle(fontSize: 12));

    return Semantics(
      container: true,
      label: 'Rack status: $text',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: Icon(icon, size: 14, color: fg)),
              const SizedBox(width: 5),
              Flexible(
                child: ExcludeSemantics(
                  child: Text(
                    text,
                    style: baseStyle.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  (Color, Color, IconData, String) _resolveBadgeStyle({
    required bool isDark,
    required bool isIOS,
  }) {
    final ticket = openTicket;
    if (ticket != null) {
      return (
        isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7),
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
        isIOS ? CupertinoIcons.exclamationmark_triangle_fill : Icons.report_problem_rounded,
        'Open 311: ${ticket.descriptor}',
      );
    }
    return switch (summary.consensus) {
      SpotConsensus.verified => (
        isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5),
        isDark ? const Color(0xFFD1FAE5) : const Color(0xFF065F46),
        isIOS ? CupertinoIcons.check_mark_circled_solid : Icons.verified_rounded,
        '${summary.consensus.label} (${summary.stillThereCount})',
      ),
      SpotConsensus.missing => (
        isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2),
        isDark ? const Color(0xFFFECACA) : const Color(0xFF991B1B),
        isIOS ? CupertinoIcons.xmark_circle_fill : Icons.error_rounded,
        '${summary.consensus.label} (${summary.missingCount})',
      ),
      SpotConsensus.damaged => (
        isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7),
        isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
        isIOS ? CupertinoIcons.wrench_fill : Icons.build_circle_rounded,
        '${summary.consensus.label} (${summary.damagedCount})',
      ),
      SpotConsensus.blocked => (
        isDark ? const Color(0xFF451A03) : const Color(0xFFFFEDD5),
        isDark ? const Color(0xFFFED7AA) : const Color(0xFF9A3412),
        isIOS ? CupertinoIcons.nosign : Icons.block_rounded,
        '${summary.consensus.label} (${summary.blockedCount})',
      ),
      SpotConsensus.unknown => (
        isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
        isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
        isIOS ? CupertinoIcons.info_circle : Icons.info_outline_rounded,
        summary.consensus.label,
      ),
    };
  }
}

/// Expanded community status, optional rack photo + Guideline 1.2 flag button,
/// open NYC 311 DOT ticket banner, and NYC DOT reporting handoff section.
class SpotCommunityStatusSection extends StatelessWidget {
  /// Public aggregate summary for the selected rack.
  final SpotCommunitySummary summary;

  /// Current anonymous user's vote, if any.
  final UserSpotVote? userVote;

  /// Nearby open NYC 311 DOT ticket (`<= 35m`), if matched.
  final Nyc311Ticket? openTicket;

  /// Whether a report/photo/flag submission is currently in flight.
  final bool isSubmitting;

  /// Inline status/confirmation message (e.g., "Report saved").
  final String? feedbackMessage;

  /// Callback invoked when the user taps one of the 4 check-in statuses.
  final ValueChanged<SpotReportStatus> onVoteSelected;

  /// Callback invoked when the user taps **Add Rack Photo**.
  final VoidCallback onAddPhotoPressed;

  /// Callback invoked when the user taps **Report to NYC DOT (311)**.
  final VoidCallback onReportToDotPressed;

  /// Callback invoked when the user picks a flag reason for the visible photo.
  final ValueChanged<PhotoFlagReason> onFlagPhoto;

  /// Optional image builder override for deterministic widget testing.
  final Widget Function(BuildContext context, String url)? photoBuilder;

  /// Creates a [SpotCommunityStatusSection].
  const SpotCommunityStatusSection({
    super.key,
    required this.summary,
    required this.onVoteSelected,
    required this.onAddPhotoPressed,
    required this.onReportToDotPressed,
    required this.onFlagPhoto,
    this.userVote,
    this.openTicket,
    this.isSubmitting = false,
    this.feedbackMessage,
    this.photoBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);
    final foregroundColor = MapOverlayStyle.foregroundColor(isDark: isDark);
    final secondaryColor = MapOverlayStyle.secondaryForegroundColor(
      isDark: isDark,
    );
    final borderColor = MapOverlayStyle.borderColor(isDark: isDark);

    final baseStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));

    final sectionTitleStyle = baseStyle.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: foregroundColor,
    );
    final metaStyle = baseStyle.copyWith(
      fontSize: 13,
      color: secondaryColor,
      height: 1.3,
    );

    final showDotPrompt = userVote?.status.isIssue ?? false;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Divider(height: 24, thickness: 1, color: borderColor),
        Semantics(
          header: true,
          child: Text('Community Status & NYC 311', style: sectionTitleStyle),
        ),
        const SizedBox(height: 6),
        if (openTicket != null) ...[
          _buildOpenTicketBanner(
            isIOS: isIOS,
            isDark: isDark,
            ticket: openTicket!,
            baseStyle: baseStyle,
          ),
          const SizedBox(height: 10),
        ],
        if (summary.hasPhoto && summary.latestPhotoUrl != null) ...[
          _buildCommunityPhotoCard(
            context: context,
            isIOS: isIOS,
            isDark: isDark,
            foregroundColor: foregroundColor,
            secondaryColor: secondaryColor,
            borderColor: borderColor,
            baseStyle: baseStyle,
          ),
          const SizedBox(height: 10),
        ],
        Text(
          summary.hasReports
              ? 'Is this rack accurate right now?'
              : 'No community reports yet. Quick check-in:',
          style: metaStyle,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final status in SpotReportStatus.values)
              _buildVoteButton(
                status: status,
                isSelected: userVote?.status == status,
                count: summary.countFor(status),
                isIOS: isIOS,
                isDark: isDark,
                foregroundColor: foregroundColor,
                borderColor: borderColor,
                baseStyle: baseStyle,
              ),
          ],
        ),
        if (feedbackMessage != null) ...[
          const SizedBox(height: 8),
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              feedbackMessage!,
              style: baseStyle.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFF93C5FD)
                    : MapOverlayStyle.brandBlue,
              ),
            ),
          ),
        ],
        if (showDotPrompt) ...[
          const SizedBox(height: 10),
          _buildDotFollowUpBanner(
            isIOS: isIOS,
            isDark: isDark,
            baseStyle: baseStyle,
          ),
        ],
        const SizedBox(height: 10),
        _buildActionButton(
          isIOS: isIOS,
          isDark: isDark,
          label: isSubmitting ? 'Updating…' : 'Add Rack Photo',
          semanticsLabel: isSubmitting
              ? 'Updating community report'
              : 'Add optional rack photo',
          icon: isIOS ? CupertinoIcons.camera : Icons.add_a_photo_outlined,
          foregroundColor: foregroundColor,
          borderColor: borderColor,
          baseStyle: baseStyle,
          onPressed: isSubmitting ? null : onAddPhotoPressed,
        ),
        const SizedBox(height: 8),
        _buildActionButton(
          isIOS: isIOS,
          isDark: isDark,
          label: 'Report to NYC DOT (311)',
          semanticsLabel: 'Report missing or broken bike rack to NYC DOT via 311',
          icon: isIOS
              ? CupertinoIcons.exclamationmark_bubble
              : Icons.report_outlined,
          foregroundColor: isDark
              ? const Color(0xFFFDE68A)
              : const Color(0xFF92400E),
          borderColor: isDark
              ? const Color(0xFFD97706)
              : const Color(0xFFB45309),
          baseStyle: baseStyle,
          onPressed: onReportToDotPressed,
        ),
      ],
    );
  }

  Widget _buildOpenTicketBanner({
    required bool isIOS,
    required bool isDark,
    required Nyc311Ticket ticket,
    required TextStyle baseStyle,
  }) {
    final bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFFFBEB);
    final border = isDark ? const Color(0xFFD97706) : const Color(0xFFF59E0B);
    final ink = isDark ? const Color(0xFFFDE68A) : const Color(0xFF78350F);

    final subtitleParts = <String>[
      ticket.status,
      if (ticket.shortCreatedDate.isNotEmpty) 'Opened ${ticket.shortCreatedDate}',
    ];

    final accessibleParts = <String>[
      'Open NYC 311 DOT ticket: ${ticket.descriptor}',
      subtitleParts.join(', '),
      if (ticket.resolutionDescription.isNotEmpty) ticket.resolutionDescription,
    ];

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: accessibleParts.join('. '),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border, width: 1.0),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  isIOS
                      ? CupertinoIcons.exclamationmark_triangle_fill
                      : Icons.report_problem_rounded,
                  size: 18,
                  color: ink,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Open NYC 311 Ticket: ${ticket.descriptor}',
                      style: baseStyle.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      style: baseStyle.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    if (ticket.resolutionDescription.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        ticket.resolutionDescription,
                        style: baseStyle.copyWith(fontSize: 12, color: ink),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommunityPhotoCard({
    required BuildContext context,
    required bool isIOS,
    required bool isDark,
    required Color foregroundColor,
    required Color secondaryColor,
    required Color borderColor,
    required TextStyle baseStyle,
  }) {
    final url = summary.latestPhotoUrl!;
    final fallbackBg = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFF1F5F9);

    final focusColor = MapOverlayStyle.accentColor(isDark: isDark);
    final image = photoBuilder != null
        ? Semantics(
            container: true,
            image: true,
            label: 'Community-uploaded photo of this bike rack',
            child: photoBuilder!(context, url),
          )
        : Image.network(
            url,
            width: double.infinity,
            height: 140,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
              return Semantics(
                container: true,
                image: true,
                label: 'Community-uploaded photo of this bike rack',
                child: child,
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return Semantics(
                container: true,
                image: true,
                label: 'Community photo unavailable',
                child: ColoredBox(
                  color: fallbackBg,
                  child: SizedBox(
                    width: double.infinity,
                    height: 110,
                    child: Icon(
                      isIOS
                          ? CupertinoIcons.photo
                          : Icons.broken_image_outlined,
                      size: 32,
                      color: secondaryColor,
                    ),
                  ),
                ),
              );
            },
          );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.0),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            image,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    'Community photo',
                    style: baseStyle.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: secondaryColor,
                    ),
                  ),
                  MergeSemantics(
                    child: Semantics(
                      button: true,
                      label:
                          'Report inappropriate or inaccurate community photo',
                      child: isIOS
                          ? CupertinoButton(
                              minimumSize: const Size(44, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              focusColor: focusColor,
                              onPressed: isSubmitting
                                  ? null
                                  : () => _showFlagPicker(context, isIOS: true),
                              child: ExcludeSemantics(
                                child: Text(
                                  'Report photo',
                                  style: baseStyle.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? const Color(0xFFFCA5A5)
                                        : const Color(0xFF991B1B),
                                  ),
                                ),
                              ),
                            )
                          : TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 48),
                                foregroundColor: isDark
                                    ? const Color(0xFFFCA5A5)
                                    : const Color(0xFF991B1B),
                              ),
                              onPressed: isSubmitting
                                  ? null
                                  : () =>
                                        _showFlagPicker(context, isIOS: false),
                              child: const ExcludeSemantics(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.flag_outlined, size: 16),
                                    SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Report photo',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDotFollowUpBanner({
    required bool isIOS,
    required bool isDark,
    required TextStyle baseStyle,
  }) {
    final bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
    final border = isDark ? const Color(0xFF64748B) : const Color(0xFFCBD5E1);
    final ink = MapOverlayStyle.foregroundColor(isDark: isDark);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border, width: 1.0),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Text(
          'Help get this fixed — send details to NYC DOT (311).',
          style: baseStyle.copyWith(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: ink,
          ),
        ),
      ),
    );
  }

  Widget _buildVoteButton({
    required SpotReportStatus status,
    required bool isSelected,
    required int count,
    required bool isIOS,
    required bool isDark,
    required Color foregroundColor,
    required Color borderColor,
    required TextStyle baseStyle,
  }) {
    final selectedBg = switch (status) {
      SpotReportStatus.stillThere =>
        isDark ? const Color(0xFF065F46) : const Color(0xFF047857),
      SpotReportStatus.missing =>
        isDark ? const Color(0xFF991B1B) : const Color(0xFFB91C1C),
      SpotReportStatus.damaged =>
        isDark ? const Color(0xFF92400E) : const Color(0xFFB45309),
      SpotReportStatus.blocked =>
        isDark ? const Color(0xFF9A3412) : const Color(0xFFC2410C),
    };
    final unselectedBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final bg = isSelected ? selectedBg : unselectedBg;
    final fg = isSelected ? Colors.white : foregroundColor;
    final stroke = isSelected ? selectedBg : borderColor;
    final labelText = count > 0 ? '${status.label} ($count)' : status.label;

    final iconData = switch (status) {
      SpotReportStatus.stillThere =>
        isIOS ? CupertinoIcons.check_mark_circled : Icons.check_circle_outline,
      SpotReportStatus.damaged =>
        isIOS ? CupertinoIcons.wrench : Icons.build_outlined,
      SpotReportStatus.missing =>
        isIOS ? CupertinoIcons.xmark_circle : Icons.cancel_outlined,
      SpotReportStatus.blocked =>
        isIOS ? CupertinoIcons.nosign : Icons.block_outlined,
    };

    final inner = ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconData, size: 16, color: fg),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              labelText,
              style: baseStyle.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );

    final countNoun = count == 1 ? 'report' : 'reports';
    final focusColor = MapOverlayStyle.accentColor(isDark: isDark);
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        label:
            'Report rack as ${status.label}${count > 0 ? ', $count $countNoun' : ''}',
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: stroke, width: 1.0),
                ),
                child: CupertinoButton(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  focusColor: isSelected
                      ? (isDark
                            ? MapOverlayStyle.darkForeground
                            : MapOverlayStyle.lightForeground)
                      : focusColor,
                  onPressed: isSubmitting ? null : () => onVoteSelected(status),
                  child: inner,
                ),
              )
            : Material(
                color: bg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: stroke, width: 1.0),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: isSubmitting ? null : () => onVoteSelected(status),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Center(widthFactor: 1.0, child: inner),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildActionButton({
    required bool isIOS,
    required bool isDark,
    required String label,
    required String semanticsLabel,
    required IconData icon,
    required Color foregroundColor,
    required Color borderColor,
    required TextStyle baseStyle,
    required VoidCallback? onPressed,
  }) {
    final inner = ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: foregroundColor),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: baseStyle.copyWith(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: SizedBox(
          width: double.infinity,
          child: isIOS
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor, width: 1.0),
                  ),
                  child: CupertinoButton(
                    minimumSize: const Size(double.infinity, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    focusColor: MapOverlayStyle.accentColor(isDark: isDark),
                    onPressed: onPressed,
                    child: inner,
                  ),
                )
              : OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: foregroundColor,
                    side: BorderSide(color: borderColor, width: 1.0),
                    minimumSize: const Size(double.infinity, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: onPressed,
                  child: inner,
                ),
        ),
      ),
    );
  }

  Future<void> _showFlagPicker(
    BuildContext context, {
    required bool isIOS,
  }) async {
    final PhotoFlagReason? selected;
    if (isIOS) {
      selected = await showCupertinoModalPopup<PhotoFlagReason>(
        context: context,
        builder: (popupContext) => CupertinoActionSheet(
          title: const Text('Report Photo'),
          message: const Text(
            'Flagged photos are removed immediately for review.',
          ),
          actions: [
            for (final reason in PhotoFlagReason.values)
              CupertinoActionSheetAction(
                isDestructiveAction: reason == PhotoFlagReason.inappropriate,
                onPressed: () => Navigator.of(popupContext).pop(reason),
                child: Text(reason.label),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.of(popupContext).pop(),
            child: const Text('Cancel'),
          ),
        ),
      );
    } else {
      selected = await showModalBottomSheet<PhotoFlagReason>(
        context: context,
        useSafeArea: true,
        builder: (sheetContext) => SafeArea(
          child: Semantics(
            role: SemanticsRole.dialog,
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: 'Report Photo',
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Semantics(
                      header: true,
                      child: const Text(
                        'Report Photo',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text(
                      'Flagged photos are removed immediately for review.',
                    ),
                  ),
                  for (final reason in PhotoFlagReason.values)
                    ListTile(
                      minTileHeight: 48,
                      title: Text(reason.label),
                      onTap: () => Navigator.of(sheetContext).pop(reason),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (selected != null) {
      onFlagPhoto(selected);
    }
  }
}
