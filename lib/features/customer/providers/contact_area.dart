import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/dzongkhags.dart';
import '../../../core/location/my_position.dart';
import '../../profile/providers/profile_providers.dart';
import '../data/contact_repository.dart';
import 'search_providers.dart';

/// Where someone tapping Call or WhatsApp is, roughly, for the records
/// (supabase/updates.sql, section 24): the dzongkhag the phone is in, when
/// the app already has its place; else their profile's area; else the
/// dzongkhag they're looking at grounds or workers in. Only what the app
/// already knows: this never asks for the phone's place, or loads anything.
/// Their profile's town goes only with its own dzongkhag.
ContactArea contactArea(WidgetRef ref) {
  T? known<T>(ProviderBase<AsyncValue<T>> provider) => ref.exists(provider) ? ref.read(provider).valueOrNull : null;

  final profile = known(myProfileProvider);
  final ownDzongkhag = profile?.dzongkhag?.trim();
  final ownTown = profile?.town?.trim();
  final here = known(myPositionProvider);
  final phoneIn = here == null ? null : dzongkhagAt(here);
  if (phoneIn != null) return (dzongkhag: phoneIn, town: phoneIn == ownDzongkhag ? ownTown : null);
  if (ownDzongkhag != null && ownDzongkhag.isNotEmpty) return (dzongkhag: ownDzongkhag, town: ownTown);
  final looking = known(selectedDzongkhagProvider);
  return (dzongkhag: looking == null || looking == kAllDzongkhags ? null : looking, town: null);
}
