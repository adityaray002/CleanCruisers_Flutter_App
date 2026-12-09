import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/api/models.dart';
import '../providers/api_providers.dart';
import '../providers/app_providers.dart';
import '../providers/booking_providers.dart';
import '../widgets/ui.dart';

/// Delete account (Play Store rule, contract §4 `DELETE /me`): says what goes
/// and what stays, then deletes and logs out. The server refuses while a
/// booking is coming up or a plan is running; the reason shows here.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  bool _deleting = false;
  String? _error;

  Future<void> _delete() async {
    if (_deleting) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text('This can\'t be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it')),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).deleteAccount();
      // Nothing of this account stays on the phone either.
      await ref.read(addressBookProvider.notifier).forget();
      await ref.read(profileProvider.notifier).clear();
      if (mounted) showMessage(context, 'Your account is deleted.');
      // The router then opens the login screen.
      await ref.read(authServiceProvider).signOut();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) {
        setState(() => _error = 'Couldn\'t delete right now. Check your '
            'connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(meProvider).valueOrNull;
    final upcoming =
        ref.watch(myApiBookingsProvider).valueOrNull?.upcoming.length ?? 0;
    final credit = me?.walletBalance ?? 0;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('Delete account')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.section),
        children: [
          Text('What happens', style: AppText.h2),
          const SizedBox(height: AppSpace.md),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Deleted for good', style: AppText.h3),
              const SizedBox(height: AppSpace.sm),
              const CheckItem('Your name, car and saved addresses', included: false),
              CheckItem(
                  credit > 0
                      ? 'Your CleanCredit (${rupees(credit)})'
                      : 'Your CleanCredit',
                  included: false),
              const CheckItem('Your invite code and past monthly plans',
                  included: false),
              const CheckItem('Your login', included: false),
            ]),
          ),
          const SizedBox(height: AppSpace.md),
          AppCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Kept by us', style: AppText.h3),
              const SizedBox(height: AppSpace.sm),
              Text(
                  'Bills of past washes (GST invoices), because the tax law '
                  'needs them. You won\'t see them in the app any more.',
                  style: AppText.small),
              const SizedBox(height: AppSpace.sm),
              Text(
                  'Which offers this number has used, so a one-time offer '
                  'stays one-time if you sign up again.',
                  style: AppText.small),
            ]),
          ),
          if (upcoming > 0) ...[
            const SizedBox(height: AppSpace.md),
            const NoticeBox(
              icon: Icons.event_busy_outlined,
              warning: true,
              text: 'You have a booking coming up. Cancel it first, then '
                  'delete your account.',
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppSpace.md),
            NoticeBox(
                icon: Icons.error_outline_rounded, warning: true, text: _error!),
          ],
          const SizedBox(height: AppSpace.xxl),
          ElevatedButton(
            onPressed: _deleting ? null : _delete,
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
                minimumSize: const Size.fromHeight(54)),
            child: _deleting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white))
                : const Text('Delete my account'),
          ),
          const SizedBox(height: AppSpace.md),
          Text(
            'Changed your mind about a booking or need help? Chat with us '
            'on WhatsApp from Profile.',
            textAlign: TextAlign.center,
            style: AppText.small,
          ),
        ],
      ),
    );
  }
}
