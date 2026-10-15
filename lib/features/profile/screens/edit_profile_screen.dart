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

    return Column(
      children: [
        Expanded(
          child: Form(
            key: _formKey,
            // Not a lazy list: every field is built, so every field is checked.
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: AvatarPicker(
                      currentUrl: widget.profile.avatarUrl,
                      picked: _photo,
                      name: widget.profile.fullName,
                      onPicked: (photo) => setState(() => _photo = photo),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  const RequiredNote(),
                  const GroupLabel(AppStrings.personalDetails),
                  TextFormField(
                    controller: _name,
                    decoration: const InputDecoration(label: RequiredLabel(AppStrings.name)),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.name],
                    validator: (v) => (v ?? '').trim().length < 2 ? AppStrings.enterName : null,
                  ),
                  const SizedBox(height: Space.md),
                  TextFormField(
                    initialValue: widget.profile.email,
                    enabled: false,
                    decoration: const InputDecoration(
                      labelText: AppStrings.email,
                      helperText: AppStrings.emailCantChange,
                      suffixIcon: Icon(Icons.lock_outline_rounded, size: 20),
                    ),
                  ),
                  const SizedBox(height: Space.xl),
                  const GroupLabel(AppStrings.location),
                  DzongkhagField(
                    initialValue: _dzongkhag,
                    onChanged: (d) => setState(() => _dzongkhag = d),
                  ),
                  const SizedBox(height: Space.md),
                  TextFormField(
                    controller: _town,
                    decoration: const InputDecoration(labelText: AppStrings.town),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: Space.lg),
                    FormError(error),
                  ],
                ],
              ),
            ),
          ),
        ),
        FormFooter(
          child: PrimaryButton(label: AppStrings.save, isLoading: _saving, onPressed: _save),
        ),
      ],
    );
  }
}
