import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../kit/a11y/screen_reader.dart';
import '../kit/tokens.dart';
import '../kit/widgets/balsm_icon.dart';
import '../kit/widgets/balsm_segmented.dart';
import '../kit/widgets/pressable.dart';
import '../localization/core_messages.dart';
import 'artwork_cache.dart';
import 'media.dart';
import 'media_app_axes.dart';
import 'media_choices.dart';
import 'media_selector.dart';

/// Turns a file's url (the network source's uri) into the image to draw; the disk-cached [cachedMediaImage]
/// unless a test supplies another.
typedef MediaImageFor = ImageProvider Function(String url);

ImageProvider _network(String url) => cachedMediaImage(url);

/// Shows the rendition of [media] that fits this app, slot and the user's
/// remembered choices. Until the file has loaded the frame is already there at
/// its full [height], empty, so nothing moves when the picture arrives; a
/// picture that is already on the device shows at once, one that is fetched
/// fades in (not under reduced motion). If it cannot be fetched the frame says
/// so and, tapped, tries again; the footer (credit) is only shown with a
/// picture. [compact] (lists, cards) shows the rendition's thumbnail when it
/// has one, and on failure only an icon. A media with a
/// user axis gets a switch under the picture that changes the remembered
/// choice for every media sharing that axis.
class MediaView extends ConsumerStatefulWidget {
  const MediaView({
    required this.media,
    super.key,
    this.compact = false,
    this.height,
    this.decoration,
    this.semanticLabel,
    this.footer,
    this.imageFor = _network,
  });

  final Media media;
  final bool compact;

  /// The picture's height; null lets the image size itself.
  final double? height;

  /// The frame behind the picture (border, background).
  final BoxDecoration? decoration;

  /// Spoken description; [Media.alt] when null.
  final String? semanticLabel;

  /// Shown under the picture once it has loaded (e.g. the credit).
  final Widget? footer;
  final MediaImageFor imageFor;

  @override
  ConsumerState<MediaView> createState() => _MediaViewState();
}

class _MediaViewState extends ConsumerState<MediaView> {
  @override
  void initState() {
    super.initState();
    final ids = widget.media.userAxes.map((a) => a.id).toList();
    if (ids.isNotEmpty) unawaited(ref.read(mediaChoicesProvider.notifier).load(ids));
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    final choices = media.userAxes.isEmpty ? const <String, String>{} : ref.watch(mediaChoicesProvider);
    final values = MediaSelector.contextFor(media, app: mediaAppAxes(context), choices: choices);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
        final file = MediaSelector.file(media, values, minWidth: width * ratio, compact: widget.compact);
        if (file == null) return const SizedBox.shrink();
        final image = widget.imageFor(file.uri.toString());
        return _LoadStatus(
          image: image,
          builder: (context, status, retry) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: widget.height ?? _unsizedHeight,
                clipBehavior: widget.decoration == null ? Clip.none : Clip.antiAlias,
                decoration: widget.decoration,
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.base,
                  child: switch (status) {
                    _Status.loading => const SizedBox.expand(key: ValueKey(_Status.loading)),
                    _Status.failed => _PictureUnavailable(
                        key: const ValueKey(_Status.failed),
                        compact: widget.compact,
                        onRetry: retry,
                      ),
                    _Status.loaded => Semantics(
                        key: const ValueKey(_Status.loaded),
                        image: true,
                        label: widget.semanticLabel ?? (media.alt.isEmpty ? null : media.alt),
                        child: Image(image: image, fit: BoxFit.contain, excludeFromSemantics: true),
                      ),
                  },
                ),
              ),
              ...media.userAxes.map(
                (axis) => Padding(
                  padding: const EdgeInsetsDirectional.only(top: 8),
                  child: _AxisSwitch(axis: axis, selected: values[axis.id]),
                ),
              ),
              if (status == _Status.loaded) ...[if (widget.footer case final footer?) footer],
            ],
          ),
        );
      },
    );
  }
}

/// The frame's height when the caller gives none, so the empty and failed states still take room.
const _unsizedHeight = 160.0;

/// The options of a user axis as a segmented control; picking one
/// remembers it on this device.
class _AxisSwitch extends ConsumerWidget {
  const _AxisSwitch({required this.axis, required this.selected});
  final MediaAxis axis;
  final String? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = axis.options.firstWhere((o) => o.value == selected, orElse: () => axis.options.first);
    return Semantics(
      container: true,
      label: axis.label.isEmpty ? null : axis.label,
      child: BalsmSegmented<MediaOption>(
        options: axis.options,
        labelOf: (o) => o.label.isEmpty ? o.value : o.label,
        selected: current,
        onChanged: (o) => unawaited(ref.read(mediaChoicesProvider.notifier).choose(axis.id, o.value)),
      ),
    );
  }
}

enum _Status { loading, loaded, failed }

/// Builds the media for the state of [image]: loading, loaded or failed. [builder] gets a `retry` that drops the
/// failed attempt and asks for the file again, only when the patient taps it (no timer: a retry loop would
/// re-request files on its own).
class _LoadStatus extends StatefulWidget {
  const _LoadStatus({required this.image, required this.builder});
  final ImageProvider image;
  final Widget Function(BuildContext context, _Status status, VoidCallback retry) builder;

  @override
  State<_LoadStatus> createState() => _LoadStatusState();
}

class _LoadStatusState extends State<_LoadStatus> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener(
    (_, __) => _set(_Status.loaded),
    onError: (_, __) => _set(_Status.failed),
  );

  // View-local: whether this image has arrived, failed or is on its way.
  _Status _status = _Status.loading;

  void _set(_Status status) {
    if (mounted && _status != status) setState(() => _status = status);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_LoadStatus old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) {
      _status = _Status.loading;
      _resolve();
    }
  }

  void _resolve() {
    _stream?.removeListener(_listener);
    _stream = widget.image.resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  void _retry() {
    setState(() => _status = _Status.loading);
    unawaited(
      widget.image.evict().then((_) {
        if (mounted) _resolve();
      }),
    );
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _status, _retry);
}

/// The frame of a picture that could not be fetched: a quiet icon, and on a large picture a short line; the whole
/// frame is a button that tries again. Large ones are announced once when they appear.
class _PictureUnavailable extends StatelessWidget {
  const _PictureUnavailable({required this.compact, required this.onRetry, super.key});
  final bool compact;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final m = coreMessagesOf(context).media;
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    final frame = Pressable(
      onTap: onRetry,
      button: true,
      semanticLabel: m.unavailable_retry,
      excludeSemantics: true,
      child: SizedBox.expand(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            BalsmIcon(Icons.image_not_supported_outlined, color: ContrastPalette.of(context).textTertiary),
            if (!compact) ...[
              const SizedBox(height: 4),
              Text(m.unavailable, style: Typo.metaOf(context, ar: ar), textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
    return compact ? frame : LiveMessage(message: m.unavailable_retry, child: frame);
  }
}

/// Fetches, for each of [media], the file shown now and the file for every
/// option of its user axes (app axes: only the current value), with their
/// thumbnails. Asking for all of them keeps a user's choice — and for
/// week-by-week content, which item they are on — from the CDN. [slotWidth]
/// is the logical width the media will be shown at (default: the screen's).
Future<void> precacheMedia(
  BuildContext context,
  Iterable<Media> media, {
  double? slotWidth,
  MediaImageFor imageFor = _network,
}) {
  final app = mediaAppAxes(context);
  final minWidth = (slotWidth ?? MediaQuery.sizeOf(context).width) * MediaQuery.devicePixelRatioOf(context);
  final urls = media
      .expand(
        (m) => MediaSelector.everyUserContext(m, app: app)
            .map((values) => MediaSelector.rendition(m, values, minWidth: minWidth))
            .nonNulls
            .expand(
              (r) => [
                r.file.uri.toString(),
                if (r.thumbnail case final t?) t.uri.toString(),
              ],
            ),
      )
      .toSet();
  return Future.wait(urls.map((url) => precacheImage(imageFor(url), context, onError: (_, __) {})));
}
