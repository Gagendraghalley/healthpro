import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/email_utils.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../shared/widgets/info_note.dart';

/// The venue manager's name, email and mobile number, and how their first
/// log-in works. In a Form: when an admin registers a venue, and when they
/// change its manager. [editing]: the same manager's details put right, so
/// their email (their login) can't be changed. [emailLater]: registering,
/// the email may wait (the venue is registered without a manager), and then
/// the name and number too.
class ManagerFields extends StatelessWidget {
  final TextEditingController name;
  final TextEditingController email;
  final TextEditingController phone;
  final bool editing;
  final bool emailLater;

  const ManagerFields({
    super.key,
    required this.name,
    required this.email,
    required this.phone,
    this.editing = false,
    this.emailLater = false,
  });

  /// Without an email, when it may wait: nothing else is needed either.
  bool get _withoutEmail => emailLater && email.text.trim().isEmpty;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        editing
            ? const InfoNote(icon: Icons.edit_outlined, text: AppStrings.editManagerHint)
            : const InfoNote(icon: Icons.key_outlined, text: AppStrings.managerAccountHint),
        if (emailLater) ...[
          const SizedBox(height: 10),
          const InfoNote(icon: Icons.schedule_send_outlined, text: AppStrings.managerEmailLaterHint),
        ],
        const SizedBox(height: 16),
        TextFormField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: AppStrings.managerName),
          validator: (v) => (v?.trim() ?? '').isEmpty && !_withoutEmail ? AppStrings.enterManagerName : null,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: email,
          enabled: !editing,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          decoration: const InputDecoration(labelText: AppStrings.managerEmail),
          validator: (v) => editing || _withoutEmail || EmailUtils.isValid(v ?? '') ? null : AppStrings.invalidEmail,
        ),
        const SizedBox(height: 16),
        TextFormField(
          controller: phone,
          keyboardType: TextInputType.phone,
          inputFormatters: PhoneUtils.inputFormatters,
          decoration: const InputDecoration(
            labelText: AppStrings.managerPhone,
            hintText: AppStrings.mobileHint,
            prefixText: '${AppConstants.countryCode} ',
          ),
          validator: (v) => (_withoutEmail && (v ?? '').trim().isEmpty) || PhoneUtils.isValidMobile(v ?? '')
              ? null
              : AppStrings.invalidMobile,
        ),
      ],
    );
  }
}
