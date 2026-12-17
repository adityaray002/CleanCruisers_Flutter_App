import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../data/api/models.dart';
import '../providers/api_providers.dart';
import 'ui.dart';

/// A friend's code: field + Add. The server checks it (once, until the first
/// wash is done, not your own code) and the error shows under the field.
/// Used on Invite a friend and in the booking's Review step.
class FriendCodeInput extends ConsumerStatefulWidget {
  /// Runs after the server accepted the code.
  final VoidCallback? onAdded;
  final bool autofocus;
  const FriendCodeInput({super.key, this.onAdded, this.autofocus = false});

  @override
  ConsumerState<FriendCodeInput> createState() => _FriendCodeInputState();
}

class _FriendCodeInputState extends ConsumerState<FriendCodeInput> {
  final _code = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(apiProvider).updateMe(referralCode: code);
      ref.invalidate(meProvider);
      HapticFeedback.selectionClick();
      _code.clear();
      if (!mounted) return;
      showMessage(context,
          'Code added. You both get CleanCredit after your first wash.');
      widget.onAdded?.call();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object {
      if (mounted) setState(() => _error = 'Couldn\'t add the code. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Semantics(
          label: 'Friend\'s code',
          textField: true,
          child: TextField(
            controller: _code,
            autofocus: widget.autofocus,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _add(),
            decoration: InputDecoration(
              hintText: 'Friend\'s code',
              errorText: _error,
              errorMaxLines: 2,
            ),
          ),
        ),
      ),
      const SizedBox(width: AppSpace.sm),
      SizedBox(
        height: 54,
        child: OutlinedButton(
          onPressed: _saving ? null : _add,
          child: const Text('Add'),
        ),
      ),
    ]);
  }
}

/// Bottom sheet from the booking's Review step.
Future<void> showFriendCodeSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(AppSpace.page, 0, AppSpace.page,
            AppSpace.xxl + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Friend\'s code', style: AppText.h2),
            const SizedBox(height: AppSpace.xs),
            Text(
                'Got a code from a friend? Add it now. You both get '
                'CleanCredit after your first wash. It isn\'t a discount on '
                'this bill.',
                style: AppText.small),
            const SizedBox(height: AppSpace.lg),
            FriendCodeInput(
                autofocus: true, onAdded: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
