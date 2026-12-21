import 'dart:async';
import 'dart:math' as math;

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
import 'package:bikespotnyc/features/search/destination_search_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

/// Abstraction for clipboard reads so unit tests never require OS pasteboard.
typedef ClipboardTextReader = Future<String?> Function();

/// Platform-adaptive modal sheet for searching NYC destinations, pasting
/// Google/Apple Maps links or addresses with 1 tap, and selecting recents.
class DestinationSearchSheet extends StatefulWidget {
  /// Hybrid search service (Mapbox Geocoding + offline GeoJSON fallback).
  final DestinationSearchService searchService;

  /// Analytics facade for logging `destination_searched`.
  final AnalyticsService analytics;

  /// Optional current user location for proximity biasing.
  final double? proximityLat;
  final double? proximityLng;

  /// Callback invoked when the user chooses a [DestinationResult].
  final ValueChanged<DestinationResult> onDestinationSelected;

  /// Optional clipboard reader override for testing.
  final ClipboardTextReader? clipboardReader;

  /// Creates a [DestinationSearchSheet].
  const DestinationSearchSheet({
    super.key,
    required this.searchService,
    required this.analytics,
    this.proximityLat,
    this.proximityLng,
    required this.onDestinationSelected,
    this.clipboardReader,
  });

  /// Presents [DestinationSearchSheet] as a platform-adaptive modal sheet.
  static Future<void> show(
    BuildContext context, {
    required DestinationSearchService searchService,
    required AnalyticsService analytics,
    double? proximityLat,
    double? proximityLng,
    required ValueChanged<DestinationResult> onDestinationSelected,
  }) {
    final sheet = DestinationSearchSheet(
      searchService: searchService,
      analytics: analytics,
      proximityLat: proximityLat,
      proximityLng: proximityLng,
      onDestinationSelected: (destination) {
        Navigator.of(context).pop();
        onDestinationSelected(destination);
      },
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return showCupertinoModalPopup<void>(
        context: context,
        builder: (_) => sheet,
      );
    }

    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );
  }

  @override
  State<DestinationSearchSheet> createState() => _DestinationSearchSheetState();
}

class _DestinationSearchSheetState extends State<DestinationSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  Timer? _debounce;
  List<DestinationResult> _results = const <DestinationResult>[];
  List<DestinationResult> _recents = const <DestinationResult>[];
  bool _isSearching = false;
  String? _statusMessage;
  String _lastSource = 'query';
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadRecents());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadRecents() async {
    final recents = await widget.searchService.getRecentDestinations();
    if (!mounted) return;
    setState(() {
      _recents = recents;
    });
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _results = const <DestinationResult>[];
        _isSearching = false;
        _statusMessage = null;
        _lastSource = 'query';
      });
      return;
    }

    // Update suffix clear button visibility immediately on Android typing.
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 280), () {
      unawaited(_runSearch(trimmed, source: 'query'));
    });
  }

  Future<void> _runSearch(String query, {required String source}) async {
    final token = ++_requestToken;
    setState(() {
      _isSearching = true;
      _statusMessage = null;
      _lastSource = source;
    });

    final matches = source == 'paste'
        ? await widget.searchService.resolveSharedInput(
            query,
            proximityLat: widget.proximityLat,
            proximityLng: widget.proximityLng,
          )
        : await widget.searchService.search(
            query,
            proximityLat: widget.proximityLat,
            proximityLng: widget.proximityLng,
          );

    if (!mounted || token != _requestToken) return;
    setState(() {
      _isSearching = false;
      _results = matches;
      _statusMessage = matches.isEmpty
          ? 'No NYC destinations matched. Try a street address or neighborhood.'
          : null;
    });
  }

  Future<void> _handlePasteFromClipboard() async {
    final reader =
        widget.clipboardReader ??
        () async => (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    String? raw;
    try {
      raw = (await reader())?.trim();
    } catch (_) {
      raw = null;
    }
    if (!mounted) return;
    if (raw == null || raw.isEmpty) {
      setState(() {
        _statusMessage = 'Clipboard is empty. Copy an address or map link first.';
      });
      return;
    }

    _controller.text = raw;
    _controller.selection = TextSelection.collapsed(offset: raw.length);
    await _runSearch(raw, source: 'paste');

    if (mounted &&
        _results.length == 1 &&
        _results.single.resultType == 'coordinates') {
      _selectResult(_results.single, source: 'paste');
    }
  }

  void _selectResult(DestinationResult result, {required String source}) {
    unawaited(widget.searchService.addRecentDestination(result));
    unawaited(
      widget.analytics.logDestinationSearched(
        source: source,
        resultType: result.resultType,
      ),
    );
    widget.onDestinationSelected(result);
  }

  Future<void> _clearRecents() async {
    await widget.searchService.clearRecentDestinations();
    if (!mounted) return;
    setState(() {
      _recents = const <DestinationResult>[];
    });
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
    final accentColor = MapOverlayStyle.accentColor(isDark: isDark);
    final baseTextStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));

    final media = MediaQuery.of(context);
    final viewInsetsBottom = media.viewInsets.bottom;
    final availableHeight = math.max(
      140.0,
      media.size.height - media.padding.top - viewInsetsBottom,
    );
    final maxHeight = math.min(640.0, availableHeight * 0.90);
    final outlineBorderColor = isDark
        ? const Color(0xFF64748B)
        : const Color(0xFF94A3B8);

    final showingQuery = _controller.text.trim().isNotEmpty;

    final content = SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Find Parking Near',
                    style: baseTextStyle.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: foregroundColor,
                    ),
                  ),
                ),
              ),
              MergeSemantics(
                child: Semantics(
                  button: true,
                  label: 'Close destination search',
                  child: isIOS
                    ? CupertinoButton(
                        minimumSize: const Size(44, 44),
                        padding: EdgeInsets.zero,
                        focusColor: accentColor,
                        onPressed: () => Navigator.of(context).pop(),
                        child: ExcludeSemantics(
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 18,
                            color: secondaryColor,
                          ),
                        ),
                      )
                    : Tooltip(
                        message: 'Close destination search',
                        excludeFromSemantics: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(24),
                          focusColor: accentColor.withValues(alpha: 0.30),
                          onTap: () => Navigator.of(context).pop(),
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
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: isIOS
              ? ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: CupertinoSearchTextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    placeholder: 'Address, subway, or neighborhood',
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      5.5,
                      11,
                      5.5,
                      11,
                    ),
                    onChanged: _onQueryChanged,
                    onSubmitted: (val) =>
                        unawaited(_runSearch(val.trim(), source: 'query')),
                    style: baseTextStyle.copyWith(color: foregroundColor),
                  ),
                )
              : TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  textInputAction: TextInputAction.search,
                  onChanged: _onQueryChanged,
                  onSubmitted: (val) =>
                      unawaited(_runSearch(val.trim(), source: 'query')),
                  style: baseTextStyle.copyWith(color: foregroundColor),
                  decoration: InputDecoration(
                    hintText: 'Address, subway, or neighborhood',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _controller.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search text',
                            onPressed: () {
                              _controller.clear();
                              _onQueryChanged('');
                            },
                            icon: const Icon(Icons.clear_rounded),
                          )
                        : null,
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF0F172A)
                        : const Color(0xFFF1F5F9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: outlineBorderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: outlineBorderColor),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: MergeSemantics(
              child: Semantics(
                button: true,
                label: 'Paste address or map link from clipboard',
                child: isIOS
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: outlineBorderColor),
                      ),
                      child: CupertinoButton(
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        focusColor: accentColor,
                        onPressed: _handlePasteFromClipboard,
                        child: ExcludeSemantics(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.doc_on_clipboard,
                                size: 16,
                                color: accentColor,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Paste map link or address',
                                  style: baseTextStyle.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: foregroundColor,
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
                        foregroundColor: foregroundColor,
                        side: BorderSide(color: outlineBorderColor),
                        minimumSize: const Size(48, 48),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _handlePasteFromClipboard,
                      icon: ExcludeSemantics(
                        child: Icon(
                          Icons.content_paste_rounded,
                          size: 18,
                          color: accentColor,
                        ),
                      ),
                      label: const ExcludeSemantics(
                        child: Text(
                          'Paste map link or address',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        ),
        Divider(height: 1, thickness: 1, color: borderColor),
        _buildBody(
          isIOS: isIOS,
          isDark: isDark,
          showingQuery: showingQuery,
          foregroundColor: foregroundColor,
          secondaryColor: secondaryColor,
          borderColor: borderColor,
          accentColor: accentColor,
          baseTextStyle: baseTextStyle,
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
              child: content,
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
            child: content,
          );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsetsBottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 540, maxHeight: maxHeight),
            child: Semantics(
              role: SemanticsRole.dialog,
              scopesRoute: true,
              namesRoute: true,
              explicitChildNodes: true,
              label: 'Find Parking Near',
              child: card,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody({
    required bool isIOS,
    required bool isDark,
    required bool showingQuery,
    required Color foregroundColor,
    required Color secondaryColor,
    required Color borderColor,
    required Color accentColor,
    required TextStyle baseTextStyle,
  }) {
    if (_isSearching) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Semantics(
            container: true,
            liveRegion: true,
            label: 'Searching destinations',
            child: isIOS
                ? CupertinoActivityIndicator(color: accentColor)
                : CircularProgressIndicator(color: accentColor),
          ),
        ),
      );
    }

    if (showingQuery) {
      if (_results.isEmpty) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              _statusMessage ??
                  'Type an NYC address, subway station, or link.',
              style: baseTextStyle.copyWith(color: secondaryColor),
              textAlign: TextAlign.center,
            ),
          ),
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _results.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: borderColor,
              ),
            _buildResultTile(
              _results[i],
              source: _lastSource,
              isIOS: isIOS,
              foregroundColor: foregroundColor,
              secondaryColor: secondaryColor,
              accentColor: accentColor,
              baseTextStyle: baseTextStyle,
            ),
          ],
        ],
      );
    }

    if (_statusMessage != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            _statusMessage!,
            style: baseTextStyle.copyWith(color: secondaryColor),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_recents.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(22),
        child: Text(
          'Search any NYC spot before you ride, paste a Google or Apple Maps link, or share a place straight from another app to BikeSpot NYC.',
          style: baseTextStyle.copyWith(
            fontSize: 14,
            color: secondaryColor,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 2),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Recent Destinations',
                    style: baseTextStyle.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: secondaryColor,
                    ),
                  ),
                ),
              ),
              MergeSemantics(
                child: Semantics(
                  button: true,
                  label: 'Clear recent destinations',
                  child: isIOS
                    ? CupertinoButton(
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        focusColor: accentColor,
                        onPressed: _clearRecents,
                        child: ExcludeSemantics(
                          child: Text(
                            'Clear',
                            style: baseTextStyle.copyWith(
                              fontSize: 13,
                              color: accentColor,
                            ),
                          ),
                        ),
                      )
                    : TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _clearRecents,
                        child: const ExcludeSemantics(child: Text('Clear')),
                      ),
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < _recents.length; i++) ...[
          if (i > 0)
            Divider(
              height: 1,
              thickness: 1,
              indent: 16,
              endIndent: 16,
              color: borderColor,
            ),
          _buildResultTile(
            _recents[i],
            source: 'recent',
            isIOS: isIOS,
            foregroundColor: foregroundColor,
            secondaryColor: secondaryColor,
            accentColor: accentColor,
            baseTextStyle: baseTextStyle,
          ),
        ],
      ],
    );
  }

  Widget _buildResultTile(
    DestinationResult item, {
    required String source,
    required bool isIOS,
    required Color foregroundColor,
    required Color secondaryColor,
    required Color accentColor,
    required TextStyle baseTextStyle,
  }) {
    final iconData = source == 'recent'
        ? (isIOS ? CupertinoIcons.clock : Icons.history_rounded)
        : (item.resultType == 'coordinates'
              ? (isIOS ? CupertinoIcons.pin_fill : Icons.push_pin_rounded)
              : (isIOS
                    ? CupertinoIcons.location_solid
                    : Icons.location_on_rounded));

    final rowContent = Row(
      children: [
        ExcludeSemantics(child: Icon(iconData, size: 20, color: accentColor)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.title,
                style: baseTextStyle.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: foregroundColor,
                ),
              ),
              if (item.subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  style: baseTextStyle.copyWith(
                    fontSize: 13,
                    color: secondaryColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: 'Shows bike parking near ${item.title}',
        child: isIOS
            ? CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                alignment: Alignment.centerLeft,
                minimumSize: const Size(double.infinity, 44),
                focusColor: accentColor,
                onPressed: () => _selectResult(item, source: source),
                child: rowContent,
              )
            : InkWell(
                focusColor: accentColor.withValues(alpha: 0.25),
                onTap: () => _selectResult(item, source: source),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: rowContent,
                  ),
                ),
              ),
      ),
    );
  }
}
