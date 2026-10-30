import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/dzongkhags.dart';
import '../../../core/location/my_position.dart';
import '../../../core/utils/geo_utils.dart';
import '../../profile/data/profile_repository.dart';

// Riverpod provider: the dzongkhag players look for grounds in (remembered).
// Screens watch it.

/// The dzongkhag players search in, or [kAllDzongkhags]. Each time the app
/// opens it is the one the phone is in, once that's known (myPosition);
/// until then the last one picked (remembered on the phone), their own, or
/// Thimphu. One picked by hand stays until the app is closed, wherever the
/// phone goes. Only open ones count (kLiveDzongkhags): in one not open yet,
/// the search stays where it was.
final selectedDzongkhagProvider =
    AsyncNotifierProvider<SelectedDzongkhag, String>(SelectedDzongkhag.new);

class SelectedDzongkhag extends AsyncNotifier<String> {
  static const _key = 'selected_dzongkhag';
  bool _picked = false; // by hand, since the app opened

  @override
  Future<String> build() async {
    // The phone's place may come after the list has loaded: then move there.
    ref.listen(myPositionProvider, (_, next) {
      final here = _dzongkhagHere(next.valueOrNull);
      if (here != null && !_picked && state.valueOrNull != here) state = AsyncData(here);
    });
    final fallback = await _savedOrOwn();
    return _dzongkhagHere(ref.read(myPositionProvider).valueOrNull) ?? fallback;
  }

  static String? _dzongkhagHere(GeoPoint? place) {
    final here = place == null ? null : dzongkhagAt(place);
    return _canSearch(here) ? here : null;
  }

  /// One of the choices offered, and open.
  static bool _canSearch(String? area) => area != null && areaChoices.contains(area) && dzongkhagIsOpen(area);

  Future<String> _savedOrOwn() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (_canSearch(saved)) return saved!;
    try {
      final own = (await ref.read(profileRepositoryProvider).getMyProfile())?.dzongkhag;
      if (_canSearch(own)) return own!;
    } catch (_) {
      // Offline: use the default. The search itself shows the error.
    }
    return AppConstants.defaultDzongkhag;
  }

  Future<void> select(String dzongkhag) async {
    _picked = true;
    state = AsyncData(dzongkhag);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, dzongkhag);
  }
}
