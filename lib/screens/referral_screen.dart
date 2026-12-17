import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/format.dart';
import '../core/theme.dart';
import '../data/api/models.dart';
import '../providers/api_providers.dart';
import '../widgets/contact_actions.dart';
import '../widgets/friend_code.dart';
import '../widgets/ui.dart';

final referralProvider =
    FutureProvider.autoDispose<Referral>((ref) => ref.watch(apiProvider).referral());

/// Invite a friend (contract §9, owner rule J4): both get ₹100 CleanCredit
/// after the friend's first completed wash of ₹449 or more. A friend's code
/// can be added once, until the first wash is done (the server decides).
class ReferralScreen extends ConsumerWidget {
  const ReferralScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = ref.watch(referralProvider).valueOrNull;
    final me = ref.watch(meProvider).valueOrNull;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('Invite a friend')),
      body: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.15,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.page, AppSpace.sm, AppSpace.page, AppSpace.section),
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpace.lg),
              decoration: BoxDecoration(
                color: AppColors.ink,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('YOU BOTH GET ${rupees(r?.rewardEach ?? 100)}',
                    style: AppText.overline.copyWith(color: AppColors.brand)),
                const SizedBox(height: AppSpace.sm),
                Text('Share your code. When your friend\'s first wash is done, '
                    'you both get CleanCredit.',
                    style: AppText.body.copyWith(color: Colors.white)),
                const SizedBox(height: AppSpace.lg),
                Text('Your code',
                    style: AppText.caption.copyWith(color: const Color(0xFFB8C0C7))),
                // Tap the code to copy just the code.
                Semantics(
                  button: true,
                  label: 'Copy your code ${r?.code ?? ''}',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    onTap: r == null
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: r.code));
                            HapticFeedback.selectionClick();
                            showMessage(context, 'Code copied');
                          },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpace.xs),
                      child: Row(children: [
                        Flexible(
                          child: Text(r?.code ?? '…',
                              style: AppText.display.copyWith(
                                  color: Colors.white, letterSpacing: 2)),
                        ),
                        const SizedBox(width: AppSpace.md),
                        const Icon(Icons.copy_rounded,
                            size: 22, color: AppColors.brand),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                PrimaryButton(
                  label: 'Invite on WhatsApp',
                  icon: Icons.send_rounded,
                  onPressed: r == null
                      ? null
                      : () => shareOnWhatsApp(context, r.shareText),
                ),
              ]),
            ),
            if (r != null) ...[
              const SizedBox(height: AppSpace.md),
              AppCard(
                child: Row(children: [
                  Expanded(
                    child: Column(children: [
                      Text('${r.joined}', style: AppText.h2),
                      Text('Friends joined', style: AppText.caption),
                    ]),
                  ),
                  Expanded(
                    child: Column(children: [
                      Text(rupees(r.rewarded * r.rewardEach), style: AppText.h2),
                      Text('You earned', style: AppText.caption),
                    ]),
                  ),
                ]),
              ),
            ],
            if (me != null && me.canAddFriendCode) ...[
              const SizedBox(height: AppSpace.xxl),
              Text("Got a friend's code?", style: AppText.h3),
              const SizedBox(height: 2),
              Text('Add it before your first wash is done.',
                  style: AppText.small),
              const SizedBox(height: AppSpace.md),
              const FriendCodeInput(),
            ],
            const SizedBox(height: AppSpace.xxl),
            const NoticeBox(
              icon: Icons.info_outline_rounded,
              text: 'The friend\'s first wash must be ₹449 or more and done '
                  '(not just booked). Credit lasts 60 days.',
            ),
          ],
        ),
      ),
    );
  }
}
