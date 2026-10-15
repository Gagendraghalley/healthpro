import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/text_utils.dart';
import '../../../shared/models/profile.dart';
import '../../../shared/widgets/async_view.dart';
import '../../../shared/widgets/avatar_picker.dart';
import '../../../shared/widgets/dzongkhag_field.dart';
import '../../../shared/widgets/form_error.dart';
import '../../../shared/widgets/form_footer.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/required_label.dart';
import '../../../shared/widgets/settings_group.dart';
import '../data/profile_repository.dart';
import '../providers/profile_providers.dart';

/// D1 Edit profile
/// Purpose: Edit name, photo and location.
/// The photo at the top, then Personal details and Location, with Save
/// pinned at the foot.
/// Backend: Updates the profiles row; uploads a new avatar.
/// Done when: Changes show everywhere after saving.
/// Workers edit these on B1 instead, together with what customers see.
class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(myProfileProvider);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.editProfile)),
      // The footer keeps clear of the home indicator itself.
      body: SafeArea(
        bottom: false,
        child: AsyncView(
          value: profile,
          onRetry: () => ref.invalidate(myProfileProvider),
          data: (profile) => profile == null
              ? const SizedBox.shrink()
              : _EditProfileForm(profile: profile),
        ),
      ),
    );
  }
}

class _EditProfileForm extends ConsumerStatefulWidget {
  final Profile profile;

  const _EditProfileForm({required this.profile});

  @override
  ConsumerState<_EditProfileForm> createState() => _EditProfileFormState();
}

class _EditProfileFormState extends ConsumerState<_EditProfileForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _town = TextEditingController(text: widget.profile.town);
  late String? _dzongkhag = widget.profile.dzongkhag;
  Uint8List? _photo;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _town.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _error = AppStrings.fixFieldsMarked);
      revealFirstError(_formKey);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).updateProfile(
            fullName: _name.text.trim(),
            dzongkhag: _dzongkhag,
            town: _town.text.orNull,
            photo: _photo,
          );
      ref.invalidate(myProfileProvider);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      context.pop();
      messenger.showSnackBar(const SnackBar(content: Text(AppStrings.profileSaved)));
    } catch (e) {
      if (mounted) setState(() => _error = ErrorMessages.from(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final photo = AvatarPicker(
      currentUrl: widget.profile.avatarUrl,
      picked: _photo,
      name: widget.profile.fullName,
      onPicked: (photo) => setState(() => _photo = photo),
    );
    final name = TextFormField(
      controller: _name,
      decoration: const InputDecoration(label: RequiredLabel(AppStrings.name)),
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.name],
      validator: (v) => (v ?? '').trim().length < 2 ? AppStrings.enterName : null,
    );
    final email = TextFormField(
      initialValue: widget.profile.email,
      enabled: false,
      decoration: const InputDecoration(
        labelText: AppStrings.email,
        helperText: AppStrings.emailCantChange,
        suffixIcon: Icon(Icons.lock_outline_rounded, size: 20),
      ),
    );
    final dzongkhag = DzongkhagField(
      initialValue: _dzongkhag,
      onChanged: (d) => setState(() => _dzongkhag = d),
    );
    final town = TextFormField(
      controller: _town,
      decoration: const InputDecoration(labelText: AppStrings.town),
      textCapitalization: TextCapitalization.words,
      textInputAction: TextInputAction.done,
    );
    final errorBox = error == null ? null : FormError(error);

    return Column(
      children: [
        Expanded(
          child: Form(
            key: _formKey,
            // Not a lazy list: every field is built, so every field is checked.
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Wide (a browser): the photo and how others see it on the
                // left, the details in cards across the rest; narrow, one column.
                if (constraints.maxWidth >= 900) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(Space.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 340,
                          child: _ProfilePreview(
                            photo: photo,
                            profile: widget.profile,
                            name: _name,
                            town: _town,
                            dzongkhag: _dzongkhag,
                          ),
                        ),
                        const SizedBox(width: Space.xl),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Section(
                                title: AppStrings.personalDetails,
                                note: const RequiredNote(),
                                children: [_pair(name, email)],
                              ),
                              const SizedBox(height: Space.md),
                              _Section(title: AppStrings.location, children: [_pair(dzongkhag, town)]),
                              if (errorBox != null) ...[const SizedBox(height: Space.lg), errorBox],
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: photo),
                      const SizedBox(height: Space.md),
                      const RequiredNote(),
                      const GroupLabel(AppStrings.personalDetails),
                      name,
                      const SizedBox(height: Space.md),
                      email,
                      const SizedBox(height: Space.xl),
                      const GroupLabel(AppStrings.location),
                      dzongkhag,
                      const SizedBox(height: Space.md),
                      town,
                      if (errorBox != null) ...[const SizedBox(height: Space.lg), errorBox],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
        FormFooter.button(PrimaryButton(label: AppStrings.save, isLoading: _saving, onPressed: _save)),
      ],
    );
  }

  /// Two fields side by side, tops in line.
  Widget _pair(Widget first, Widget second) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: first), const SizedBox(width: Space.md), Expanded(child: second)],
      );
}

/// A group of the form's fields on a card, under its [title] (and a [note]).
class _Section extends StatelessWidget {
  final String title;
  final Widget? note;
  final List<Widget> children;

  const _Section({required this.title, this.note, required this.children});

  @override
  Widget build(BuildContext context) {
    final note = this.note;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            if (note != null) note,
            const SizedBox(height: Space.md),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The photo to change, and the profile as others see it, changing as the
/// name and place are typed: name, email, role and where.
class _ProfilePreview extends StatelessWidget {
  final Widget photo;
  final Profile profile;
  final TextEditingController name;
  final TextEditingController town;
  final String? dzongkhag;

  const _ProfilePreview({
    required this.photo,
    required this.profile,
    required this.name,
    required this.town,
    required this.dzongkhag,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ListenableBuilder(
          listenable: Listenable.merge([name, town]),
          builder: (context, _) {
            final where = [town.text.trim(), dzongkhag ?? ''].where((part) => part.isNotEmpty).join(', ');
            return Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(AppStrings.profilePreview, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                ),
                const SizedBox(height: Space.lg),
                photo,
                const SizedBox(height: Space.md),
                Text(
                  name.text.trim().isEmpty ? profile.fullName : name.text.trim(),
                  textAlign: TextAlign.center,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                if (profile.email != null) ...[
                  const SizedBox(height: 2),
                  Text(profile.email!, textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                ],
                const SizedBox(height: Space.sm),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: Space.xs,
                  runSpacing: Space.xs,
                  children: [
                    Chip(
                      avatar: Icon(Icons.badge_outlined, size: 16, color: p.brand),
                      label: Text(AppStrings.roleLabel(profile.role)),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (where.isNotEmpty)
                      Chip(
                        avatar: Icon(Icons.location_on_outlined, size: 16, color: p.brand),
                        label: Text(where),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const Divider(height: Space.xxl),
                Text(
                  AppStrings.profilePreviewInfo,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 13, height: 1.45),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
