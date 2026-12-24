part of 'gym_welcome_page.dart';

// ─── The places themselves: one list for the map, its list and the last call ─

/// How someone gets into a place, as its pill says: through Health Pro
/// (a join request picks one of its packages, so only a place with a package
/// takes one), else by WhatsApp, else by phone.
enum _Booking { online, whatsapp, call }

/// A verified place as the map, its list and the last call's photos show it: only what is
/// true of it now (its photo, or its kind's from Service types; its lowest
/// package price; how to join), never a made-up rating or free slot.
class _Place {
  final Venue venue;
  final VenueType? kind;
  final ({int low, int high})? price;

  const _Place(this.venue, this.kind, this.price);

  String get id => venue.id;
  String get name => venue.name;
  String get dzongkhag => venue.dzongkhag;

  /// Its town or area, else its dzongkhag.
  String get area => venueArea(venue) ?? venue.dzongkhag;

  /// Its own cover photo, else its kind's (the team's, in Service types).
  String? get photo => venue.coverPhoto ?? kind?.photo;

  /// 'Nu. 1,500', or 'from Nu. 1,500' when its packages differ.
  String? get priceText => switch (price) {
        null => null,
        (:final low, :final high) when low == high => formatNu(low),
        (:final low, high: _) => 'from ${formatNu(low)}',
      };

  _Booking? get booking {
    if (price != null) return _Booking.online;
    if (venue.whatsapp?.trim().isNotEmpty ?? false) return _Booking.whatsapp;
    if (venue.phone?.trim().isNotEmpty ?? false) return _Booking.call;
    return null;
  }

  /// Those that take joins online first, then the best rated, then A to Z.
  static int order(_Place a, _Place b) {
    if (a.price != null && b.price == null) return -1;
    if (b.price != null && a.price == null) return 1;
    final rated = (b.venue.ratingAverage ?? 0).compareTo(a.venue.ratingAverage ?? 0);
    if (rated != 0) return rated;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }
}

/// Every verified place, in [_Place.order], with its kind and lowest price.
final _placesProvider = Provider<List<_Place>>((ref) {
  final venues = ref.watch(moduleVenuesProvider(gymModuleKey)).valueOrNull ?? const <Venue>[];
  final kinds = {for (final t in ref.watch(venueTypesProvider).valueOrNull ?? const <VenueType>[]) t.key: t};
  final prices = ref.watch(gymPriceRangesProvider).valueOrNull ?? const <String, ({int low, int high})>{};
  return [for (final v in venues) _Place(v, kinds[v.type], prices[v.id])]..sort(_Place.order);
});

/// How [booking] reads, and its icon.
String _bookingLabel(_Booking booking) => switch (booking) {
      _Booking.online => 'Join online',
      _Booking.whatsapp => 'WhatsApp to join',
      _Booking.call => 'Call to join',
    };

/// How to join [booking], as a small pill: a green dot for Join online, the
/// chat bubble the app uses for WhatsApp, or a phone, on soft mint. Just the
/// icon when [iconOnly] (its words in a tooltip); just the mark and words,
/// no pill, when [plain].
class _BookingPill extends StatelessWidget {
  final _Booking booking;
  final bool iconOnly;
  final bool plain;

  const _BookingPill(this.booking, {this.iconOnly = false, this.plain = false});

  /// The dot of a place that takes joins online: green, the app's orange in the dark.
  static Color get live => _C._pick(const Color(0xFF2FC47A), BrandColors.orange);

  @override
  Widget build(BuildContext context) {
    final ink = booking == _Booking.online ? _C.mintText : _C.body;
    final Widget mark = booking == _Booking.online
        ? Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: live,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: live.withValues(alpha: 0.7), blurRadius: 6)],
            ),
          )
        : Icon(booking == _Booking.whatsapp ? Icons.chat_rounded : Icons.call_rounded, size: 12.5, color: ink);
    final label = _bookingLabel(booking);
    return Tooltip(
      message: iconOnly ? label : '',
      child: Container(
        padding: plain ? EdgeInsets.zero : EdgeInsets.symmetric(horizontal: iconOnly ? 7 : 9, vertical: 5),
        decoration: plain
            ? null
            : BoxDecoration(
                color: booking == _Booking.online ? _C.mint : _C.pale,
                borderRadius: BorderRadius.circular(999),
              ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 12.5, height: 12.5, child: Center(child: mark)),
            if (!iconOnly) ...[
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: plain ? 11 : 11.5, fontWeight: FontWeight.w700, height: 1.1, color: ink)),
            ],
          ],
        ),
      ),
    );
  }
}

/// [place]'s photo filling its box: its own, else its kind's, over its kind's
/// colour and 3D picture (never an empty box while it loads, or if it can't);
/// fetched at [width] wide, not bigger.
class _PlacePhoto extends StatelessWidget {
  final _Place place;
  final double width;

  const _PlacePhoto(this.place, {required this.width});

  @override
  Widget build(BuildContext context) {
    final kind = place.kind;
    final accent = kind?.colorOr(_C.forest) ?? _C.forest;
    final art = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(accent, Colors.white, 0.4)!, Color.lerp(accent, _C.forest, 0.4)!],
        ),
      ),
      child: kind == null
          ? null
          : Align(
              alignment: const Alignment(0.6, -0.3),
              child: Image.asset(
                kind.artAsset,
                package: 'health_pro_core',
                width: width * 0.32,
                height: width * 0.32,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
                errorBuilder: (_, __, ___) => Icon(kind.iconData, size: width * 0.2, color: Colors.white),
              ),
            ),
    );
    final photo = place.photo;
    if (photo == null) return kind?.key == gymVenueType ? const GymPhoto('gym') : art;
    final pixels = (width * MediaQuery.devicePixelRatioOf(context)).round();
    return Stack(
      fit: StackFit.expand,
      children: [
        art,
        Image.network(
          photo,
          fit: BoxFit.cover,
          cacheWidth: pixels,
          excludeFromSemantics: true,
          frameBuilder: (context, image, frame, synchronous) => synchronous
              ? image
              : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.of(context, Motion.card), curve: Motion.ease, child: image),
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
      ],
    );
  }
}

// ─── A quiet link ───────────────────────────────────────────────────────────

/// A quiet text link with an arrow that steps forward under the mouse and
/// the keyboard's focus.
class _ArrowLink extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const _ArrowLink({required this.label, required this.onTap});

  @override
  State<_ArrowLink> createState() => _ArrowLinkState();
}

class _ArrowLinkState extends State<_ArrowLink> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final color = _C.navy;
    return Semantics(
      link: true,
      label: widget.label,
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onTap,
        onHover: (on) => setState(() => _lit = on),
        onFocusChange: (on) => setState(() => _lit = on),
        borderRadius: BorderRadius.circular(8),
        splashFactory: NoSplash.splashFactory,
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                  decoration: _lit ? TextDecoration.underline : TextDecoration.none,
                  decorationColor: color.withValues(alpha: 0.5),
                ),
              ),
              ),
              AnimatedPadding(
                duration: Motion.of(context, Motion.hover),
                curve: Motion.ease,
                padding: EdgeInsets.only(left: _lit ? 8 : 5),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
